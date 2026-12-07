"""Signed access documents over HTTP, for the Flutter app.

Mounted as a separate Blueprint, so nothing in planner_server.py,
planner_mobile_auth.py or planner_mobile_sync.py has to change. The
module is registered on the SAME Flask app that is served on port 5001;
the admin console is a separate app on port 5002 (see
planner_admin_app.py) and its session never mixes with the planner app.

Endpoints (all under /mobile/v1/access)

    GET  /keys         public keys, with status. No auth, no secrets.
    GET  /status       current entitlement for the bearer token's account.
    POST /refresh      re-issues the signed document.

Rules that come from the decisions list, and are visible in the code:

1. A token is required for /status and /refresh. Expired accounts can
   still authenticate here: this endpoint never asks whether the account
   may USE the planner, only what its entitlement is. That is how an
   expired user learns about an upgrade.
2. Nothing here can extend a trial. The only clock that matters is the
   signed document's exp, and only activate_trial() (once, atomically)
   ever sets it.
3. A missing or corrupt access store fails closed with a clear error; no
   document is issued and no new period is created.
4. Rate limiting is per account and stops the "retry storm while offline"
   pattern. A 429 is a normal answer, not an error to be thrown at the
   user; the app backs off.
"""

from __future__ import annotations

import time
from collections import defaultdict, deque

import planner_access as pa

BLUEPRINT_NAME = "planner_access_v1"
PREFIX = "/mobile/v1/access"
ALLOWED_METHODS = "GET, POST, OPTIONS"
ALLOWED_HEADERS = "Authorization, Content-Type, Accept"

# per account, per minute
STATUS_LIMIT = 12
REFRESH_LIMIT = 6
WINDOW_SECONDS = 60


class RateLimiter:
    """In-process sliding window. One instance per app."""

    def __init__(self, limit, window=WINDOW_SECONDS):
        self._limit = limit
        self._window = window
        self._hits = defaultdict(deque)

    def allow(self, key, now=None):
        moment = time.monotonic() if now is None else now
        bucket = self._hits[key]
        while bucket and moment - bucket[0] > self._window:
            bucket.popleft()
        if len(bucket) >= self._limit:
            retry = int(self._window - (moment - bucket[0])) + 1
            return False, max(retry, 1)
        bucket.append(moment)
        return True, 0


