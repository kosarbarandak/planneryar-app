from __future__ import annotations

import hashlib
import json
import re
import secrets
import sqlite3
import time
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlsplit


_NAME = re.compile(
    r"[a-z0-9][a-z0-9_.@-]{0,159}",
    re.ASCII,
)

_ID = re.compile(
    r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}",
    re.ASCII,
)

_TOKEN = re.compile(
    r"[A-Za-z0-9_-]{43}",
    re.ASCII,
)


class MobileAuthError(Exception):
    def __init__(self, status, code):
        super().__init__(code)
        self.status = status
        self.code = code


def _utc(timestamp):
    return datetime.fromtimestamp(
        timestamp,
        timezone.utc,
    ).isoformat(
        timespec="microseconds"
    ).replace("+00:00", "Z")


def _account(raw):
    if raw is None:
        raise MobileAuthError(
            401,
            "invalid_credentials",
        )

    try:
        data = dict(raw)
        user_id = str(data["id"])
        username = data["username"]
        name = data["display_name"]
        birthday = data.get("birthday")
        active = data["active"]
    except Exception:
        raise MobileAuthError(
            503,
            "account_adapter_error",
        ) from None

    if active is not True:
        raise MobileAuthError(
            403,
            "account_unavailable",
        )

    if not _ID.fullmatch(user_id):
        raise MobileAuthError(
            503,
            "account_adapter_error",
        )

    if (
        not isinstance(username, str)
        or not _NAME.fullmatch(username)
    ):
        raise MobileAuthError(
            503,
            "account_adapter_error",
        )

    if (
        not isinstance(name, str)
        or len(name) > 512
        or "\x00" in name
    ):
        raise MobileAuthError(
            503,
            "account_adapter_error",
        )

    if birthday is not None and (
        not isinstance(birthday, str)
        or len(birthday) > 64
        or "\x00" in birthday
    ):
        raise MobileAuthError(
            503,
            "account_adapter_error",
        )

    return {
        "id": user_id,
        "username": username,
        "display_name": name,
        "birthday": birthday,
    }


