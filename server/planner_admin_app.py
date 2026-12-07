"""The admin console, as a genuinely separate Flask app.

Why a second app and not a Blueprint

SESSION_COOKIE_NAME, SECRET_KEY and the session interface are application
level settings in Flask. A Blueprint cannot have its own cookie. So the
console is its own app, on its own port (127.0.0.1:5002), with

  * its own SECRET_KEY   (a leaked planner key changes nothing here)
  * its own cookie name  (the two sessions cannot overwrite each other)
  * its own cookie path  ("/", but a different name, so no collision)

Ports alone do not separate cookies: cookies are not port scoped. The
separation here comes from the cookie NAME and the SECRET_KEY. That is
why both are set explicitly and why the names are different.

What it shares with the planner is exactly what it must share: the same
planner.db and the same karbaran rows. Accounts created here are the
accounts that sign in to the Flutter app.

Admin entry is not gated on any planner subscription:
  * the admin sign-in reads karbaran directly
  * it requires modir = 1 and faal = 1
  * it never consults the access store, so a missing entitlement row
    cannot lock the administrator out of the very screen that fixes it
"""

from __future__ import annotations

import os
import re
import secrets
import sqlite3
import time
from datetime import datetime, timedelta, timezone

import planner_access as pa
import planner_account_bridge as bridge

# --- Postgres support for Render + Neon ---
import os as _os_planner
_DATABASE_URL = _os_planner.environ.get("DATABASE_URL", "").strip()
_IS_POSTGRES = _DATABASE_URL.startswith("postgres")
if _IS_POSTGRES:
    try:
        import psycopg2 as _psycopg2
        import psycopg2.extras as _pg_extras
    except ImportError:
        _psycopg2 = None
        _pg_extras = None
    class _PGCursorWrapper:
        def __init__(self, cur):
            self._cur = cur
        def fetchone(self):
            r = self._cur.fetchone()
            return dict(r) if r is not None else None
        def fetchall(self):
            rows = self._cur.fetchall()
            return [dict(r) for r in rows]
        def close(self):
            try: self._cur.close()
            except: pass
    class _PGConnWrapper:
        def __init__(self, conn):
            self._conn = conn
            self._last_cur = None
        def execute(self, sql, params=()):
            # PRAGMA is sqlite only
            if sql.strip().upper().startswith("PRAGMA"):
                class _Dummy:
                    def fetchone(self): return None
                    def fetchall(self): return []
                return _Dummy()
            sql_pg = sql.replace("?", "%s")
            cur = self._conn.cursor(cursor_factory=_pg_extras.RealDictCursor)
            cur.execute(sql_pg, params)
            self._last_cur = cur
            return _PGCursorWrapper(cur)
        def commit(self):
            self._conn.commit()
        def close(self):
            try:
                if self._last_cur: self._last_cur.close()
            except: pass
            try: self._conn.close()
            except: pass
        # for compatibility with code that does conn.cursor()
        def cursor(self, *a, **kw):
            return self._conn.cursor(*a, **kw)


ADMIN_PORT = 5002
ADMIN_COOKIE = "planner_admin_session"
USERNAME_RULE = re.compile(r"[a-z0-9][a-z0-9_.@-]{0,159}", re.ASCII)
MIN_PASSWORD = 8
MAX_PASSWORD = 200
MAX_NAME = 80
CSRF_KEY = "admin_csrf"

# Iran is UTC+03:30 all year (DST was abolished in 1401), so a fixed offset
# is correct and needs no tzdata package on Windows. utc_stamp is the exact
# readable stamp check_access.py already prints, so the two never disagree.
TEHRAN_TZ = timezone(timedelta(hours=3, minutes=30), "Asia/Tehran")

STATE_LABELS = {
    "active": "فعال",
    "expired": "منقضی",
    "not_activated": "فعال سازی نشده",
}


def state_label(state):
    return STATE_LABELS.get(state, "بدون ردیف")


def utc_stamp(value):
    """Same readable stamp as check_access.py; empty for a missing value."""
    if value in (None, "", 0):
        return ""
    try:
        return datetime.fromtimestamp(int(value), tz=timezone.utc).strftime(
            "%Y-%m-%d %H:%M UTC"
        )
    except (TypeError, ValueError, OverflowError, OSError):
        return ""


