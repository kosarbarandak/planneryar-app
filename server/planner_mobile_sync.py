from __future__ import annotations

import json
import re
import sqlite3
from pathlib import Path
from urllib.parse import urlsplit

from planner_mobile_sync_store import (
    MAX_BATCH_BYTES,
    MAX_INTEGER,
    MobileSyncError,
    MobileSyncStore,
)


def _origins(values):
    result = frozenset(values)

    for value in result:
        if not isinstance(value, str):
            raise ValueError(
                "Invalid browser origin."
            )

        parsed = urlsplit(value)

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
                "Invalid browser origin."
            )

        try:
            port = parsed.port
        except ValueError:
            raise ValueError(
                "Invalid browser origin."
            ) from None

        if (
            not parsed.hostname
            or (
                port is not None
                and not 1 <= port <= 65535
            )
        ):
            raise ValueError(
                "Invalid browser origin."
            )

    return result


def _number(
    text,
    default,
    minimum,
    maximum,
):
    if text is None:
        return default

    if (
        not isinstance(text, str)
        or not re.fullmatch(
            r"0|[1-9][0-9]{0,15}",
            text,
        )
    ):
        raise MobileSyncError(
            400,
            "invalid_query",
        )

    value = int(text)

    if not minimum <= value <= maximum:
        raise MobileSyncError(
            400,
            "invalid_query",
        )

    return value


def _pairs(items):
    result = {}

    for key, value in items:
        if key in result:
            raise ValueError(
                "Duplicate JSON field."
            )

        result[key] = value

    return result


def _constant(value):
    raise ValueError(
        "Invalid JSON constant."
    )


def register_mobile_sync(
    app,
    auth_service,
    *,
    database_path=None,
    allowed_origins=(),
    allow_insecure_localhost=False,
):
    """Register before serving requests.

    Does not start a server.

    User identity comes exclusively from auth_service.

    This does not import or migrate existing Python
    planner domain records.
    """
    from flask import Blueprint, g, request
    from werkzeug.exceptions import HTTPException

    if "planner_mobile_sync_v1" in app.blueprints:
        raise RuntimeError(
            "Mobile sync has already been registered."
        )

    if not callable(
        getattr(
            auth_service,
            "require_user",
            None,
        )
    ):
        raise TypeError(
            "A server authentication service is required."
        )

    origins = _origins(allowed_origins)

    store = MobileSyncStore(
        database_path
        or Path(app.instance_path)
        / "planner_mobile_sync_v1.sqlite3"
    )

    bp = Blueprint(
        "planner_mobile_sync_v1",
        __name__,
        url_prefix="/mobile/v1/sync",
    )

    def respond(payload, status=200):
        # Preserve UTF-8 Persian text instead of ASCII escaping.
        # Escaping could exceed the byte-bounded page size.
        encoded = json.dumps(
            payload,
            ensure_ascii=False,
            sort_keys=True,
            separators=(",", ":"),
            allow_nan=False,
        ).encode("utf-8")

        if len(encoded) > MAX_BATCH_BYTES:
            raise MobileSyncError(
                507,
                "response_capacity",
            )

        return app.response_class(
            encoded,
            status=status,
            mimetype="application/json",
        )

    @bp.errorhandler(MobileSyncError)
    def sync_error(error):
        return respond(
            {
                "schema": 1,
                "error": error.code,
            },
            error.status,
        )

    @bp.errorhandler(sqlite3.Error)
    def database_error(error):
        code = (
            getattr(
                error,
                "sqlite_errorcode",
                0,
            )
            or 0
        )

        status = (
            507
            if code & 255 == sqlite3.SQLITE_FULL
            else 503
        )

        return respond(
            {
                "schema": 1,
                "error": "sync_storage_unavailable",
            },
            status,
        )

    @bp.errorhandler(RuntimeError)
    def storage_state_error(error):
        return respond(
            {
                "schema": 1,
                "error": "sync_storage_invalid",
            },
            503,
        )

    @bp.errorhandler(HTTPException)
    def http_error(error):
        return respond(
            {
                "schema": 1,
                "error": "invalid_http_request",
            },
            error.code or 400,
        )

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
            raise MobileSyncError(
                403,
                "https_required",
            )

        origin = request.headers.get("Origin")

        if (
            origin is not None
            and origin not in origins
        ):
            raise MobileSyncError(
                403,
                "origin_not_allowed",
            )

        if request.method == "OPTIONS":
            method = request.headers.get(
                "Access-Control-Request-Method",
                "",
            )

            header = request.headers.get(
                "Access-Control-Request-Headers",
                "",
            )

            names = {
                item.strip().lower()
                for item in header.split(",")
                if item.strip()
            }

            if (
                method not in {"GET", "POST"}
                or not names <= {
                    "authorization",
                    "content-type",
                    "accept",
                }
            ):
                raise MobileSyncError(
                    400,
                    "invalid_preflight",
                )

            return None

        user = auth_service.require_user()
        g.planner_sync_user_id = user["id"]
        return None

    @bp.after_request
    def response_headers(response):
        response.headers[
            "Cache-Control"
        ] = "no-store"

        response.headers[
            "X-Content-Type-Options"
        ] = "nosniff"

        response.vary.add("Origin")
        origin = request.headers.get("Origin")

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
        "/push",
        methods=["POST", "OPTIONS"],
    )
    def push():
        if request.method == "OPTIONS":
            return "", 204

        if request.args:
            raise MobileSyncError(
                400,
                "unexpected_query",
            )

        if request.mimetype != "application/json":
            raise MobileSyncError(
                415,
                "json_required",
            )

        maximum = 2 * MAX_BATCH_BYTES

        if (
            request.content_length is not None
            and request.content_length > maximum
        ):
            raise MobileSyncError(
                413,
                "request_too_large",
            )

        raw = request.stream.read(maximum + 1)

        if len(raw) > maximum:
            raise MobileSyncError(
                413,
                "request_too_large",
            )

        try:
            payload = json.loads(
                raw.decode("utf-8"),
                object_pairs_hook=_pairs,
                parse_constant=_constant,
            )
        except (
            ValueError,
            UnicodeError,
            RecursionError,
        ):
            raise MobileSyncError(
                400,
                "invalid_json",
            ) from None

        status, result = store.push(
            g.planner_sync_user_id,
            payload,
        )

        return respond(
            result,
            status,
        )

    @bp.route(
        "/pull",
        methods=["GET", "OPTIONS"],
    )
    def pull():
        if request.method == "OPTIONS":
            return "", 204

        if set(request.args) - {"cursor", "limit"}:
            raise MobileSyncError(
                400,
                "unexpected_query",
            )

        for key in request.args:
            if len(request.args.getlist(key)) != 1:
                raise MobileSyncError(
                    400,
                    "duplicate_query",
                )

        cursor = _number(
            request.args.get("cursor"),
            0,
            0,
            MAX_INTEGER,
        )

        limit = _number(
            request.args.get("limit"),
            100,
            1,
            100,
        )

        result = store.pull(
            g.planner_sync_user_id,
            cursor,
            limit,
        )

        return respond(result)

    app.register_blueprint(bp)

    app.extensions[
        "planner_mobile_sync_v1"
    ] = store

    return store