class MobileAuthService:
    """Separate token database.

    This service never opens or changes the planner database.

    authenticate(username, password) and load_user(string_id)
    must return:

    {
        id,
        username,
        display_name,
        birthday,
        active: bool,
    }

    Or return None.

    Password checking belongs to the existing backend adapter.
    Session expiry is not purchase expiry.
    """

    def __init__(
        self,
        database_path,
        authenticate,
        load_user,
        session_seconds=30 * 24 * 60 * 60,
    ):
        if (
            not callable(authenticate)
            or not callable(load_user)
        ):
            raise TypeError(
                "Account adapters are required."
            )

        if (
            type(session_seconds) is not int
            or not 300 <= session_seconds <= 90 * 86400
        ):
            raise ValueError(
                "Invalid session lifetime."
            )

        self._path = Path(database_path).resolve()
        self._path.parent.mkdir(
            parents=True,
            exist_ok=True,
        )

        self._authenticate = authenticate
        self._load_user = load_user
        self._session_seconds = session_seconds

        with self._connection() as db:
            db.execute("PRAGMA journal_mode=WAL")

            with db:
                db.execute("BEGIN IMMEDIATE")

                version = db.execute(
                    "PRAGMA user_version"
                ).fetchone()[0]

                if version not in (0, 1):
                    raise RuntimeError(
                        "Unsupported mobile auth database version."
                    )

                if version == 0:
                    tables = db.execute(
                        "SELECT name FROM sqlite_master "
                        "WHERE type='table' "
                        "AND name NOT LIKE 'sqlite_%'"
                    ).fetchall()

                    if tables:
                        raise RuntimeError(
                            "Refusing to reuse a nonempty foreign database."
                        )

                    db.execute(
                        "CREATE TABLE mobile_sessions ("
                        "token_hash TEXT PRIMARY KEY, "
                        "user_id TEXT NOT NULL, "
                        "created INTEGER NOT NULL, "
                        "expires INTEGER NOT NULL)"
                    )

                    db.execute(
                        "CREATE INDEX mobile_session_expiry "
                        "ON mobile_sessions(expires)"
                    )

                    db.execute(
                        "CREATE TABLE mobile_login_limits ("
                        "bucket TEXT PRIMARY KEY, "
                        "attempts INTEGER NOT NULL, "
                        "until_time INTEGER NOT NULL)"
                    )

                    db.execute(
                        "PRAGMA user_version=1"
                    )

                db.execute(
                    "SELECT token_hash,user_id,created,expires "
                    "FROM mobile_sessions LIMIT 0"
                )

                db.execute(
                    "SELECT bucket,attempts,until_time "
                    "FROM mobile_login_limits LIMIT 0"
                )

    @contextmanager
    def _connection(self):
        db = sqlite3.connect(
            str(self._path),
            timeout=5,
            isolation_level=None,
        )

        try:
            db.execute("PRAGMA busy_timeout=5000")
            db.execute("PRAGMA synchronous=FULL")
            yield db
        finally:
            db.close()

    def _limit(self, username, peer, now):
        buckets = [
            ("user:" + username, 10),
            ("peer:" + str(peer or "unknown"), 100),
        ]

        with self._connection() as db, db:
            db.execute("BEGIN IMMEDIATE")

            db.execute(
                "DELETE FROM mobile_login_limits "
                "WHERE until_time<=?",
                (now,),
            )

            count = db.execute(
                "SELECT count(*) FROM mobile_login_limits"
            ).fetchone()[0]

            if count >= 20000:
                raise MobileAuthError(
                    503,
                    "login_capacity",
                )

            for raw, maximum in buckets:
                key = hashlib.sha256(
                    raw.encode("utf-8")
                ).hexdigest()

                row = db.execute(
                    "SELECT attempts "
                    "FROM mobile_login_limits "
                    "WHERE bucket=?",
                    (key,),
                ).fetchone()

                if row is not None and row[0] >= maximum:
                    raise MobileAuthError(
                        429,
                        "rate_limited",
                    )

                db.execute(
                    "INSERT INTO mobile_login_limits "
                    "VALUES(?,?,?) "
                    "ON CONFLICT(bucket) DO UPDATE "
                    "SET attempts=attempts+1",
                    (key, 1, now + 900),
                )

    def login(self, username, password, peer):
        if (
            not isinstance(username, str)
            or not isinstance(password, str)
        ):
            raise MobileAuthError(
                400,
                "invalid_request",
            )

        username = username.strip().lower()

        if (
            not _NAME.fullmatch(username)
            or not password
            or len(password) > 4096
            or "\x00" in password
        ):
            raise MobileAuthError(
                400,
                "invalid_request",
            )

        now = int(time.time())
        self._limit(username, peer, now)

        try:
            raw = self._authenticate(
                username,
                password,
            )
        except Exception:
            raise MobileAuthError(
                503,
                "account_backend_unavailable",
            ) from None

        account = _account(raw)

        if account["username"] != username:
            raise MobileAuthError(
                503,
                "account_adapter_error",
            )

        token = secrets.token_urlsafe(32)
        expires = now + self._session_seconds

        fingerprint = hashlib.sha256(
            token.encode("ascii")
        ).hexdigest()

        with self._connection() as db, db:
            db.execute("BEGIN IMMEDIATE")

            db.execute(
                "DELETE FROM mobile_sessions "
                "WHERE expires<=?",
                (now,),
            )

            db.execute(
                "INSERT INTO mobile_sessions "
                "VALUES(?,?,?,?)",
                (
                    fingerprint,
                    account["id"],
                    now,
                    expires,
                ),
            )

        return {
            "schema": 1,
            "verified": True,
            "verified_at": _utc(now),
            "account": account,
            "session": {
                "access_token": token,
                "expires_at": _utc(expires),
            },
        }

    def verify_token(self, token):
        if (
            not isinstance(token, str)
            or not _TOKEN.fullmatch(token)
        ):
            raise MobileAuthError(
                401,
                "invalid_session",
            )

        fingerprint = hashlib.sha256(
            token.encode("ascii")
        ).hexdigest()

        with self._connection() as db:
            row = db.execute(
                "SELECT user_id,expires "
                "FROM mobile_sessions "
                "WHERE token_hash=?",
                (fingerprint,),
            ).fetchone()

        if row is None or row[1] <= int(time.time()):
            raise MobileAuthError(
                401,
                "invalid_session",
            )

        try:
            raw = self._load_user(row[0])
        except Exception:
            raise MobileAuthError(
                503,
                "account_backend_unavailable",
            ) from None

        account = _account(raw)

        if account["id"] != row[0]:
            raise MobileAuthError(
                503,
                "account_adapter_error",
            )

        return account

    def revoke_token(self, token):
        if (
            not isinstance(token, str)
            or not _TOKEN.fullmatch(token)
        ):
            raise MobileAuthError(
                401,
                "invalid_session",
            )

        fingerprint = hashlib.sha256(
            token.encode("ascii")
        ).hexdigest()

        with self._connection() as db:
            db.execute(
                "DELETE FROM mobile_sessions "
                "WHERE token_hash=?",
                (fingerprint,),
            )

    def require_user(self):
        from flask import request

        header = request.headers.get(
            "Authorization",
            "",
        )

        if not header.startswith("Bearer "):
            raise MobileAuthError(
                401,
                "invalid_session",
            )

        return self.verify_token(header[7:])


def _json_pairs(pairs):
    result = {}

    for key, value in pairs:
        if key in result:
            raise ValueError(
                "Duplicate JSON field."
            )

        result[key] = value

    return result


def _bad_constant(value):
    raise ValueError(
        "Invalid JSON constant."
    )