def readable_time(value):
    """Jalali date + Tehran clock, from the project's own calendar_utils."""
    if value in (None, "", 0):
        return ""
    try:
        moment = datetime.fromtimestamp(int(value), tz=TEHRAN_TZ)
    except (TypeError, ValueError, OverflowError, OSError):
        return ""
    try:
        import calendar_utils as taghvim

        jalali = taghvim.format_full(
            taghvim.jdatetime.date.fromgregorian(date=moment.date())
        )
    except (ImportError, AttributeError, TypeError, ValueError):
        jalali = moment.strftime("%Y-%m-%d")
    return f"{jalali} {moment:%H:%M} تهران"


def created_label(value):
    """tarikh_sakht is already a local ISO string, not a Unix number."""
    text = str(value or "").strip()
    return text.replace("T", " ") if text else ""


def _planner_db_path():
    from config import DATABASE_PATH

    return DATABASE_PATH


def _data_dir():
    """Where the access store lives. Same default as the 5001 service."""
    configured = os.environ.get("PLANNER_ACCESS_DIR", "").strip()
    if configured:
        return configured
    here = os.path.dirname(os.path.abspath(__file__))
    return os.path.join(here, "server_state")


def _access_conn(create=False):
    return pa.open_store(_data_dir(), create=create)


def _planner_conn():
    if _IS_POSTGRES and _psycopg2 is not None:
        conn = _psycopg2.connect(_DATABASE_URL)
        conn.autocommit = False
        return _PGConnWrapper(conn)
    conn = sqlite3.connect(_planner_db_path(), timeout=10)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def _admin_row(karbar_id):
    """Read karbaran directly: no subscription check is involved."""
    conn = _planner_conn()
    try:
        return conn.execute(
            "SELECT id, esm, nam_karbari, tavallod, modir, faal, "
            "tarikh_sakht FROM karbaran WHERE id = ?",
            (karbar_id,),
        ).fetchone()
    finally:
        conn.close()


def create_admin_app(*, secret_key=None, allowed_origins=(), insecure_localhost=True):
    from flask import Flask

    key = (secret_key or os.environ.get("PLANNER_ADMIN_SECRET", "")).strip()
    if not key:
        raise RuntimeError(
            "PLANNER_ADMIN_SECRET is required. The admin console does not "
            "start with a default or empty secret."
        )

    here = os.path.dirname(os.path.abspath(__file__))
    app = Flask(
        "planner_admin",
        template_folder=os.path.join(here, "admin_templates"),
        static_folder=None,
    )
    app.config.update(
        SECRET_KEY=key,
        SESSION_COOKIE_NAME=ADMIN_COOKIE,
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        SESSION_COOKIE_SECURE=not insecure_localhost,
        PERMANENT_SESSION_LIFETIME=60 * 60 * 8,
        MAX_CONTENT_LENGTH=64 * 1024,
    )

    register_routes(app)
    return app


