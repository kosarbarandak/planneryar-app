"""Access layer for the planner: trial / permanent entitlement.

Facts this file is built on (checked against the existing project):

* Accounts live in planner.db, table karbaran. The stable identity is
  karbaran.id. Usernames may change, ids do not.
* Mobile auth lives in server_state/mobile_auth_v1.sqlite3
  (planner_mobile_auth.py). This layer keeps its own store next to it.
* Nothing here touches planner.db. No table, no column, no row.

Design decisions that are deliberately visible in the code:

1. Absence of a row is NOT a new trial. A missing access row means
   "no entitlement": no document is issued.
2. A trial starts once, atomically, only when kind='trial' and
   starts_at IS NULL, using the server clock.
3. A permanent account never enters the trial path.
4. 'revision' only grows. A stale signed document can never roll a
   permanent account back to trial.
5. A lost or corrupt access store is not recreated: every online
   entitlement decision fails closed with an explicit error.
6. Rotation: the current signing key signs. Public keys are published
   with a status: active, rotated (still trusted for already issued
   documents) and revoked (never trusted again). Revocation cannot be
   pushed to an offline app; that limit is documented, not hidden.
"""

from __future__ import annotations

import base64
import hashlib
import json
import os
import sqlite3
import time
from contextlib import contextmanager
from dataclasses import dataclass
from pathlib import Path

TRIAL = "trial"
PERMANENT = "permanent"
KINDS = (TRIAL, PERMANENT)

TRIAL_SECONDS = 240 * 60 * 60  # exactly 240 hours
SCHEMA_VERSION = 1
DOC_VERSION = 1

# A corrupt or missing store must be obvious, never silently rebuilt.
STORE_FILENAME = "planner_access_v1.sqlite3"


class AccessError(Exception):
    """Base class. Every message is safe to show to the user."""

    code = "access_error"

    def __init__(self, message=None):
        super().__init__(message or self.code)
        self.message = message or self.code


class AccessStoreMissing(AccessError):
    code = "access_store_missing"


class AccessStoreCorrupt(AccessError):
    code = "access_store_corrupt"


class AccessNotFound(AccessError):
    code = "access_not_found"


class AccessConflict(AccessError):
    code = "access_conflict"


class SigningKeyMissing(AccessError):
    code = "signing_key_missing"


# ----------------------------------------------------------------- store


SCHEMA = """
CREATE TABLE IF NOT EXISTS access (
    account_id   TEXT    PRIMARY KEY,
    kind         TEXT    NOT NULL CHECK (kind IN ('trial','permanent')),
    starts_at    INTEGER,
    ends_at      INTEGER,
    activated_at INTEGER,
    revision     INTEGER NOT NULL DEFAULT 1,
    updated_at   INTEGER NOT NULL,
    note         TEXT    NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS access_log (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    account_id TEXT    NOT NULL,
    at         INTEGER NOT NULL,
    event      TEXT    NOT NULL,
    actor      TEXT    NOT NULL DEFAULT '',
    detail     TEXT    NOT NULL DEFAULT ''
);

CREATE TABLE IF NOT EXISTS key_registry (
    kid         TEXT    PRIMARY KEY,
    public_key  TEXT    NOT NULL,
    status      TEXT    NOT NULL CHECK (status IN ('active','rotated','revoked')),
    created_at  INTEGER NOT NULL,
    changed_at  INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS meta (
    name  TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
"""


def store_path(data_dir) -> Path:
    return Path(data_dir) / STORE_FILENAME


def open_store(data_dir, *, create=False) -> sqlite3.Connection:
    """Open the access store.

    create=False  -> a missing file is reported, never created.
    create=True   -> only the admin path uses this, when it explicitly
                     creates an account's access row.
    """
    path = store_path(data_dir)

    if not path.is_file():
        if not create:
            raise AccessStoreMissing(
                "وضعیت دسترسی در دسترس نیست. دورهٔ جدیدی ساخته نشد."
            )
        path.parent.mkdir(parents=True, exist_ok=True)

    try:
        conn = sqlite3.connect(str(path), timeout=10, isolation_level=None)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA journal_mode = WAL")
        conn.execute("PRAGMA foreign_keys = ON")
        if create:
            conn.executescript(SCHEMA)
            conn.execute(
                "INSERT OR IGNORE INTO meta (name, value) VALUES ('schema', ?)",
                (str(SCHEMA_VERSION),),
            )
        _check_health(conn)
        return conn
    except sqlite3.DatabaseError as error:
        raise AccessStoreCorrupt(
            "فایل وضعیت دسترسی خراب است یا خوانده نشد. "
            "دسترسی جدیدی صادر نمی‌شود."
        ) from error