def register_planner_access(
    app,
    *,
    auth_service,
    data_dir,
    product,
    allowed_origins=(),
    allow_insecure_localhost=False,
    signer=None,
):
    """Register the access endpoints on the served app."""
    from flask import Blueprint, jsonify, request
    from werkzeug.exceptions import HTTPException

    if BLUEPRINT_NAME in app.blueprints:
        raise RuntimeError("The access endpoints are already registered.")

    if auth_service is None:
        raise TypeError("A server authentication service is required.")

    origins = frozenset(allowed_origins)
    bp = Blueprint(BLUEPRINT_NAME, __name__, url_prefix=PREFIX)

    status_limit = RateLimiter(STATUS_LIMIT)
    refresh_limit = RateLimiter(REFRESH_LIMIT)

    def current_signer():
        return signer or pa.Signer.from_environment()

    def account_id():
        user = auth_service.require_user()
        return str(user["id"])

    def access_conn(create=False):
        return pa.open_store(data_dir, create=create)

    def fail(code, status, message):
        return jsonify({"schema": 1, "code": code, "message": message}), status

    @bp.before_request
    def guard():
        local = request.remote_addr in {"127.0.0.1", "::1"}
        if not request.is_secure and not (allow_insecure_localhost and local):
            return fail("https_required", 403, "اتصال امن لازم است.")
        origin = request.headers.get("Origin")
        if origin is not None and origin not in origins:
            return fail("origin_not_allowed", 403, "مبدأ مجاز نیست.")
        if request.method == "OPTIONS":
            requested = {
                item.strip().lower()
                for item in request.headers.get(
                    "Access-Control-Request-Headers", ""
                ).split(",")
                if item.strip()
            }
            method = request.headers.get("Access-Control-Request-Method", "")
            if method not in {"GET", "POST"} or not requested <= {
                "authorization",
                "content-type",
                "accept",
            }:
                return fail("invalid_preflight", 400, "درخواست پیش‌پرواز نامعتبر است.")
        return None

    @bp.after_request
    def headers(response):
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        origin = request.headers.get("Origin")
        response.vary.add("Origin")
        if origin in origins:
            response.headers["Access-Control-Allow-Origin"] = origin
            response.headers["Access-Control-Allow-Methods"] = ALLOWED_METHODS
            response.headers["Access-Control-Allow-Headers"] = ALLOWED_HEADERS
            response.headers["Access-Control-Max-Age"] = "600"
        return response

    @bp.errorhandler(pa.AccessError)
    def access_error(error):
        code = getattr(error, "code", "access_error")
        status = {
            "access_store_missing": 503,
            "access_store_corrupt": 503,
            "signing_key_missing": 503,
            "access_not_found": 404,
            "access_conflict": 409,
        }.get(code, 400)
        return fail(code, status, error.message)

    @bp.errorhandler(Exception)
    def unexpected(error):
        if isinstance(error, HTTPException):
            return error
        # No stack trace, no internal text in the response.
        return fail("internal_error", 500, "خطای داخلی سرور.")

    def document_body(conn, account, limit, bucket):
        allowed, retry = limit.allow(bucket)
        if not allowed:
            response = fail(
                "rate_limited",
                429,
                "درخواست‌ها زیاد بود؛ چند لحظه بعد دوباره تلاش کن.",
            )
            response[0].headers["Retry-After"] = str(retry)
            return response

        # The first successful online login is what starts a trial, and
        # this is the only place that can happen. It is idempotent.
        doc = pa.issue_for_login(conn, account, current_signer())
        decision = pa.decision(conn, account)
        return (
            jsonify(
                {
                    "schema": 1,
                    "access": decision,
                    "document": doc,
                }
            ),
            200,
        )

    @bp.route("/keys", methods=["GET", "OPTIONS"])
    def keys():
        if request.method == "OPTIONS":
            return "", 204
        signer_now = current_signer()
        try:
            conn = access_conn()
        except pa.AccessStoreMissing:
            # Publishing the current public key needs no entitlement data,
            # so a missing store does not block it. A corrupt store does.
            return (
                jsonify(
                    {
                        "schema": 1,
                        "current": signer_now.kid,
                        "keys": [
                            {
                                "kid": signer_now.kid,
                                "status": "active",
                            }
                        ],
                    }
                ),
                200,
            )
        try:
            payload = pa.publish_keys(conn, signer_now)
        finally:
            conn.close()
        return jsonify({"schema": 1, **payload}), 200

    @bp.route("/status", methods=["GET", "OPTIONS"])
    def status():
        if request.method == "OPTIONS":
            return "", 204
        account = account_id()
        conn = access_conn()
        try:
            decision = pa.decision(conn, account)
        finally:
            conn.close()
        return (
            jsonify(
                {
                    "schema": 1,
                    "access": decision,
                    "server_now": int(time.time()),
                }
            ),
            200,
        )

    @bp.route("/refresh", methods=["POST", "OPTIONS"])
    def refresh():
        if request.method == "OPTIONS":
            return "", 204
        account = account_id()
        conn = access_conn()
        try:
            # Reached only with a valid token, including for expired
            # accounts: this is the path that lets an upgrade arrive.
            return document_body(conn, account, refresh_limit, f"r:{account}")
        finally:
            conn.close()

    app.register_blueprint(bp)
    app.extensions["planner_access_v1"] = {
        "prefix": PREFIX,
        "product": product,
        "data_dir": str(data_dir),
        "signer": signer,
    }
    return bp
