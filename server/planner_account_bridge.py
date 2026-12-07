"""Two-phase account + entitlement creation.

The problem this file solves

A planner account lives in planner.db (karbaran). An entitlement lives in
the access store. These are two separate SQLite files, so no single
transaction can cover both. A crash between the two steps would otherwise
produce either

  * an account with no entitlement  (access silently missing), or
  * an entitlement for an account that does not exist, or
  * a duplicate account when the admin clicks again after a failure.

The order used here is deliberate:

  1. reserve()   writes a row in the access store, status='pending',
                 holding the intended username and kind. Nothing exists
                 in planner.db yet.  -> "intent recorded"
  2. the account is inserted into planner.db (karbaran.nam_karbari is
     UNIQUE, so a second attempt cannot create a second row).
  3. commit()    creates the entitlement row for the new account id and
                 marks the reservation 'done'.

If the process dies anywhere:

  * before 2: a 'pending' reservation with no account. reconcile() marks
    it 'abandoned'. No account, no entitlement, nothing to clean by hand.
  * between 2 and 3: a 'pending' reservation whose username now exists in
    planner.db. reconcile() finds the id and finishes step 3. No duplicate
    account, no missing entitlement.

Every step is idempotent, so "try again" is always safe.

Nothing in this file changes planner.db's structure. It only inserts one
karbaran row through the project's own karbar.sakhtan().
"""

from __future__ import annotations

import sqlite3
import time
from dataclasses import dataclass

import planner_access as pa

PROVISION_TABLE = """
CREATE TABLE IF NOT EXISTS provision (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    username     TEXT    NOT NULL,
    esm          TEXT    NOT NULL,
    kind         TEXT    NOT NULL CHECK (kind IN ('trial','permanent')),
    status       TEXT    NOT NULL CHECK (status IN ('pending','done','abandoned')),
    account_id   TEXT,
    created_at   INTEGER NOT NULL,
    updated_at   INTEGER NOT NULL,
    detail       TEXT    NOT NULL DEFAULT ''
);

CREATE UNIQUE INDEX IF NOT EXISTS provision_open_username
    ON provision (username) WHERE status = 'pending';
"""

# A pending reservation older than this is reconciled instead of trusted.
STALE_SECONDS = 0  # reconcile any pending row it can decide about


def ensure_tables(conn):
    conn.executescript(PROVISION_TABLE)


@dataclass(frozen=True)
class Reservation:
    id: int
    username: str
    esm: str
    kind: str
    status: str
    account_id: str | None


def _row_to_reservation(row) -> Reservation:
    return Reservation(
        id=row["id"],
        username=row["username"],
        esm=row["esm"],
        kind=row["kind"],
        status=row["status"],
        account_id=row["account_id"],
    )


def reservation(conn, reservation_id) -> Reservation:
    row = conn.execute(
        "SELECT id, username, esm, kind, status, account_id "
        "FROM provision WHERE id = ?",
        (reservation_id,),
    ).fetchone()
    if row is None:
        raise pa.AccessNotFound("درخواست ساخت پیدا نشد.")
    return _row_to_reservation(row)


def open_reservations(conn):
    rows = conn.execute(
        "SELECT id, username, esm, kind, status, account_id "
        "FROM provision WHERE status = 'pending' ORDER BY id ASC"
    ).fetchall()
    return [_row_to_reservation(r) for r in rows]


# ------------------------------------------------------------- phase 1


def reserve(conn, *, esm, username, kind, actor=""):
    """Record the intent. Raises AccessConflict if one is already pending
    for the same username (the admin must reconcile it first)."""
    if kind not in pa.KINDS:
        raise pa.AccessConflict("نوع دسترسی نامعتبر است.")
    moment = int(time.time())
    ensure_tables(conn)

    with pa.write_txn(conn):
        pending = conn.execute(
            "SELECT id FROM provision WHERE username = ? AND status = 'pending'",
            (username,),
        ).fetchone()
        if pending is not None:
            raise pa.AccessConflict(
                "برای این نام کاربری یک ساخت ناتمام وجود دارد؛ "
                "اول وضعیت آن بررسی شود."
            )
        cursor = conn.execute(
            "INSERT INTO provision "
            "(username, esm, kind, status, account_id, created_at, updated_at, detail) "
            "VALUES (?, ?, ?, 'pending', NULL, ?, ?, ?)",
            (username, esm, kind, moment, moment, f"actor={actor}"),
        )
        reservation_id = cursor.lastrowid
    return reservation(conn, reservation_id)


