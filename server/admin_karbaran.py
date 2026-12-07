"""Admin section for creating and maintaining planner accounts.

Design notes (reviewed against the existing project):

* Permission is decided ONLY from the database: karbaran.modir = 1 AND
  karbaran.faal = 1 for the id in the session. No username grants admin.
* Every state-changing request is a POST and requires a CSRF token that
  lives in the session and is compared in constant time.
* Deleting users is intentionally not implemented. Only activate and
  deactivate, plus setting a new password.
* Deactivating the last active administrator is refused. The check and
  the update happen inside one IMMEDIATE transaction so two concurrent
  requests cannot both pass.
* Existing tables are reused as they are. No table and no column is
  created, dropped or altered here.
* No existing password or hash is ever read for display. An admin can
  only set a new password.
* This module is registered on the SAME Flask app object that is served
  on port 5001 (planner_server_app.create_app -> planner_server.create_app).
"""

from __future__ import annotations

import re
import secrets
import sqlite3

from flask import (
    Blueprint,
    abort,
    redirect,
    render_template,
    request,
    session,
    url_for,
)
from werkzeug.security import generate_password_hash

from config import DATABASE_PATH
from database import bekhoon, sakhtan_jadvalha

bp = Blueprint("admin_karbaran", __name__, url_prefix="/admin")

# Same rule the mobile login endpoint applies to usernames
# (planner_mobile_auth._NAME), so a created account can really sign in.
USERNAME_RULE = re.compile(r"[a-z0-9][a-z0-9_.@-]{0,159}", re.ASCII)

MIN_PASSWORD = 8
MAX_PASSWORD = 200
MAX_NAME = 80

CSRF_FIELD = "csrf_token"
_CSRF_KEY = "admin_csrf"


# ---------------------------------------------------------------- helpers


def _connection():
    conn = sqlite3.connect(DATABASE_PATH, timeout=10)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def _csrf_token() -> str:
    token = session.get(_CSRF_KEY)
    if not isinstance(token, str) or len(token) < 32:
        token = secrets.token_urlsafe(32)
        session[_CSRF_KEY] = token
    return token


def _csrf_ok() -> bool:
    sent = request.form.get(CSRF_FIELD, "")
    expected = session.get(_CSRF_KEY)
    if not isinstance(expected, str) or not expected:
        return False
    if not isinstance(sent, str) or not sent:
        return False
    return secrets.compare_digest(sent, expected)


def _account_row(karbar_id):
    return bekhoon(
        "SELECT id, esm, nam_karbari, tavallod, modir, faal "
        "FROM karbaran WHERE id = ?",
        (karbar_id,),
        yeki=True,
    )


def _current_admin():
    """The signed-in account, only when it is an active administrator."""
    karbar_id = session.get("karbar_id")
    if karbar_id is None:
        return None
    row = _account_row(karbar_id)
    if row is None:
        return None
    if row["modir"] != 1 or row["faal"] != 1:
        return None
    return row


def niaz_be_modir(view):
    """Real access control, checked per request against the database."""

    def negahban(*args, **kwargs):
        if "karbar_id" not in session:
            return redirect(url_for("vorood"))
        if _current_admin() is None:
            # Signed in but not an active admin: no hint, no partial page.
            abort(403)
        return view(*args, **kwargs)

    negahban.__name__ = getattr(view, "__name__", "negahban")
    negahban.__doc__ = getattr(view, "__doc__", None)
    return negahban


def _fail(message, status=400):
    return (
        render_template(
            "admin_karbaran_payam.html",
            message=message,
            status=status,
        ),
        status,
    )


def _text(raw, limit):
    value = (raw or "").strip()
    if len(value) > limit:
        raise ValueError("too long")
    return value


def _username(raw):
    value = (raw or "").strip().lower()
    if not USERNAME_RULE.fullmatch(value):
        raise ValueError("bad username")
    return value