def register_mobile_auth(
    app,
    authenticate,
    load_user,
    *,
    database_path=None,
    allowed_origins=(),
    allow_insecure_localhost=False,
    session_seconds=30 * 24 * 60 * 60,
):
    """Register once, before serving requests.

    Does not start a server.

    HTTPS reverse proxies require separately reviewed
    trusted-proxy configuration.

    X-Forwarded-* headers are deliberately not trusted.
    """
    from flask import Blueprint, jsonify, request

    origins = frozenset(allowed_origins)

    for origin in origins:
        parsed = urlsplit(origin)

        local = parsed.hostname in {
            "localhost",
            "127.0.0.1",
            "::1",
        }

        if (
            parsed.scheme not in {"https", "http"}
            or not parsed.netloc
            or parsed.username is not None
            or parsed.password is not None
            or parsed.path
            or parsed.query
            or parsed.fragment
            or (
                parsed.scheme == "http"
                and not local
            )
        ):
            raise ValueError(
                "Invalid allowed browser origin."
            )

    service = MobileAuthService(
        database_path
        or Path(app.instance_path)
        / "planner_mobile_auth_v1.sqlite3",
        authenticate,
        load_user,
        session_seconds,
    )

    bp = Blueprint(
        "planner_mobile_auth_v1",
        __name__,
        url_prefix="/mobile/v1/auth",
    )

    @app.errorhandler(MobileAuthError)
    def auth_error(error):
        response = jsonify({
            "schema": 1,
            "error": error.code,
        })

        response.status_code = error.status
        response.headers["Cache-Control"] = "no-store"

        if error.status == 429:
            response.headers["Retry-After"] = "900"

        return response

    @bp.before_request
    def guard():
        local = request.remote_addr in {
            "127.0.0.1",
            "::1",
        }

        if (
            not request.is_secure
            and not (
                allow_insecure_localhost
                and local
            )
        ):
            raise MobileAuthError(
                403,
                "https_required",
            )

        origin = request.headers.get("Origin")

        if origin is not None and origin not in origins:
            raise MobileAuthError(
                403,
                "origin_not_allowed",
            )

        if request.method == "OPTIONS":
            method = request.headers.get(
                "Access-Control-Request-Method",
                "",
            )

            headers = request.headers.get(
                "Access-Control-Request-Headers",
                "",
            )

            requested = {
                item.strip().lower()
                for item in headers.split(",")
                if item.strip()
            }

            if (
                method not in {"GET", "POST"}
                or not requested <= {
                    "authorization",
                    "content-type",
                    "accept",
                }
            ):
                raise MobileAuthError(
                    400,
                    "invalid_preflight",
                )

    @bp.after_request
    def response_headers(response):
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"

        origin = request.headers.get("Origin")
        response.vary.add("Origin")

        if origin in origins:
            response.headers[
                "Access-Control-Allow-Origin"
            ] = origin

            response.headers[
                "Access-Control-Allow-Methods"
            ] = "GET, POST, OPTIONS"

            response.headers[
                "Access-Control-Allow-Headers"
            ] = "Authorization, Content-Type, Accept"

            response.headers[
                "Access-Control-Max-Age"
            ] = "600"

        return response

    @bp.route(
        "/login",
        methods=["POST", "OPTIONS"],
    )
    def login():
        if request.method == "OPTIONS":
            return "", 204

        if request.mimetype != "application/json":
            raise MobileAuthError(
                415,
                "json_required",
            )

        maximum = 32 * 1024

        if (
            request.content_length is not None
            and request.content_length > maximum
        ):
            raise MobileAuthError(
                413,
                "request_too_large",
            )

        raw = request.stream.read(maximum + 1)

        if len(raw) > maximum:
            raise MobileAuthError(
                413,
                "request_too_large",
            )

        try:
            data = json.loads(
                raw.decode("utf-8"),
                object_pairs_hook=_json_pairs,
                parse_constant=_bad_constant,
            )
        except (
            ValueError,
            UnicodeError,
            RecursionError,
        ):
            raise MobileAuthError(
                400,
                "invalid_json",
            ) from None

        if (
            not isinstance(data, dict)
            or type(data.get("schema")) is not int
            or data["schema"] != 1
        ):
            raise MobileAuthError(
                400,
                "invalid_request",
            )

        result = service.login(
            data.get("username"),
            data.get("password"),
            request.remote_addr,
        )

        return jsonify(result)

    @bp.route(
        "/me",
        methods=["GET", "OPTIONS"],
    )
    def me():
        if request.method == "OPTIONS":
            return "", 204

        return jsonify({
            "schema": 1,
            "account": service.require_user(),
        })

    @bp.route(
        "/logout",
        methods=["POST", "OPTIONS"],
    )
    def logout():
        if request.method == "OPTIONS":
            return "", 204

        header = request.headers.get(
            "Authorization",
            "",
        )

        if not header.startswith("Bearer "):
            raise MobileAuthError(
                401,
                "invalid_session",
            )

        service.revoke_token(header[7:])

        return jsonify({
            "schema": 1,
            "ok": True,
        })

    app.register_blueprint(bp)
    return service