"""The 5001 service, unchanged, plus the access endpoints.

Why this is a wrapper and not an edit

planner_server_app.py already works: it loads the legacy panel, registers
mobile auth and registers mobile sync. Rewriting it would put working
login and storage at risk for no benefit. This file imports the base
factory, adds the sync blueprint exactly as planner_server_app does, then
adds one more Blueprint (the access endpoints) to the same app object and
serves that object.

Two folders are involved, and Python only searches the script's folder:

  C:\\P_project\\                       config.py, karbar.py, planner_access.py …
  C:\\planner_flutter\\server\\           planner_server.py, planner_mobile_sync.py …

So the import paths are set up explicitly below. Override the server
folder with PLANNER_SERVER_DIR if it ever moves.

Where the signing key comes from

  1. PLANNER_ACCESS_PRIVATE_KEY       base64url key in an environment value
  2. PLANNER_ACCESS_PRIVATE_KEY_FILE  a file containing that value
  3. %USERPROFILE%\\.planner_keys\\access_signing.key   (default)

The key is read, never printed. If none of these exist the process stops
before it serves anything: no half-working state, no unsigned documents.

Registering the current public key into the store is explicit:

    python planner_server_with_access.py --register-key --project C:\\P_project

Run (local, replaces the previous launcher):

    python planner_server_with_access.py --project C:\\P_project --port 5001 ^
        --local-http --origin http://localhost:7028
"""

from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

DEFAULT_PRODUCT = "planneryar"
DEFAULT_KEY_FILE = Path.home() / ".planner_keys" / "access_signing.key"


def _bootstrap_paths():
    """Put both folders on sys.path before importing project modules."""
    script_dir = Path(__file__).resolve().parent            # C:\\P_project
    candidates = []

    configured = os.environ.get("PLANNER_SERVER_DIR", "").strip()
    if configured:
        candidates.append(Path(configured).expanduser())

    candidates.append(script_dir)
    candidates.append(script_dir / "server")
    candidates.append(Path(r"C:\planner_flutter\server"))

    added = []
    for folder in candidates:
        text = str(folder)
        if folder.is_dir() and text not in sys.path:
            sys.path.insert(0, text)
            added.append(text)

    try:
        import planner_server  # noqa: F401
        import planner_mobile_sync  # noqa: F401
    except ImportError as error:
        raise SystemExit(
            "STOP: server modules not found ({0}).\n"
            "Set PLANNER_SERVER_DIR to the folder that contains "
            "planner_server.py and planner_mobile_sync.py.\n"
            "Folders tried:\n  {1}".format(error.name, "\n  ".join(added))
        )
    return added


def _state_dir(data_dir):
    if data_dir:
        return Path(data_dir).expanduser().resolve()
    return Path(__file__).resolve().parent / "server_state"


def _signer():
    """Build the signer, or stop with a clear message."""
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

    import planner_access as pa

    product = (
        os.environ.get("PLANNER_ACCESS_PRODUCT", "").strip() or DEFAULT_PRODUCT
    )

    raw_text = os.environ.get("PLANNER_ACCESS_PRIVATE_KEY", "").strip()

    if not raw_text:
        configured = os.environ.get("PLANNER_ACCESS_PRIVATE_KEY_FILE", "").strip()
        key_file = Path(configured).expanduser() if configured else DEFAULT_KEY_FILE
        if not key_file.is_file():
            raise pa.SigningKeyMissing(
                "کلید امضای سرور پیدا نشد؛ سندی صادر نمی‌شود. "
                f"مسیر مورد انتظار: {key_file}"
            )
        raw_text = key_file.read_text(encoding="utf-8").strip()

    if not raw_text:
        raise pa.SigningKeyMissing("فایل کلید خالی است؛ سندی صادر نمی‌شود.")

    private_key = Ed25519PrivateKey.from_private_bytes(pa.b64u_decode(raw_text))
    public_raw = private_key.public_key().public_bytes(
        serialization.Encoding.Raw,
        serialization.PublicFormat.Raw,
    )
    return pa.Signer(
        private_key,
        pa.key_fingerprint(pa.b64u(public_raw)),
        product=product,
    )


def _public_of(signer):
    from cryptography.hazmat.primitives import serialization

    raw = signer._key.public_key().public_bytes(  # noqa: SLF001
        serialization.Encoding.Raw,
        serialization.PublicFormat.Raw,
    )
    return __import__("planner_access").b64u(raw)


