from pathlib import Path
import sqlite3
import inspect
import os
from database import sakhtan_jadvalha

print("=== wsgi startup ===", flush=True)

# 1. جدول‌ها رو بساز - برای Neon Postgres هم کار میکنه
try:
    sakhtan_jadvalha()
    print("sakhtan_jadvalha OK", flush=True)
except Exception as e:
    print(f"sakhtan_jadvalha error: {e}", flush=True)
    import traceback; traceback.print_exc()

# 2. برای Render که هارد نداره - یه db خالی بساز تا پوشه planner قبول کنه (فقط برای چک های قدیمی)
try:
    p = Path("planner.db")
    if not p.exists() or p.stat().st_size == 0:
        txt = open("database.py", encoding="utf-8").read()
        if 'NAGHSHE = """' in txt:
            NAGHSHE = txt.split('NAGHSHE = """')[1].split('"""')[0]
            sqlite3.connect("planner.db").executescript(NAGHSHE)
            try:
                c = sqlite3.connect("planner.db")
                try: c.execute("ALTER TABLE karha ADD COLUMN daste_id INTEGER")
                except: pass
                try: c.execute("ALTER TABLE karha ADD COLUMN jozeiat TEXT DEFAULT ''")
                except: pass
                c.commit(); c.close()
            except: pass
            print("planner.db bootstrapped", flush=True)
        else:
            p.touch()
except Exception as e:
    print(f"bootstrap error: {e}", flush=True)
    try: Path("planner.db").touch()
    except: pass

# 3. ادمین رو بساز - با تابع درست karbar.sakhtan
#    قبلا با ستون های اشتباه (ramz_obor) بود و ادمین ساخته نمیشد
try:
    import karbar
    from database import bekhoon
    admin = karbar.ba_nam("admin")
    if admin is None:
        print("admin not found, creating admin / admin123 ...", flush=True)
        karbar.sakhtan("مدیر", "admin", "admin123", modir=1)
        print("Created admin: admin / admin123 (modir=1)", flush=True)
    else:
        print(f"admin exists: id={admin['id']} nam={admin['nam_karbari']} modir={admin['modir']} faal={admin['faal']}", flush=True)
        # اگر modir نبود درستش کن
        if admin["modir"] != 1 or admin["faal"] != 1:
            from database import benevis
            benevis("UPDATE karbaran SET modir=1, faal=1 WHERE nam_karbari='admin'")
            print("Fixed admin modir/faal to 1", flush=True)
        # چک کن کاربر hilo هم اگر بود ادمینش کنیم؟ نه - فقط اطلاع
    # نمایش همه کاربران برای دیباگ
    try:
        rows = bekhoon("SELECT id, nam_karbari, esm, modir, faal FROM karbaran ORDER BY id")
        print(f"karbaran count={len(rows)}", flush=True)
        for r in rows[:10]:
            if isinstance(r, dict):
                print(f"  - {r['id']}: {r['nam_karbari']} modir={r['modir']} faal={r['faal']}", flush=True)
            else:
                print(f"  - {r}", flush=True)
        # اگر hilo وجود داشت ولی modir نبود، به کاربر بگو با admin وارد شو
        hilo = karbar.ba_nam("hilo")
        if hilo:
            print(f"hilo found: modir={hilo['modir']} - برای پنل مدیریت باید با admin وارد شوی نه hilo", flush=True)
    except Exception as e:
        print(f"list karbaran error: {e}", flush=True)
except Exception as e:
    print(f"admin bootstrap error: {e}", flush=True)
    import traceback; traceback.print_exc()
    try:
        # fallback مستقیم اگر karbar import نشد
        from database import bekhoon, benevis
        from werkzeug.security import generate_password_hash
        from datetime import datetime
        r = bekhoon("SELECT id FROM karbaran WHERE nam_karbari='admin'", yeki=True)
        if r is None:
            benevis("INSERT INTO karbaran (esm, nam_karbari, ramz_hash, tavallod, modir, tarikh_sakht) VALUES (?,?,?,?,?,?)",
                    ("مدیر", "admin", generate_password_hash("admin123"), "", 1, datetime.now().isoformat(timespec="seconds")))
            print("Fallback created admin", flush=True)
    except Exception as e2:
        print(f"fallback admin error: {e2}", flush=True)

# 4. اپ‌ها
from planner_server_with_access import build_app

def _make_main():
    sig = inspect.signature(build_app)
    kwargs = {}
    if "project_dir" in sig.parameters:
        kwargs["project_dir"] = Path(__file__).parent
    try:
        return build_app(**kwargs)
    except TypeError as e:
        print(f"build_app(**{kwargs}) failed: {e}", flush=True)
        return build_app(Path(__file__).parent)

app_main = _make_main()
print(f"main app loaded project_dir={Path(__file__).parent}", flush=True)

app_admin = None
admin_import_error = None
try:
    from planner_admin_app import create_admin_app
    print("imported planner_admin_app", flush=True)
except ModuleNotFoundError as e:
    admin_import_error = e
    try:
        from admin_server import create_admin_app
        print("imported admin_server fallback", flush=True)
    except ModuleNotFoundError as e2:
        admin_import_error = e2
        print(f"admin import failed: {e} / {e2}", flush=True)
        create_admin_app = None

if 'create_admin_app' in locals() and create_admin_app is not None:
    try:
        sig2 = inspect.signature(create_admin_app)
        try:
            app_admin = create_admin_app()
            print("admin app created (default)", flush=True)
        except Exception as e:
            print(f"create_admin_app() default failed: {e}", flush=True)
            import traceback; traceback.print_exc()
            key = os.environ.get("PLANNER_ADMIN_SECRET", "").strip()
            if key and "secret_key" in sig2.parameters:
                app_admin = create_admin_app(secret_key=key)
                print("admin app created with secret_key", flush=True)
            else:
                raise
    except Exception as e:
        print(f"admin app creation failed: {e}", flush=True)
        import traceback; traceback.print_exc()
        app_admin = None

if app_admin is not None:
    try:
        from werkzeug.middleware.dispatcher import DispatcherMiddleware
        application = DispatcherMiddleware(app_main, {"/admin": app_admin})
        app = application
        print("DispatcherMiddleware mounted: / -> main, /admin -> admin", flush=True)
    except Exception as e:
        print(f"DispatcherMiddleware failed: {e}", flush=True)
        app = app_main
        application = app
else:
    print(f"ADMIN NOT MOUNTED ({admin_import_error}) - /admin will 404", flush=True)
    app = app_main
    application = app

print("=== wsgi ready ===", flush=True)
