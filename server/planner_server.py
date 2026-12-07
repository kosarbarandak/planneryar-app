from __future__ import annotations

import argparse
import importlib.util
import os
import secrets
import sqlite3
import sys
from pathlib import Path

import os as _os
_DATABASE_URL = _os.environ.get("DATABASE_URL", "").strip()
_IS_PG = _DATABASE_URL.startswith("postgres")
if _IS_PG:
    try:
        import psycopg2, psycopg2.extras
    except ImportError:
        psycopg2 = None
        psycopg2_extras = None

from planner_mobile_auth import register_mobile_auth


def _read_user(
    database_path,
    *,
    username=None,
    user_id=None,
):
    if _IS_PG and psycopg2 is not None:
        try:
            c = psycopg2.connect(_DATABASE_URL)
            cur = c.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
            if username is not None:
                cur.execute(
                    "SELECT id,esm,nam_karbari,ramz_hash,tavallod,faal FROM karbaran WHERE nam_karbari=%s",
                    (username.lower().strip(),),
                )
            else:
                cur.execute(
                    "SELECT id,esm,nam_karbari,ramz_hash,tavallod,faal FROM karbaran WHERE id=%s",
                    (user_id,),
                )
            row = cur.fetchone()
            cur.close(); c.close()
            return None if row is None else dict(row)
        except Exception as e:
            print(f"_read_user pg fallback: {e}", flush=True)
            pass
    uri = (
        Path(database_path).resolve().as_uri()
        + "?mode=ro"
    )

    db = sqlite3.connect(
        uri,
        uri=True,
        timeout=5,
    )

    db.row_factory = sqlite3.Row

    try:
        if username is not None:
            row = db.execute(
                "SELECT id,esm,nam_karbari,ramz_hash,"
                "tavallod,faal "
                "FROM karbaran "
                "WHERE nam_karbari=?",
                (username.lower().strip(),),
            ).fetchone()
        else:
            row = db.execute(
                "SELECT id,esm,nam_karbari,ramz_hash,"
                "tavallod,faal "
                "FROM karbaran "
                "WHERE id=?",
                (user_id,),
            ).fetchone()

        return None if row is None else dict(row)
    finally:
        db.close()


def _public_account(row):
    if row is None:
        return None

    return {
        "id": row["id"],
        "username": row["nam_karbari"],
        "display_name": row["esm"],
        "birthday": row["tavallod"],
        "active": row["faal"] == 1,
    }


def _cookie_secret(path):
    path = Path(path)

    try:
        descriptor = os.open(
            str(path),
            os.O_WRONLY
            | os.O_CREAT
            | os.O_EXCL
            | getattr(os, "O_BINARY", 0),
            0o600,
        )
    except FileExistsError:
        value = path.read_bytes()
    else:
        with os.fdopen(descriptor, "wb") as stream:
            value = secrets.token_bytes(64)
            stream.write(value)
            stream.flush()
            os.fsync(stream.fileno())

    if len(value) != 64:
        raise RuntimeError(
            "Invalid server cookie secret file; "
            "do not reset it automatically."
        )

    return value


def _load_legacy(project):
    # Never reuse account/config modules from another project.
    for name in ("config", "database", "karbar"):
        loaded = sys.modules.get(name)

        if loaded is not None:
            source = getattr(
                loaded,
                "__file__",
                None,
            )

            if (
                source is None
                or Path(source).resolve().parent != project
            ):
                raise RuntimeError(
                    "Start the planner server "
                    "in a clean Python process."
                )

    module_name = "_planneryar_legacy_server"

    if module_name in sys.modules:
        raise RuntimeError(
            "The legacy planner server "
            "has already been loaded."
        )

    sys.path.insert(0, str(project))

    specification = importlib.util.spec_from_file_location(
        module_name,
        project / "app.py",
    )

    if (
        specification is None
        or specification.loader is None
    ):
        raise RuntimeError(
            "The original planner app cannot be loaded."
        )

    module = importlib.util.module_from_spec(
        specification
    )

    sys.modules[module_name] = module

    try:
        specification.loader.exec_module(module)
    except BaseException:
        sys.modules.pop(module_name, None)
        raise

    return module