def _password(raw):
    if not isinstance(raw, str):
        raise ValueError("bad password")
    if len(raw) < MIN_PASSWORD:
        raise ValueError("short")
    if len(raw) > MAX_PASSWORD:
        raise ValueError("long")
    if "\x00" in raw:
        raise ValueError("nul")
    return raw


def _active_admin_count(conn, excluding_id=None):
    if excluding_id is None:
        sql = "SELECT COUNT(*) AS n FROM karbaran WHERE modir = 1 AND faal = 1"
        params = ()
    else:
        sql = (
            "SELECT COUNT(*) AS n FROM karbaran "
            "WHERE modir = 1 AND faal = 1 AND id <> ?"
        )
        params = (excluding_id,)
    return conn.execute(sql, params).fetchone()["n"]


def _create_account(esm, username, password, tavallod):
    """INSERT in one transaction; the unique index protects the username."""
    conn = _connection()
    try:
        conn.execute("BEGIN IMMEDIATE")
        row = conn.execute(
            "SELECT id FROM karbaran WHERE nam_karbari = ?",
            (username,),
        ).fetchone()
        if row is not None:
            conn.rollback()
            return None
        from karbar import alan

        conn.execute(
            "INSERT INTO karbaran "
            "(esm, nam_karbari, ramz_hash, tavallod, modir, tarikh_sakht) "
            "VALUES (?, ?, ?, ?, 0, ?)",
            (esm, username, generate_password_hash(password), tavallod, alan()),
        )
        new_id = conn.execute("SELECT last_insert_rowid() AS id").fetchone()["id"]
        conn.commit()
        return new_id
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def _set_active(karbar_id, active):
    """Activate or deactivate, refusing to remove the last active admin."""
    conn = _connection()
    try:
        conn.execute("BEGIN IMMEDIATE")
        row = conn.execute(
            "SELECT id, modir, faal FROM karbaran WHERE id = ?",
            (karbar_id,),
        ).fetchone()
        if row is None:
            conn.rollback()
            return "missing"
        if not active and row["modir"] == 1 and row["faal"] == 1:
            if _active_admin_count(conn, excluding_id=karbar_id) == 0:
                conn.rollback()
                return "last_admin"
        conn.execute(
            "UPDATE karbaran SET faal = ? WHERE id = ?",
            (1 if active else 0, karbar_id),
        )
        conn.commit()
        return "ok"
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


# ------------------------------------------------------------------ views


@bp.get("")
@bp.get("/")
@niaz_be_modir
def index():
    rows = bekhoon(
        "SELECT id, esm, nam_karbari, tavallod, modir, faal, tarikh_sakht "
        "FROM karbaran ORDER BY id ASC"
    )
    return render_template(
        "admin_karbaran.html",
        mode="list",
        rows=rows,
        csrf_token=_csrf_token(),
        notice=request.args.get("ok", ""),
    )


@bp.route("/new", methods=["GET", "POST"])
@niaz_be_modir
def new_account():
    error = ""
    values = {"esm": "", "nam_karbari": "", "tavallod": ""}

    if request.method == "POST":
        if not _csrf_ok():
            abort(400)

        values = {
            "esm": (request.form.get("esm") or "").strip(),
            "nam_karbari": (request.form.get("nam_karbari") or "").strip(),
            "tavallod": (request.form.get("tavallod") or "").strip(),
        }
        password = request.form.get("ramz") or ""
        repeat = request.form.get("ramz_tekrar") or ""

        try:
            esm = _text(values["esm"], MAX_NAME)
            if not esm:
                raise ValueError("esm")
            username = _username(values["nam_karbari"])
            tavallod = _text(values["tavallod"], 5)
            if tavallod and not re.fullmatch(r"\d{2}-\d{2}", tavallod):
                raise ValueError("tavallod")
            _password(password)
            if password != repeat:
                error = "رمز و تکرار آن یکسان نیست."
                raise ValueError("repeat")
        except ValueError:
            if not error:
                error = (
                    "ورودی نامعتبر است: نام نمایشی لازم است، نام کاربری باید "
                    "انگلیسی و با حرف یا رقم شروع شود و رمز حداقل "
                    f"{MIN_PASSWORD} نویسه باشد."
                )
        else:
            new_id = _create_account(esm, username, password, tavallod)
            if new_id is None:
                error = "این نام کاربری قبلا ثبت شده است."
            else:
                # Same default categories the first-run routine gives.
                from daste import pishfarz_bede

                pishfarz_bede(new_id)
                return redirect(url_for("admin_karbaran.index", ok="created"))

    return render_template(
        "admin_karbaran.html",
        mode="new",
        error=error,
        values=values,
        csrf_token=_csrf_token(),
    )