def _check_health(conn):
    """Prove the file is a real store, not a zero byte file or a stranger."""
    tables = {
        row[0]
        for row in conn.execute(
            "SELECT name FROM sqlite_master WHERE type = 'table'"
        )
    }
    required = {"access", "access_log", "key_registry", "meta"}
    if not required <= tables:
        raise AccessStoreCorrupt(
            "فایل وضعیت دسترسی ساختار مورد انتظار را ندارد. "
            "دسترسی جدیدی صادر نمی‌شود."
        )
    row = conn.execute(
        "SELECT value FROM meta WHERE name = 'schema'"
    ).fetchone()
    if row is None or row["value"] != str(SCHEMA_VERSION):
        raise AccessStoreCorrupt(
            "نسخهٔ فایل وضعیت دسترسی ناشناخته است. دسترسی صادر نمی‌شود."
        )


@contextmanager
def write_txn(conn):
    conn.execute("BEGIN IMMEDIATE")
    try:
        yield conn
    except Exception:
        conn.execute("ROLLBACK")
        raise
    else:
        conn.execute("COMMIT")


def _log(conn, account_id, event, actor="", detail=""):
    conn.execute(
        "INSERT INTO access_log (account_id, at, event, actor, detail) "
        "VALUES (?, ?, ?, ?, ?)",
        (str(account_id), int(time.time()), event, actor, detail),
    )


# ---------------------------------------------------------------- entity


@dataclass(frozen=True)
class Access:
    account_id: str
    kind: str
    starts_at: int | None
    ends_at: int | None
    activated_at: int | None
    revision: int

    @property
    def activated(self) -> bool:
        return self.kind == PERMANENT or self.starts_at is not None

    def state(self, now=None) -> str:
        """'not_activated' | 'active' | 'expired' — derived, never stored."""
        if self.kind == PERMANENT:
            return "active"
        if self.starts_at is None or self.ends_at is None:
            return "not_activated"
        moment = int(time.time()) if now is None else now
        return "active" if moment < self.ends_at else "expired"


def read_access(conn, account_id) -> Access:
    row = conn.execute(
        "SELECT account_id, kind, starts_at, ends_at, activated_at, revision "
        "FROM access WHERE account_id = ?",
        (str(account_id),),
    ).fetchone()
    if row is None:
        raise AccessNotFound("برای این حساب وضعیت دسترسی تعریف نشده است.")
    return Access(
        account_id=row["account_id"],
        kind=row["kind"],
        starts_at=row["starts_at"],
        ends_at=row["ends_at"],
        activated_at=row["activated_at"],
        revision=row["revision"],
    )


# ------------------------------------------------------- admin operations


def grant(conn, account_id, kind, *, actor, note="", now=None):
    """Create or set the entitlement for an account. Admin only.

    Going permanent is monotonic: revision grows and the trial timestamps
    are kept as history. Setting 'trial' on a permanent account is
    refused, so an accidental click cannot downgrade a purchase.
    """
    if kind not in KINDS:
        raise AccessConflict("نوع دسترسی نامعتبر است.")
    moment = int(time.time()) if now is None else int(now)
    account_id = str(account_id)

    with write_txn(conn):
        row = conn.execute(
            "SELECT kind, revision FROM access WHERE account_id = ?",
            (account_id,),
        ).fetchone()

        if row is None:
            conn.execute(
                "INSERT INTO access "
                "(account_id, kind, starts_at, ends_at, activated_at, "
                " revision, updated_at, note) "
                "VALUES (?, ?, NULL, NULL, NULL, 1, ?, ?)",
                (account_id, kind, moment, note),
            )
            _log(conn, account_id, "grant", actor, kind)
            return read_access(conn, account_id)

        if row["kind"] == PERMANENT and kind == TRIAL:
            raise AccessConflict(
                "حساب دائمی است؛ تبدیل به آزمایشی مجاز نیست."
            )

        if row["kind"] == kind:
            _log(conn, account_id, "grant_noop", actor, kind)
            return read_access(conn, account_id)

        conn.execute(
            "UPDATE access SET kind = ?, revision = revision + 1, "
            "updated_at = ?, note = ? WHERE account_id = ?",
            (kind, moment, note, account_id),
        )
        _log(conn, account_id, "grant", actor, kind)
        return read_access(conn, account_id)