def register_routes(app):
    from flask import abort, redirect, render_template, request, session, url_for

    def csrf():
        token = session.get(CSRF_KEY)
        if not isinstance(token, str) or len(token) < 32:
            token = secrets.token_urlsafe(32)
            session[CSRF_KEY] = token
        return token

    def csrf_ok():
        sent = request.form.get("csrf_token", "")
        expected = session.get(CSRF_KEY)
        if not isinstance(sent, str) or not isinstance(expected, str):
            return False
        if not sent or not expected:
            return False
        return secrets.compare_digest(sent, expected)

    def signed_in_admin():
        karbar_id = session.get("karbar_id")
        if karbar_id is None:
            return None
        row = _admin_row(karbar_id)
        if row is None or row["modir"] != 1 or row["faal"] != 1:
            return None
        return row

    def require_admin(view):
        from functools import wraps

        @wraps(view)
        def guard(*args, **kwargs):
            if "karbar_id" not in session:
                return redirect(url_for("admin_login"))
            if signed_in_admin() is None:
                session.clear()
                abort(403)
            return view(*args, **kwargs)

        return guard

    # ------------------------------------------------------------ sign in

    @app.route("/", methods=["GET"])
    def admin_root():
        if signed_in_admin() is None:
            return redirect(url_for("admin_login"))
        return redirect(url_for("admin_list"))

    @app.route("/vorood", methods=["GET", "POST"])
    def admin_login():
        error = ""
        if request.method == "POST":
            if not csrf_ok():
                abort(400)
            username = (request.form.get("nam_karbari") or "").strip().lower()
            password = request.form.get("ramz") or ""

            ok = False
            if USERNAME_RULE.fullmatch(username) and password:
                from werkzeug.security import check_password_hash

                conn = _planner_conn()
                try:
                    row = conn.execute(
                        "SELECT id, ramz_hash, modir, faal FROM karbaran "
                        "WHERE nam_karbari = ?",
                        (username,),
                    ).fetchone()
                finally:
                    conn.close()
                if row is not None and row["modir"] == 1 and row["faal"] == 1:
                    try:
                        ok = check_password_hash(row["ramz_hash"], password)
                    except (TypeError, ValueError):
                        ok = False
                    if ok:
                        session.clear()
                        session["karbar_id"] = row["id"]
                        session["admin"] = True
                        csrf()
                        return redirect(url_for("admin_list"))
            # Same message for wrong password and non-admin: no probing.
            error = "نام کاربری یا رمز مدیر درست نیست."
        return render_template("admin_login.html", error=error, csrf_token=csrf()), 200

    @app.route("/khorooj", methods=["POST"])
    def admin_logout():
        if not csrf_ok():
            abort(400)
        session.clear()
        return redirect(url_for("admin_login"))

    # ------------------------------------------------------------- list

    def _access_details(account_id):
        """Read-only: the entitlement row plus the last 20 log lines."""
        try:
            conn = _access_conn()
        except pa.AccessStoreMissing:
            try:
                c2 = _access_conn(create=True)
                c2.close()
                conn = _access_conn()
            except pa.AccessError as error:
                return None, [], error.message
        except pa.AccessError as error:
            return None, [], error.message
        try:
            row = conn.execute(
                "SELECT kind, starts_at, ends_at, activated_at, revision, "
                "updated_at, note FROM access WHERE account_id = ?",
                (str(account_id),),
            ).fetchone()
            lines = conn.execute(
                "SELECT at, event, actor, detail FROM access_log "
                "WHERE account_id = ? ORDER BY id DESC LIMIT 20",
                (str(account_id),),
            ).fetchall()
        except sqlite3.DatabaseError:
            return None, [], "انبار دسترسی قابل خواندن نیست."
        finally:
            conn.close()
        history = [
            {
                "at_label": readable_time(line["at"]),
                "at_utc": utc_stamp(line["at"]),
                "event": line["event"],
                "actor": line["actor"],
                "detail": line["detail"],
            }
            for line in lines
        ]
        detail = None
        if row is not None:
            detail = {
                "kind_label": "آزمایشی" if row["kind"] == "trial" else "دائمی",
                "starts_at_label": readable_time(row["starts_at"]),
                "ends_at_label": readable_time(row["ends_at"]),
                "ends_at_utc": utc_stamp(row["ends_at"]),
                "activated_at_label": readable_time(row["activated_at"]),
                "updated_at_label": readable_time(row["updated_at"]),
                "revision": row["revision"],
                "note": row["note"] or "",
            }
        return detail, history, ""

    def _access_or_none(account_id):
        try:
            conn = _access_conn()
        except pa.AccessStoreMissing:
            try:
                c2 = _access_conn(create=True)
                c2.close()
                conn = _access_conn()
            except pa.AccessError as error:
                return None, error.message
        except pa.AccessError as error:
            return None, error.message
        try:
            try:
                return pa.read_access(conn, account_id), ""
            except pa.AccessNotFound:
                return None, ""
            except pa.AccessError as e:
                return None, e.message
        finally:
            try: conn.close()
            except: pass

    @app.route("/karbaran", methods=["GET"])
    @require_admin
    def admin_list():
        query = (request.args.get("q") or "").strip()[:80]
        needle = query.casefold()
        conn = _planner_conn()
        try:
            rows = conn.execute(
                "SELECT id, esm, nam_karbari, tavallod, modir, faal, tarikh_sakht "
                "FROM karbaran ORDER BY id ASC"
            ).fetchall()
        finally:
            conn.close()

        total = len(rows)
        accounts = []
        store_error = ""
        # اگر فایل دسترسی بعد از Deploy پاک شده بود، برای کاربرهای بدون ردیف trial بساز
        for row in rows:
            if needle and needle not in (row["esm"] or "").casefold() \
                    and needle not in (row["nam_karbari"] or "").casefold():
                continue
            access, problem = _access_or_none(str(row["id"]))
            if access is None and not problem and row["modir"] != 1:
                # auto-restore missing trial (پاک شدن server_state در Render)
                try:
                    ctmp = _access_conn(create=True)
                    try:
                        # اگر قبلا provision بوده kind را از آن بخوان، وگرنه trial
                        try:
                            # سعی کن kind قبلی را حدس بزنی - فعلا trial
                            pa.grant(ctmp, str(row["id"]), pa.TRIAL, actor=f"auto:{session.get('karbar_id')}")
                        except pa.AccessConflict:
                            pass
                        access, problem = _access_or_none(str(row["id"]))
                    finally:
                        ctmp.close()
                except Exception:
                    pass
            if problem:
                store_error = problem
            state = "بدون ردیف" if access is None else access.state()
            accounts.append(
                {
                    "id": row["id"],
                    "esm": row["esm"],
                    "nam_karbari": row["nam_karbari"],
                    "tavallod": row["tavallod"] or "",
                    "modir": row["modir"],
                    "faal": row["faal"],
                    "created": created_label(row["tarikh_sakht"]),
                    "kind": None if access is None else access.kind,
                    "kind_label": "بدون ردیف" if access is None else
                        ("آزمایشی" if access.kind == "trial" else "دائمی"),
                    "state": state,
                    "state_label": state_label(state),
                    "starts_at": None if access is None else access.starts_at,
                    "ends_at": None if access is None else access.ends_at,
                    "starts_at_label": readable_time(
                        None if access is None else access.starts_at),
                    "ends_at_label": readable_time(
                        None if access is None else access.ends_at),
                    "ends_at_utc": utc_stamp(
                        None if access is None else access.ends_at),
                }
            )

        pending = []
        try:
            aconn = _access_conn()
        except pa.AccessError as error:
            store_error = store_error or error.message
        else:
            try:
                bridge.ensure_tables(aconn)
                pending = bridge.open_reservations(aconn)
            finally:
                aconn.close()

        return render_template(
            "admin_list.html",
            accounts=accounts,
            pending=pending,
            store_error=store_error,
            query=query,
            total=total,
            csrf_token=csrf(),
            now=int(time.time()),
            notice=request.args.get("ok", ""),
        )

    # ------------------------------------------------------------ grant

    @app.route("/karbaran/<int:karbar_id>/dastresi", methods=["POST"])
    @require_admin
    def admin_grant(karbar_id):
        if not csrf_ok():
            abort(400)
        kind = (request.form.get("kind") or "").strip()
        if kind not in pa.KINDS:
            abort(400)
        if _admin_row(karbar_id) is None:
            abort(404)

        conn = _access_conn(create=True)
        try:
            try:
                pa.grant(
                    conn,
                    str(karbar_id),
                    kind,
                    actor=f"admin:{session.get('karbar_id')}",
                )
            except pa.AccessConflict as error:
                return (
                    render_template(
                        "admin_conflict.html",
                        message=error.message,
                        csrf_token=csrf(),
                    ),
                    409,
                )
        finally:
            conn.close()
        return redirect(url_for("admin_list", ok="granted"))

    # ----------------------------------------------------- reconciliation

    @app.route("/karbaran/natamam", methods=["POST"])
    @require_admin
    def admin_reconcile():
        if not csrf_ok():
            abort(400)
        conn = _access_conn(create=True)
        try:
            bridge.ensure_tables(conn)
            report = bridge.reconcile(
                conn,
                _planner_db_path(),
                actor=f"admin:{session.get('karbar_id')}",
            )
        finally:
            conn.close()
        session["last_report"] = report
        return redirect(url_for("admin_list", ok="reconciled"))

    # ------------------------------------------------------------- new

    @app.route("/karbaran/jadid", methods=["GET", "POST"])
    @require_admin
    def admin_new():
        error = ""
        values = {"esm": "", "nam_karbari": "", "tavallod": "", "kind": pa.TRIAL}

        if request.method == "POST":
            if not csrf_ok():
                abort(400)
            values = {
                "esm": (request.form.get("esm") or "").strip(),
                "nam_karbari": (request.form.get("nam_karbari") or "").strip(),
                "tavallod": (request.form.get("tavallod") or "").strip(),
                "kind": (request.form.get("kind") or pa.TRIAL).strip(),
            }
            password = request.form.get("ramz") or ""
            repeat = request.form.get("ramz_tekrar") or ""

            problems = []
            if not values["esm"] or len(values["esm"]) > MAX_NAME:
                problems.append("نام نمایشی")
            if not USERNAME_RULE.fullmatch(values["nam_karbari"].lower()):
                problems.append("نام کاربری")
            if values["tavallod"] and not re.fullmatch(r"(\d{2}-\d{2}|\d{4}-\d{2}-\d{2})", values["tavallod"]):
                problems.append("تولد")
            if not (MIN_PASSWORD <= len(password) <= MAX_PASSWORD) or "\x00" in password:
                problems.append("رمز")
            if password != repeat:
                problems.append("تکرار رمز")
            if values["kind"] not in pa.KINDS:
                problems.append("نوع دسترسی")

            if problems:
                error = "این موارد را درست کن: " + "، ".join(problems)
            else:
                # چک تکراری با همان اتصال ادمین (پشتیبانی Postgres)
                _chk = _planner_conn()
                try:
                    _exists = _chk.execute("SELECT id FROM karbaran WHERE nam_karbari = ?", (values["nam_karbari"].lower(),)).fetchone()
                finally:
                    try: _chk.close()
                    except: pass
                if _exists is not None:
                    error = "این نام کاربری قبلاً ثبت شده است."
                else:
                    aconn = _access_conn(create=True)
                    try:
                        access, how = bridge.create_account(
                            aconn,
                            _planner_db_path(),
                            esm=values["esm"],
                            username=values["nam_karbari"],
                            password=password,
                            tavallod=values["tavallod"][-5:] if len(values["tavallod"])==10 else values["tavallod"],
                            kind=values["kind"],
                            actor=f"admin:{session.get('karbar_id')}",
                        )
                    except pa.AccessConflict as conflict:
                        aconn.close()
                        return (
                            render_template(
                                "admin_conflict.html",
                                message=conflict.message,
                                csrf_token=csrf(),
                            ),
                            409,
                        )
                    finally:
                        pass
                    aconn.close()
                    return redirect(url_for("admin_list", ok="created"))

        return render_template(
            "admin_new.html",
            error=error,
            values=values,
            csrf_token=csrf(),
            kinds=pa.KINDS,
        ), 200

    # ------------------------------------------------------------ edit

    @app.route("/karbaran/<int:karbar_id>", methods=["GET", "POST"])
    @require_admin
    def admin_edit(karbar_id):
        row = _admin_row(karbar_id)
        if row is None:
            abort(404)

        error = ""
        if request.method == "POST":
            if not csrf_ok():
                abort(400)
            esm = (request.form.get("esm") or "").strip()
            username = (request.form.get("nam_karbari") or "").strip().lower()
            tavallod = (request.form.get("tavallod") or "").strip()

            problems = []
            if not esm or len(esm) > MAX_NAME:
                problems.append("نام نمایشی")
            if not USERNAME_RULE.fullmatch(username):
                problems.append("نام کاربری")
            if tavallod and not re.fullmatch(r"(\d{2}-\d{2}|\d{4}-\d{2}-\d{2})", tavallod):
                problems.append("تولد")

            if problems:
                error = "این موارد را درست کن: " + "، ".join(problems)
            else:
                conn = _planner_conn()
                try:
                    taken = conn.execute(
                        "SELECT id FROM karbaran WHERE nam_karbari = ? AND id <> ?",
                        (username, karbar_id),
                    ).fetchone()
                    if taken is not None:
                        error = "این نام کاربری برای حساب دیگری ثبت شده است."
                    else:
                        conn.execute(
                            "UPDATE karbaran SET esm = ?, nam_karbari = ?, "
                            "tavallod = ? WHERE id = ?",
                            (esm, username, tavallod[-5:] if len(tavallod)==10 else tavallod, karbar_id),
                        )
                        conn.commit()
                finally:
                    conn.close()
                if not error:
                    return redirect(url_for("admin_list", ok="saved"))

        access, problem = _access_or_none(str(karbar_id))
        detail, history, detail_problem = _access_details(str(karbar_id))
        current = _admin_row(karbar_id)
        return render_template(
            "admin_edit.html",
            row=current,
            access=access,
            detail=detail,
            history=history,
            problem=problem or detail_problem,
            error=error,
            created=created_label(current["tarikh_sakht"]),
            state_label=state_label(access.state()) if access else "بدون ردیف",
            csrf_token=csrf(),
            now=int(time.time()),
        ), 200


    @app.route("/debug_db")
    @require_admin
    def debug_db():
        import sqlite3
        from config import DATABASE_PATH
        import planner_access as pa
        out=[]
        try:
            c=_planner_conn()
            # try to handle both sqlite and pg wrapper
            try:
                rows=c.execute("SELECT id, esm, nam_karbari, tavallod FROM karbaran ORDER BY id").fetchall()
            except:
                rows=[]
            out.append("=== karbaran ===")
            for r in rows:
                try:
                    out.append(f"{r['id']} | {r['esm']} | {r['nam_karbari']} | {r['tavallod']}")
                except:
                    out.append(str(r))
            try: c.close()
            except: pass
        except Exception as e:
            out.append(f"err karbaran: {e}")
        try:
            s=pa.open_store(_data_dir(), create=False)
            out.append("=== provision ===")
            for r in s.execute("SELECT id, username, kind, status FROM provision"):
                out.append(f"{r['id']} | {r['username']} | {r['kind']} | {r['status']}")
            out.append("=== access ===")
            for r in s.execute("SELECT account_id, kind FROM access"):
                out.append(f"{r['account_id']} | {r['kind']}")
            try: s.close()
            except: pass
        except Exception as e:
            out.append(f"err provision/access: {e}")
        return "<pre style=\"direction:ltr;text-align:left\">"+ "\n".join(out) + "</pre>"


    @app.route("/debug_activate/<int:karbar_id>", methods=["GET","POST"])
    @require_admin
    def debug_activate(karbar_id):
        try:
            conn = _access_conn(create=True)
            try:
                try:
                    acc = pa.read_access(conn, str(karbar_id))
                except pa.AccessNotFound:
                    acc = pa.grant(conn, str(karbar_id), pa.TRIAL, actor=f"admin:{session.get('karbar_id')}")
                # حالا فعالسازی
                acc2 = pa.activate_trial(conn, str(karbar_id))
                msg = f"ok {karbar_id} kind={acc2.kind} state={acc2.state()} ends={readable_time(acc2.ends_at)} utc={utc_stamp(acc2.ends_at)}"
            finally:
                conn.close()
            return f"<pre>{msg}\n<a href='/admin/karbaran'>بازگشت</a> | <a href='/admin/debug_db'>debug_db</a></pre>"
        except Exception as e:
            import traceback; traceback.print_exc()
            return f"<pre>err: {e}</pre>", 500

    @app.route("/healthz", methods=["GET"])
    def healthz():
        return {"schema": 1, "app": "planner_admin"}, 200

    return app


def main(argv=None):
    import argparse

    parser = argparse.ArgumentParser(description="Planner admin console (local).")
    parser.add_argument("--port", type=int, default=ADMIN_PORT)
    parser.add_argument("--host", default="127.0.0.1")
    args = parser.parse_args(argv)

    if not 1 <= args.port <= 65535:
        parser.error("Invalid port.")
    if args.host not in {"127.0.0.1", "::1"}:
        parser.error("Local only: bind to 127.0.0.1.")

    app = create_admin_app(insecure_localhost=True)
    app.run(host=args.host, port=args.port, debug=False, use_reloader=False)


if __name__ == "__main__":
    main()