def register_current_key(data_dir, signer):
    """Explicitly mark this key as the active signing key.

    A corrupt store is refused (restore it from a backup; do not overwrite
    it). A missing store is created here, because registering a key is an
    explicit operation, not a side effect of somebody signing in.
    """
    import time

    import planner_access as pa

    conn = pa.open_store(data_dir, create=True)
    try:
        kid = pa.register_key(conn, _public_of(signer), status="active")
        others = conn.execute(
            "SELECT kid FROM key_registry WHERE status = 'active' AND kid <> ?",
            (kid,),
        ).fetchall()
        for row in others:
            conn.execute(
                "UPDATE key_registry SET status = 'rotated', changed_at = ? "
                "WHERE kid = ?",
                (int(time.time()), row["kid"]),
            )
        return kid
    finally:
        conn.close()


def build_app(*, project_dir, data_dir=None, allowed_origins=(),
              allow_insecure_localhost=False, signer=None):
    """Same app as planner_server_app.create_app, plus access endpoints."""
    import planner_access_api as access_api
    from planner_mobile_sync import _origins, register_mobile_sync
    from planner_server import create_app as _create_base_app

    state = _state_dir(data_dir)
    origins = tuple(sorted(_origins(allowed_origins)))

    app = _create_base_app(
        project_dir,
        data_dir=state,
        allowed_origins=origins,
        allow_insecure_localhost=allow_insecure_localhost,
    )

    auth_service = app.extensions.get("planner_mobile_auth_v1")
    if auth_service is None:
        raise RuntimeError("The mobile authentication service is missing.")

    # Same registration planner_server_app performs, kept identical so the
    # sync store and its rules do not drift between the two launchers.
    if "planner_mobile_sync_v1" not in app.blueprints:
        register_mobile_sync(
            app,
            auth_service,
            database_path=state / "mobile_sync_v1.sqlite3",
            allowed_origins=origins,
            allow_insecure_localhost=allow_insecure_localhost,
        )

    access_api.register_planner_access(
        app,
        auth_service=auth_service,
        data_dir=state,
        product=os.environ.get("PLANNER_ACCESS_PRODUCT", "").strip() or DEFAULT_PRODUCT,
        allowed_origins=origins,
        allow_insecure_localhost=allow_insecure_localhost,
        signer=signer,
    )
    return app


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Planner service with signed access documents (local)."
    )
    parser.add_argument("--project", required=True)
    parser.add_argument("--data-dir")
    parser.add_argument("--port", type=int, default=5001)
    parser.add_argument("--origin", action="append", default=[])
    parser.add_argument("--local-http", action="store_true")
    parser.add_argument("--cert")
    parser.add_argument("--key")
    parser.add_argument(
        "--register-key",
        action="store_true",
        help="Record the current public key as active, then exit.",
    )
    args = parser.parse_args(argv)

    if not 1 <= args.port <= 65535:
        parser.error("Invalid port.")
    if bool(args.cert) != bool(args.key):
        parser.error("Both certificate and key are required together.")
    if args.local_http and args.cert:
        parser.error("Choose local HTTP or HTTPS, not both.")

    _bootstrap_paths()

    import planner_access as pa

    try:
        signer = _signer()
    except pa.SigningKeyMissing as error:
        print("STOP:", error.message)
        return 2

    if args.register_key:
        kid = register_current_key(_state_dir(args.data_dir), signer)
        print("active kid:", kid)
        print("public   :", _public_of(signer))
        return 0

    if not args.local_http and not args.cert:
        parser.error("Explicit local HTTP or a certificate/key pair is required.")

    from planner_mobile_sync import _origins

    try:
        origins = tuple(sorted(_origins(args.origin)))
    except ValueError:
        parser.error("Invalid browser origin.")

    app = build_app(
        project_dir=args.project,
        data_dir=args.data_dir,
        allowed_origins=origins,
        allow_insecure_localhost=args.local_http,
        signer=signer,
    )

    context = (args.cert, args.key) if args.cert else None
    print(f"  serving on http{'s' if context else ''}://127.0.0.1:{args.port}")
    print("  access endpoints: /mobile/v1/access/{keys,status,refresh}")
    app.run(
        host="127.0.0.1",
        port=args.port,
        debug=False,
        use_reloader=False,
        ssl_context=context,
    )


if __name__ == "__main__":
    sys.exit(main())