# --------------------------------------------------- trial activation


def activate_trial(conn, account_id, *, now=None):
    """Start the 240 hour clock, exactly once.

    Conditions, all inside one IMMEDIATE transaction:
      * a row exists          (never created here)
      * kind = 'trial'
      * kind = 'trial' and starts_at IS NULL

    Concurrent logins: the first commits, the others see starts_at set
    and return the same values without writing.
    """
    moment = int(time.time()) if now is None else int(now)
    account_id = str(account_id)

    with write_txn(conn):
        row = conn.execute(
            "SELECT kind, starts_at FROM access WHERE account_id = ?",
            (account_id,),
        ).fetchone()
        if row is None:
            raise AccessNotFound(
                "برای این حساب وضعیت دسترسی تعریف نشده است."
            )

        if row["kind"] != TRIAL:
            _log(conn, account_id, "activate_skip_permanent")
            return read_access(conn, account_id)

        if row["starts_at"] is not None:
            _log(conn, account_id, "activate_noop")
            return read_access(conn, account_id)

        ends = moment + TRIAL_SECONDS
        _log(conn, account_id, "activate", "", f"ends={ends}")
        cursor = conn.execute(
            "UPDATE access SET starts_at = ?, ends_at = ?, activated_at = ?, "
            "revision = revision + 1, updated_at = ? "
            "WHERE account_id = ? AND kind = 'trial' AND starts_at IS NULL",
            (moment, ends, moment, moment, account_id),
        )
        if cursor.rowcount != 1:
            raise AccessConflict(
                "فعال‌سازی هم‌زمان انجام شد؛ مقدار ثبت‌شده معتبر است."
            )
        return read_access(conn, account_id)


# ------------------------------------------------------------- signing