@bp.route("/<int:karbar_id>", methods=["GET", "POST"])
@niaz_be_modir
def edit_account(karbar_id):
    row = _account_row(karbar_id)
    if row is None:
        abort(404)

    error = ""

    if request.method == "POST":
        if not _csrf_ok():
            abort(400)

        action = request.form.get("action", "")

        if action == "profile":
            try:
                esm = _text(request.form.get("esm"), MAX_NAME)
                if not esm:
                    raise ValueError("esm")
                username = _username(request.form.get("nam_karbari"))
                tavallod = _text(request.form.get("tavallod"), 5)
                if tavallod and not re.fullmatch(r"\d{2}-\d{2}", tavallod):
                    raise ValueError("tavallod")
            except ValueError:
                error = "اطلاعات وارد شده معتبر نیست."
            else:
                taken = bekhoon(
                    "SELECT id FROM karbaran WHERE nam_karbari = ? AND id <> ?",
                    (username, karbar_id),
                    yeki=True,
                )
                if taken is not None:
                    error = "این نام کاربری برای حساب دیگری ثبت شده است."
                else:
                    from database import benevis

                    benevis(
                        "UPDATE karbaran SET esm = ?, nam_karbari = ?, "
                        "tavallod = ? WHERE id = ?",
                        (esm, username, tavallod, karbar_id),
                    )
                    return redirect(
                        url_for(
                            "admin_karbaran.edit_account",
                            karbar_id=karbar_id,
                            ok="saved",
                        )
                    )

        elif action == "password":
            password = request.form.get("ramz") or ""
            repeat = request.form.get("ramz_tekrar") or ""
            try:
                _password(password)
                if password != repeat:
                    error = "رمز و تکرار آن یکسان نیست."
            except ValueError:
                if not error:
                    error = f"رمز باید حداقل {MIN_PASSWORD} نویسه باشد."
            else:
                from karbar import taghir_ramz

                taghir_ramz(karbar_id, password)
                return redirect(
                    url_for(
                        "admin_karbaran.edit_account",
                        karbar_id=karbar_id,
                        ok="password",
                    )
                )

        elif action == "toggle":
            want_active = request.form.get("active", "") == "1"
            result = _set_active(karbar_id, want_active)
            if result == "last_admin":
                error = (
                    "این حساب تنها مدیر فعال است؛ غیرفعال کردنش مجاز نیست. "
                    "اول مدیر فعال دیگری تعیین کن."
                )
            elif result == "missing":
                abort(404)
            else:
                return redirect(
                    url_for(
                        "admin_karbaran.edit_account",
                        karbar_id=karbar_id,
                        ok="active" if want_active else "inactive",
                    )
                )

        else:
            abort(400)

        row = _account_row(karbar_id)

    return render_template(
        "admin_karbaran.html",
        mode="edit",
        row=row,
        error=error,
        csrf_token=_csrf_token(),
        notice=request.args.get("ok", ""),
        is_self=session.get("karbar_id") == karbar_id,
    )


# ------------------------------------------------------------ registration


def register_admin_karbaran(app):
    """Register on the app that is actually served on port 5001.

    Building the tables is the same idempotent call the planner already
    makes on startup (CREATE TABLE IF NOT EXISTS only), so the admin
    section can never depend on an uninitialised database.
    """
    sakhtan_jadvalha()
    if "admin_karbaran" in app.blueprints:
        raise RuntimeError("The admin section is already registered.")
    app.register_blueprint(bp)
    return bp