# ------------------------------------------------------- phase 2 helper


def find_account_id(planner_db_path, username):
    """Read only. Returns karbaran.id or None."""
    conn = sqlite3.connect(str(planner_db_path), timeout=10)
    try:
        conn.row_factory = sqlite3.Row
        row = conn.execute(
            "SELECT id FROM karbaran WHERE nam_karbari = ?",
            (username.strip().lower(),),
        ).fetchone()
        return None if row is None else str(row["id"])
    finally:
        conn.close()


# ------------------------------------------------------------- phase 3


def commit(conn, reservation_id, account_id, *, actor=""):
    """Create the entitlement and close the reservation. Idempotent."""
    res = reservation(conn, reservation_id)
    if res.status == "done":
        return pa.read_access(conn, res.account_id or account_id)
    if res.status == "abandoned":
        raise pa.AccessConflict("این درخواست قبلاً رها شده است.")

    access = pa.grant(conn, account_id, res.kind, actor=actor, note="provision")
    moment = int(time.time())
    with pa.write_txn(conn):
        conn.execute(
            "UPDATE provision SET status = 'done', account_id = ?, "
            "updated_at = ? WHERE id = ?",
            (str(account_id), moment, reservation_id),
        )
        pa._log(conn, account_id, "provision_done", actor, f"res={reservation_id}")
    return access


def abandon(conn, reservation_id, *, reason="", actor=""):
    if reservation(conn, reservation_id).status != "pending":
        return
    moment = int(time.time())
    with pa.write_txn(conn):
        conn.execute(
            "UPDATE provision SET status = 'abandoned', updated_at = ?, "
            "detail = ? WHERE id = ? AND status = 'pending'",
            (moment, f"{reason} actor={actor}", reservation_id),
        )


# ----------------------------------------------------------- reconcile


def reconcile(conn, planner_db_path, *, actor="reconcile"):
    """Finish or drop every pending reservation. Returns a short report.

    Decision rule, deterministic and read-only on planner.db:
      username exists  -> finish commit() with its id
      username absent  -> abandon  (nothing was created)
    """
    ensure_tables(conn)
    report = []
    for res in open_reservations(conn):
        account_id = find_account_id(planner_db_path, res.username)
        if account_id is None:
            abandon(conn, res.id, reason="no account row", actor=actor)
            report.append({"reservation": res.id, "action": "abandoned"})
        else:
            commit(conn, res.id, account_id, actor=actor)
            report.append(
                {
                    "reservation": res.id,
                    "action": "finalized",
                    "account_id": account_id,
                }
            )
    return report


# ------------------------------------------------------ one-call flow


def create_account(
    conn,
    planner_db_path,
    *,
    esm,
    username,
    password,
    tavallod="",
    kind=pa.TRIAL,
    actor="",
):
    """Reserve -> create in planner.db -> commit.

    A failure between the phases leaves a 'pending' reservation that
    reconcile() can decide without guessing.
    """
    res = reserve(conn, esm=esm, username=username, kind=kind, actor=actor)

    # Step 2: create the account through the project's own function.
    import karbar  # imported late so this module stays importable on its own

    existing = karbar.ba_nam(username)
    if existing is not None:
        # A previous attempt already created it: finalize, do not duplicate.
        return commit(conn, res.id, existing["id"], actor=actor), "existing"

    karbar_id = karbar.sakhtan(esm, username, password, tavallod=tavallod)
    try:
        from daste import pishfarz_bede

        pishfarz_bede(karbar_id)
    except Exception:
        # Default categories are cosmetic; never let them break provisioning.
        pass

    return commit(conn, res.id, karbar_id, actor=actor), "created"