def b64u(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def pa_b64(raw: bytes) -> str:
    return b64u(raw)


def b64u_decode(text: str) -> bytes:
    pad = "=" * (-len(text) % 4)
    return base64.urlsafe_b64decode(text + pad)


def canonical(payload: dict) -> bytes:
    return json.dumps(
        payload,
        sort_keys=True,
        separators=(",", ":"),
        ensure_ascii=False,
    ).encode("utf-8")


def key_fingerprint(public_key_b64: str) -> str:
    """The kid is a fingerprint of the SERVER signing key, not a device."""
    raw = b64u_decode(public_key_b64)
    return b64u(hashlib.sha256(raw).digest())[:22]


class Signer:
    """Ed25519 signer. The private key never leaves the server process."""

    def __init__(self, private_key, kid: str, *, product: str):
        self._key = private_key
        self.kid = kid
        self.product = product

    @classmethod
    def from_environment(cls, environ=None):
        env = os.environ if environ is None else environ
        secret = env.get("PLANNER_ACCESS_PRIVATE_KEY", "").strip()
        product = env.get("PLANNER_ACCESS_PRODUCT", "").strip()
        if not secret:
            raise SigningKeyMissing(
                "کلید امضای سرور تنظیم نشده است؛ سندی صادر نمی‌شود."
            )
        if not product:
            raise SigningKeyMissing(
                "شناسهٔ محصول تنظیم نشده است؛ سندی صادر نمی‌شود."
            )
        try:
            from cryptography.hazmat.primitives import serialization
            from cryptography.hazmat.primitives.asymmetric.ed25519 import (
                Ed25519PrivateKey,
            )
        except ImportError as error:  # pragma: no cover
            raise SigningKeyMissing(
                "کتابخانهٔ امضای سرور نصب نیست؛ سندی صادر نمی‌شود."
            ) from error
        private_key = Ed25519PrivateKey.from_private_bytes(b64u_decode(secret))
        public_raw = private_key.public_key().public_bytes(
            serialization.Encoding.Raw,
            serialization.PublicFormat.Raw,
        )
        return cls(
            private_key,
            key_fingerprint(pa_b64(public_raw)),
            product=product,
        )

    def document(self, access: Access, *, issued_at=None, ttl=None) -> dict:
        if not access.activated:
            raise AccessConflict(
                "این حساب هنوز فعال نشده است؛ سندی صادر نمی‌شود."
            )
        now = int(time.time()) if issued_at is None else int(issued_at)
        payload = {
            "v": DOC_VERSION,
            "aud": self.product,
            "sub": access.account_id,
            "kind": access.kind,
            "rev": access.revision,
            "iat": now,
            "nbf": now,
            "kid": self.kid,
        }
        if access.kind == TRIAL:
            payload["exp"] = int(access.ends_at)
        else:
            payload["exp"] = None
        body = b64u(canonical(payload))
        signature = self._key.sign(body.encode("ascii"))
        return {
            "payload": payload,
            "token": f"{body}.{b64u(signature)}",
        }


def verify_token(token: str, public_keys: dict, *, product: str, now=None):
    """Verify a token against a set of trusted public keys.

        public_keys: {kid: base64 public key}
    Returns (payload, None) on success, (None, reason) otherwise.
    """
    from cryptography.exceptions import InvalidSignature
    from cryptography.hazmat.primitives.asymmetric.ed25519 import (
        Ed25519PublicKey,
    )

    moment = int(time.time()) if now is None else int(now)

    try:
        body, signature = token.split(".")
        payload = json.loads(b64u_decode(body))
        kid = payload["kid"]
        signature_raw = b64u_decode(signature)
    except Exception:
        return None, "malformed"

    if payload.get("v") != DOC_VERSION or payload.get("aud") != product:
        return None, "wrong_product"

    key_text = public_keys.get(kid)
    if key_text is None:
        return None, "unknown_kid"

    try:
        key = Ed25519PublicKey.from_public_bytes(b64u_decode(key_text))
        key.verify(signature_raw, body.encode("ascii"))
    except (InvalidSignature, ValueError):
        return None, "bad_signature"

    if payload.get("nbf") is not None and moment < int(payload["nbf"]) - 60:
        return None, "not_yet_valid"

    if payload.get("exp") is not None and moment >= int(payload["exp"]):
        return None, "expired"

    return payload, None


# --------------------------------------------------------- decisions


def issue_for_login(conn, account_id, signer, *, now=None):
    """Called after a successful login. Starts the trial once if needed."""
    access = activate_trial(conn, account_id, now=now)
    return signer.document(access, issued_at=now)


def decision(conn, account_id, *, now=None):
    """Server side answer for 'may this account use the planner now'."""
    moment = int(time.time()) if now is None else int(now)
    access = read_access(conn, account_id)
    state = access.state(moment)
    return {
        "account": access.account_id,
        "kind": access.kind,
        "state": state,
        "starts_at": access.starts_at,
        "ends_at": access.ends_at,
        "revision": access.revision,
        "server_now": moment,
        "allowed": state == "active",
    }


# ------------------------------------------------------ key registry


def register_key(conn, public_key_b64, *, status="active", now=None):
    moment = int(time.time()) if now is None else int(now)
    kid = key_fingerprint(public_key_b64)
    with write_txn(conn):
        conn.execute(
            "INSERT INTO key_registry (kid, public_key, status, created_at, changed_at) "
            "VALUES (?, ?, ?, ?, ?) "
            "ON CONFLICT(kid) DO UPDATE SET status = excluded.status, "
            "changed_at = excluded.changed_at",
            (kid, public_key_b64, status, moment, moment),
        )
    return kid


def trusted_keys(conn, kid):
    """Keys the app should trust, from the app's point of view.

    'active'  current signing key
    'rotated' old key: still trusted so already issued documents and
              permanent purchases survive normal rotation
    'revoked' never trusted (an exposed key); an offline app learns this
              only when it next reaches the server
    If the kid of an incoming document is unknown to the app, that
    document is rejected, whatever its expiry.
    """
    rows = conn.execute(
        "SELECT kid, public_key, status FROM key_registry "
        "WHERE status IN ('active','rotated')"
    ).fetchall()
    keys = {r["kid"]: r["public_key"] for r in rows}
    if kid is not None and kid in keys:
        return keys
    return keys


def publish_keys(conn, signer, *, current_kid=None):
    kid = current_kid or signer.kid
    rows = conn.execute(
        "SELECT kid, public_key, status FROM key_registry "
        "ORDER BY created_at ASC"
    ).fetchall()
    return {
        "current": kid,
        "keys": [
            {"kid": r["kid"], "public_key": r["public_key"], "status": r["status"]}
            for r in rows
        ],
    }