def create_app(
    project_dir=None,
    *,
    data_dir=None,
    allowed_origins=(),
    allow_insecure_localhost=False,
):
    """Create the combined Flask app without starting a server.

    The original panel keeps its routes and database.

    Existing initialization and sample-account functions
    are not called.

    Use a fresh process and call this factory once.

    Production hosting and trusted reverse-proxy
    configuration are separate.
    """
    configured = (
        project_dir
        or os.environ.get("PLANNER_PYTHON_PROJECT")
    )

    if not configured:
        raise RuntimeError(
            "The existing Python project directory "
            "is required."
        )

    project = Path(
        configured
    ).expanduser().resolve()

    for filename in (
        "app.py",
        "config.py",
        "database.py",
        "karbar.py",
        "planner.db",
    ):
        if not (project / filename).is_file():
            raise RuntimeError(
                "The selected directory is not "
                "the existing planner project."
            )

    database_path = project / "planner.db"

    # Read-only check: do not create or migrate this database.
    db = sqlite3.connect(
        database_path.as_uri() + "?mode=ro",
        uri=True,
        timeout=5,
    )

    try:
        db.execute(
            "SELECT id,esm,nam_karbari,ramz_hash,"
            "tavallod,faal "
            "FROM karbaran LIMIT 0"
        )
    finally:
        db.close()

    from werkzeug.security import (
        check_password_hash,
        generate_password_hash,
    )

    dummy_hash = generate_password_hash(
        secrets.token_urlsafe(32)
    )

    def authenticate(username, password):
        row = _read_user(
            database_path,
            username=username,
        )

        stored_hash = (
            dummy_hash
            if row is None
            else row["ramz_hash"]
        )

        try:
            correct = check_password_hash(
                stored_hash,
                password,
            )
        except (TypeError, ValueError):
            return None

        if (
            not correct
            or row is None
            or row["faal"] != 1
        ):
            return None

        return _public_account(row)

    def load_user(user_id):
        return _public_account(
            _read_user(
                database_path,
                user_id=user_id,
            )
        )

    legacy = _load_legacy(project)

    actual_config = sys.modules.get("config")

    actual_database = getattr(
        actual_config,
        "DATABASE_PATH",
        None,
    )

    if (
        actual_database is None
        or Path(actual_database).resolve() != database_path
    ):
        raise RuntimeError(
            "The original server database path "
            "does not match the selected project."
        )

    app = legacy.app

    state = (
        Path(data_dir).expanduser().resolve()
        if data_dir
        else Path(__file__).resolve().parent
        / "server_state"
    )

    state.mkdir(
        parents=True,
        exist_ok=True,
    )

    app.config.update(
        DEBUG=False,
        TESTING=False,
        SECRET_KEY=_cookie_secret(
            state / "cookie_secret.bin"
        ),
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        SESSION_COOKIE_SECURE=not allow_insecure_localhost,
    )

    service = register_mobile_auth(
        app,
        authenticate,
        load_user,
        database_path=state / "mobile_auth_v1.sqlite3",
        allowed_origins=allowed_origins,
        allow_insecure_localhost=allow_insecure_localhost,
    )

    app.extensions[
        "planner_mobile_auth_v1"
    ] = service

    return app


def main(argv=None):
    parser = argparse.ArgumentParser(
        description=(
            "Local planner server integration "
            "test launcher."
        )
    )

    parser.add_argument(
        "--project",
        required=True,
    )

    parser.add_argument("--data-dir")

    parser.add_argument(
        "--port",
        type=int,
        default=5001,
    )

    parser.add_argument(
        "--origin",
        action="append",
        default=[],
    )

    parser.add_argument(
        "--local-http",
        action="store_true",
    )

    parser.add_argument("--cert")
    parser.add_argument("--key")

    args = parser.parse_args(argv)

    if not 1 <= args.port <= 65535:
        parser.error("Invalid port.")

    if bool(args.cert) != bool(args.key):
        parser.error(
            "Both certificate and key "
            "are required together."
        )

    if args.local_http and args.cert:
        parser.error(
            "Choose local HTTP or HTTPS, not both."
        )

    if not args.local_http and not args.cert:
        parser.error(
            "Use explicit local HTTP for testing, "
            "or provide a certificate and key."
        )

    if args.cert and (
        not Path(args.cert).is_file()
        or not Path(args.key).is_file()
    ):
        parser.error(
            "Certificate or key file not found."
        )

    app = create_app(
        args.project,
        data_dir=args.data_dir,
        allowed_origins=args.origin,
        allow_insecure_localhost=args.local_http,
    )

    context = (
        (args.cert, args.key)
        if args.cert
        else None
    )

    # Development only: do not expose this launcher to the internet.
    app.run(
        host="127.0.0.1",
        port=args.port,
        debug=False,
        use_reloader=False,
        ssl_context=context,
    )


if __name__ == "__main__":
    main()