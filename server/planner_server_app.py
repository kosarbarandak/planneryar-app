from __future__ import annotations

import argparse
from pathlib import Path

from planner_server import (
    create_app as _create_base_app,
)

from planner_mobile_sync import (
    _origins,
    register_mobile_sync,
)


def create_app(
    project_dir=None,
    *,
    data_dir=None,
    allowed_origins=(),
    allow_insecure_localhost=False,
):
    """Build the combined panel, auth and sync app.

    Call once in a fresh process before serving requests.

    This function does not start a server or create
    sample accounts.

    The original planner database is not migrated
    into the sync store.
    """
    origins = tuple(
        sorted(_origins(allowed_origins))
    )

    state = (
        Path(data_dir).expanduser().resolve()
        if data_dir
        else Path(__file__).resolve().parent
        / "server_state"
    )

    app = _create_base_app(
        project_dir,
        data_dir=state,
        allowed_origins=origins,
        allow_insecure_localhost=allow_insecure_localhost,
    )

    auth_service = app.extensions.get(
        "planner_mobile_auth_v1"
    )

    if auth_service is None:
        raise RuntimeError(
            "The mobile authentication service is missing."
        )

    register_mobile_sync(
        app,
        auth_service,
        database_path=state / "mobile_sync_v1.sqlite3",
        allowed_origins=origins,
        allow_insecure_localhost=allow_insecure_localhost,
    )

    return app


def main(argv=None):
    parser = argparse.ArgumentParser(
        description=(
            "Combined planner panel/auth/sync "
            "local test launcher."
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
            "Both certificate and key are required together."
        )

    if args.local_http and args.cert:
        parser.error(
            "Choose local HTTP or HTTPS, not both."
        )

    if not args.local_http and not args.cert:
        parser.error(
            "Explicit local HTTP or a certificate/key "
            "pair is required."
        )

    if args.cert and (
        not Path(args.cert).is_file()
        or not Path(args.key).is_file()
    ):
        parser.error(
            "Certificate or key file not found."
        )

    try:
        origins = tuple(
            sorted(_origins(args.origin))
        )
    except ValueError:
        parser.error(
            "Invalid browser origin."
        )

    app = create_app(
        args.project,
        data_dir=args.data_dir,
        allowed_origins=origins,
        allow_insecure_localhost=args.local_http,
    )

    context = (
        (args.cert, args.key)
        if args.cert
        else None
    )

    # Local development only.
    # Do not expose this development server to the internet.
    # Production HTTPS/proxy settings need deployment setup.
    app.run(
        host="127.0.0.1",
        port=args.port,
        debug=False,
        use_reloader=False,
        ssl_context=context,
    )


if __name__ == "__main__":
    main()