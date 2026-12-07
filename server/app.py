from datetime import datetime
from functools import wraps

from flask import (Flask, jsonify, redirect, render_template,
                   request, session, url_for)

import adat
import angize
import calendar_utils as taghvim
import hal
import kar
import karbar
import mah as mahe
import salnama
import daste
import hadaf
import barname
import binesh
import gharardad
import tajrobe
import tamarkoz
import rooz_azad
import tanzimat
import period
import period_payamha
import mali
import mali_bedehi
import mali_tekrar
import mali_modir
import mali_gozaresh
import mali_bargasht
import mali_taqsim
import monasebat
import mali_darayi
import mali_payamak
import mali_moshtarak
import moroor
import nemoodar
import agent
from config import DEBUG, HOST, MAX_FOCUS_TASKS, PORT, SECRET_KEY
from database import sakhtan_jadvalha

app = Flask(__name__)
app.config["SECRET_KEY"] = SECRET_KEY


from admin_karbaran import register_admin_karbaran
register_admin_karbaran(app)

# اجنت — فایل جدا (همه منطق در agent.py)
try:
    agent.register(app)
except Exception as e:
    print(f"[agent] register failed: {e}")

RANGHAYE_ADAT = ["#7c5cff", "#2dd4a7", "#38bdf8", "#fbbf24", "#ff7847", "#f472b6"]

SALAM = {
    "sobh": "صبح بخیر",
    "zohr": "ظهر بخیر",
    "ghoroob": "عصر بخیر",
    "shab": "شب بخیر",
}


def rah_andazi():
    sakhtan_jadvalha()
    if not karbar.hame():
        karbar_id = karbar.sakhtan("کاربر نمونه", "demo", "123456", modir=1)
        adat.sakhtan(karbar_id, "یک ساعت کد زدن", "#7c5cff", 6, 0)
        adat.sakhtan(karbar_id, "حل یک مسئله الگوریتم", "#2dd4a7", 5, 1)
        adat.sakhtan(karbar_id, "مطالعه مستندات", "#38bdf8", 4, 2)
        print("  کاربر اولیه ساخته شد → demo / 123456")
    for u in karbar.hame():
        daste.pishfarz_bede(u["id"])


def niaz_be_vorood(safhe):
    @wraps(safhe)
    def negahban(*args, **kwargs):
        if "karbar_id" not in session:
            return redirect(url_for("vorood"))
        return safhe(*args, **kwargs)
    return negahban


def karbar_konooni():
    if "karbar_id" not in session:
        return None
    return karbar.ba_id(session["karbar_id"])


def bakhsh_rooz():
    saat = datetime.now().hour
    if 5 <= saat < 11:
        return "sobh"
    if 11 <= saat < 16:
        return "zohr"
    if 16 <= saat < 20:
        return "ghoroob"
    return "shab"


def chahar_hafte(karbar_id):
    emrooz_obj = taghvim.today()
    hafteha = []
    for aghab in range(3, -1, -1):
        rooze_marja = emrooz_obj - taghvim.jdatetime.timedelta(days=aghab * 7)
        roozha = taghvim.week_dates(rooze_marja)
        radifha = []
        for a in adat.hame(karbar_id):
            radifha.append({
                "esm": a["esm"],
                "rang": a["rang"],
                "hafte": adat.tikhaye_hafte(a["id"], roozha),
            })
        hafteha.append({
            "barchasb": taghvim.week_range_label(rooze_marja),
            "inhafte": aghab == 0,
            "adatha": radifha,
        })
    return hafteha


@app.context_processor
def motaghayerhaye_hame():
    u = karbar_konooni()
    bakhsh = bakhsh_rooz()
    return {
        "karbar": u,
        "bakhsh": bakhsh,
        "salam": SALAM[bakhsh],
        "tam": u["tam"] if u else "dark",
        "tarikh_kamel": taghvim.format_full(),
        "jomle_rooz": angize.jomle(),
        "tavallod": karbar.tavallod_emrooz(u) if u else False,
        "vizhegi": tanzimat.gereftan(u["id"]) if u else dict(tanzimat.PISHFARZ),
        "fa": taghvim.to_persian_digits,
    }


@app.route("/mah")
@niaz_be_vorood
def mah_safhe():
    karbar_id = session["karbar_id"]
    return render_template(
        "mah.html",
        m=mahe.grid(karbar_id, request.args.get("sal"), request.args.get("mah")),
        mahha=taghvim.MONTH_NAMES,
        salha=mahe.salha(karbar_id),
        roozhaye_hafte=taghvim.WEEKDAY_NAMES,
    )


API_BAZ = {"/api/tamam", "/api/tam", "/api/tanzimat"}


@app.before_request
def ghofle_rooz():
    if not request.path.startswith("/api/"):
        return None
    if request.path in API_BAZ:
        return None
    if "karbar_id" not in session:
        return None
    if hal.gereftan(session["karbar_id"])["tamam_shode"]:
        return jsonify({"ok": False, "khata": "امروز بسته شده"}), 423
    return None


@app.route("/vorood", methods=["GET", "POST"])
def vorood():
    khata = ""
    if request.method == "POST":
        nam = request.form.get("nam_karbari", "")
        ramz = request.form.get("ramz", "")
        u = karbar.vorood(nam, ramz)
        if u:
            # فعال‌سازی تریال با اولین ورود وب هم (مثل اپ) — اگر قبلا فعال شده no-op است
            try:
                import planner_access as _pa
                import os as _os
                from pathlib import Path as _Path
                _data_dir = _os.environ.get("PLANNER_ACCESS_DIR", "").strip()
                if not _data_dir:
                    _data_dir = str(_Path(__file__).resolve().parent / "server_state")
                try:
                    _c = _pa.open_store(_data_dir)
                except _pa.AccessError:
                    _c = None
                if _c is not None:
                    try:
                        _pa.activate_trial(_c, u["id"])
                    except Exception as _e:
                        print(f"activate_trial web err: {_e}", flush=True)
                        pass
                    finally:
                        try: _c.close()
                        except: pass
            except Exception:
                pass
            session["karbar_id"] = u["id"]
            return redirect(url_for("emrooz"))
        khata = "نام کاربری یا رمز درست نیست"
    return render_template("vorood.html", khata=khata)


@app.route("/khorooj")
def khorooj():
    session.clear()
    return redirect(url_for("vorood"))


@app.route("/")
@niaz_be_vorood
def emrooz():
    import secrets
    timer_csrf=session.setdefault("timer_csrf",secrets.token_urlsafe(32))
    karbar_id = session["karbar_id"]
    roozha = taghvim.week_dates()
    tarikhha = [r.strftime("%Y-%m-%d") for r in roozha]

    amar = kar.darsad_rooz(karbar_id)

    adatha = []
    for a in adat.hame(karbar_id):
        adatha.append({
            "radif": a,
            "hafte": adat.tikhaye_hafte(a["id"], roozha),
            "streak": adat.streak(a["id"]),
        })

    return render_template(
        "emrooz.html",
        amar=amar,
        halat=angize.halat_pishraft(amar["darsad"]),
        karhaye_mohem=kar.karhaye_mohem(karbar_id),
        karhaye_adi=kar.karhaye_adi(karbar_id),
        ja_darad=kar.ja_darad(karbar_id),
        saghf_mohem=MAX_FOCUS_TASKS,
        adatha=adatha,
        roozhaye_hafte=zip(taghvim.WEEKDAY_SHORT, tarikhha),
        tarikhhaye_hafte=tarikhha,
        rooz_emrooz=taghvim.weekday_index(),
        dasteha=daste.hame(karbar_id),
        halha=hal.hafte(karbar_id, roozha),
        hal_emrooz=hal.gereftan(karbar_id),
        nemoodar=kar.darsad_hafte(karbar_id, roozha),
        miangin=kar.miangin_hafte(karbar_id),
        behtarin_streak=adat.behtarin_streak(karbar_id),
        adat_emrooz=adat.tedad_emrooz(karbar_id),
        hal_estiker=hal.estiker,
        hal_matn=hal.matn,
        kelasha=barname.emrooz_kelasha(karbar_id),
        emtehan_nazdik=barname.emtehan_nazdik(karbar_id),
        barname_darad=barname.tedad(karbar_id) + barname.tedad_emtehan(karbar_id) > 0,
        gharardad_alan=gharardad.gereftan(karbar_id),
        tamarkoz_emrooz=tamarkoz.emrooz(karbar_id), timer_csrf=timer_csrf, timer_tarikh=taghvim.today_string(),
        rooz_azad_emrooz=rooz_azad.emrooz(karbar_id),
        period_hoshdar=period.hoshdar_emrooz(karbar_id) if tanzimat.gereftan(karbar_id)["period"] else "",
        ehsasha=hal.EHSASHA,
        alaemha=hal.ALAEMHA,
        keyfiatha=hal.KEYFIATHAYE_KHAB,
        barchasbha=hal.barchasbhaye_rooz(karbar_id),
        chip_tasvir=hal.CHIP_TASVIR,
        keyfiat_tasvir=hal.KEYFIAT_TASVIR,
        saat_fa=barname.saat_fa,
    )


@app.route("/hadaf")
@niaz_be_vorood
def hadaf_safhe():
    karbar_id = session["karbar_id"]
    nama = request.args.get("nama", "faal")

    emsal = int(taghvim.today_string()[:4])

    return render_template(
        "hadaf.html",
        hadafha=hadaf.hame(karbar_id, arshiv_ham=(nama == "arshiv")),
        nama=nama,
        tedad_arshiv=hadaf.tedad_arshiv(karbar_id),
        mahha=taghvim.MONTH_NAMES,
        salha=[emsal, emsal + 1, emsal + 2],
    )


@app.route("/barname")
@niaz_be_vorood
def barname_safhe():
    karbar_id = session["karbar_id"]
    emsal = int(taghvim.today_string()[:4])
    return render_template(
        "barname.html",
        roozha=barname.hame(karbar_id),
        roozhaye_hafte=taghvim.WEEKDAY_NAMES,
        rooz_emrooz=taghvim.weekday_index(),
        saatha=barname.SAATHA,
        saat_fa=barname.saat_fa,
        emtehanha=barname.emtehan_hame(karbar_id),
        mahha=taghvim.MONTH_NAMES,
        salha=[emsal, emsal + 1],
    )


@app.route("/monasebat")
@niaz_be_vorood
def monasebat_safhe():
    karbar_id = session["karbar_id"]
    u = karbar.ba_id(karbar_id)
    bakhsh = bakhsh_rooz()
    return render_template(
        "monasebat.html",
        monasebatha=monasebat.hame(karbar_id),
    )


@app.route("/pishraft")
@niaz_be_vorood
def pishraft():
    karbar_id = session["karbar_id"]
    bazeh = request.args.get("bazeh", "hafte")

    emsal = int(taghvim.today_string()[:4])
    sal = request.args.get("sal", type=int) or emsal

    roozha = taghvim.week_dates()
    adatha = []
    for a in adat.hame(karbar_id):
        adatha.append({
            "radif": a,
            "hafte": adat.tikhaye_hafte(a["id"], roozha),
            "streak": adat.streak(a["id"]),
        })

    return render_template(
        "pishraft.html",
        n=nemoodar.dade(karbar_id, bazeh),
        bazehha=nemoodar.BAZEHHA,
        bazeh=bazeh,
        adatha=adatha,
        chahar_hafte=chahar_hafte(karbar_id),
        miangin=kar.miangin_hafte(karbar_id),
        behtarin_streak=adat.behtarin_streak(karbar_id),
        naghshe=salnama.naghshe(karbar_id, sal),
        bineshha=binesh.hame(karbar_id),
        sath=tajrobe.kholase(karbar_id),
    )


@app.route("/moroor", methods=["GET", "POST"])
@niaz_be_vorood
def moroor_safhe():
    karbar_id = session["karbar_id"]
    zakhire = False

    if request.method == "POST":
        moroor.sabt(
            karbar_id,
            request.form.get("khoob_bood", ""),
            request.form.get("bad_bood", ""),
            request.form.get("taghir_badi", ""),
        )
        zakhire = True

    roozha = taghvim.week_dates()

    return render_template(
        "moroor.html",
        m=moroor.gereftan(karbar_id),
        gozaresh=moroor.gozaresh_hafte(karbar_id, roozha),
        tarikhche=moroor.tarikhche(karbar_id, 8),
        bazeh_matn=taghvim.week_range_label(),
        miangin=kar.miangin_hafte(karbar_id),
        miangin_hal=hal.miangin(karbar_id, roozha),
        behtarin_streak=adat.behtarin_streak(karbar_id),
        halat=angize.halat_pishraft(kar.miangin_hafte(karbar_id)),
        gharardad_alan=gharardad.gereftan(karbar_id),
        hal_estiker=hal.estiker,
        zakhire=zakhire,
    )


@app.route("/tanzimat")
@niaz_be_vorood
def tanzimat_safhe():
    karbar_id = session["karbar_id"]
    return render_template(
        "tanzimat.html",
        vizhegi_list=tanzimat.BARCHASBHA,
        dasteha=daste.hame(karbar_id),
    )



def tarikh_sabt_period(meghdar=None):
    if meghdar is None or meghdar == "":
        return taghvim.today_string()
    if not isinstance(meghdar, str):
        raise ValueError("تاریخ معتبر نیست")
    pak = meghdar.strip().translate(
        str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")
    ).replace("/", "-")
    try:
        rooz = taghvim.parse(pak)
    except Exception:
        raise ValueError("تاریخ معتبر نیست")
    if rooz > taghvim.today():
        raise ValueError("ثبت علائم برای روز آینده ممکن نیست")
    return rooz.strftime("%Y-%m-%d")


def dade_roban_period(uid, selected, center=None):
    from datetime import timedelta
    from database import bekhoon
    try:
        raw = (center or selected).strip().translate(str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")).replace("/", "-")
        middle = taghvim.parse(raw)
        dates = [middle + timedelta(days=i) for i in range(-14, 15)]
        previous = (middle - timedelta(days=7)).strftime("%Y-%m-%d")
        following = (middle + timedelta(days=7)).strftime("%Y-%m-%d")
    except Exception:
        raise ValueError("تاریخ مرور روزها معتبر نیست")
    az, ta = dates[0].strftime("%Y-%m-%d"), dates[-1].strftime("%Y-%m-%d")
    records = {r["tarikh"] for r in bekhoon(
        "SELECT tarikh FROM hal_barchasbha WHERE karbar_id=? AND tarikh>=? AND tarikh<=? "
        "UNION SELECT tarikh FROM period_yaddasht WHERE karbar_id=? AND tarikh>=? AND tarikh<=? AND TRIM(matn)!=''",
        (uid, az, ta, uid, az, ta),
    )}
    spots = {r["tarikh"] for r in bekhoon(
        "SELECT DISTINCT tarikh FROM hal_barchasbha WHERE karbar_id=? AND tarikh>=? AND tarikh<=? "
        "AND goroh='lakebini' AND barchasb='داشتم'", (uid, az, ta),
    )}
    actual = period.roozhaye_dore(uid, az, ta)
    today = taghvim.today_string()
    predicted = {d for d in period.roozhaye_pishbini(uid, az, ta) if d >= today and d not in actual}
    rows = []
    for d in dates:
        date = d.strftime("%Y-%m-%d")
        rows.append(dict(tarikh=date, rooz=d.day, hafte=taghvim.WEEKDAY_SHORT[taghvim.weekday_index(d)],
                         mah=taghvim.MONTH_NAMES[d.month-1], ayande=date>today, emrooz=date==today,
                         entekhab=date==selected, dore=date in actual, ehtemali=date in predicted,
                         lakebini=date in spots, sabt=date in records))
    return dict(roban_roozha=rows, roban_ghabl=previous, roban_baad=following,
                roban_markaz=middle.strftime("%Y-%m-%d"),
                roban_baze=taghvim.format_short(dates[0]) + " تا " + taghvim.format_short(dates[-1]))


@app.route("/mali/moshtarak", methods=["GET", "POST"])
@niaz_be_vorood
def mali_moshtarak_safhe():
    import secrets
    import sqlite3
    from flask import abort
    uid=session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        if request.method=="POST":abort(403)
        return redirect(url_for("tanzimat_safhe"))
    token=session.setdefault("mali_csrf",secrets.token_urlsafe(32))
    values=request.form.to_dict() if request.method=="POST" else {}
    people=[];khata=None;code=200
    if request.method=="POST":
        if not secrets.compare_digest(token,values.get("csrf","")):abort(403)
        people=[dict(shakhs=values.get(f"shakhs_{i}",""),mablagh=values.get(f"sahm_{i}","")) for i in range(11)]
        try:
            if values.get("amal")=="sakhtan":mali_moshtarak.sakhtan(uid,values,people)
            elif values.get("amal")=="laghv":mali_moshtarak.laghv(uid,values.get("rid"),values.get("noskhe"))
            else:raise ValueError("عملیات معتبر نیست")
            return redirect(url_for("mali_moshtarak_safhe"),code=303)
        except ValueError as err:khata,code=str(err),400
        except sqlite3.IntegrityError:khata,code="اطلاعات همزمان تغییر کرده یا نام تکراری است؛ صفحه را تازه کن",400
    report=mali_moshtarak.gozaresh(uid);selected=None
    raw=values.get("sanad_id") if request.method=="POST" and values.get("noe")=="man" else request.args.get("sanad_id") if request.method=="GET" else None
    if raw:
        try:sid=mali.shenase(raw)
        except ValueError:
            if request.method=="GET":abort(404)
            sid=None
        selected=next((r for r in report["hazineha"] if r["id"]==sid),None)
        if not selected and request.method=="GET":abort(404)
        if selected and request.method=="GET":values=dict(sanad_id=str(sid),noskhe=str(selected["noskhe"]),esm=selected["tozih"][:80] or "هزینه مشترک",noe="man")
    while people and not any(people[-1].values()):people.pop()
    if not people:people=[dict(shakhs="",mablagh="")]
    cats=mali.dasteha(uid)
    return render_template("mali_moshtarak.html",**report,selected=selected,people=people,values=values,khata=khata,csrf=token,
        key_new=values.get("darkhast") or secrets.token_urlsafe(24),emrooz=taghvim.today_string(),
        dasteha=[c for c in cats if c["noe"]=="hazine" and not c["arshiv"]],
        pool=lambda n:taghvim.to_persian_digits(f"{n:,}")),code,{"Cache-Control":"no-store"}


@app.route("/mali/taqsim", methods=["GET", "POST"])
@niaz_be_vorood
def mali_taqsim_safhe():
    import secrets
    import sqlite3
    from flask import abort
    uid=session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        if request.method=="POST":abort(403)
        return redirect(url_for("tanzimat_safhe"))
    token=session.setdefault("mali_csrf",secrets.token_urlsafe(32))
    values=request.form.to_dict() if request.method=="POST" else {}
    parts=[];khata=None;code=200
    if request.method=="POST":
        if not secrets.compare_digest(token,values.get("csrf","")):abort(403)
        parts=[dict(daste_id=values.get(f"daste_{i}",""),daste_jadid=values.get(f"nam_{i}",""),mablagh=values.get(f"mablagh_{i}","")) for i in range(12)]
        try:
            mali_taqsim.taghir(uid,values,parts)
            return redirect(url_for("mali_taqsim_safhe",sanad_id=values["sanad_id"]),code=303)
        except ValueError as err:khata,code=str(err),400
        except sqlite3.IntegrityError:khata,code="نام تکراری یا ارتباط اطلاعات معتبر نیست",400
    costs=mali_taqsim.gozaresh(uid);selected=None
    raw=values.get("sanad_id") if request.method=="POST" else request.args.get("sanad_id")
    if raw:
        try:sid=mali.shenase(raw)
        except ValueError:abort(404)
        selected=next((r for r in costs if r["id"]==sid),None)
        if not selected:
            if request.method=="GET":abort(404)
        elif request.method=="GET":
            parts=[dict(p) for p in selected["sahm_ha"]]
            values=dict(sanad_id=sid,noskhe=selected["noskhe"])
    while len(parts)>2 and not any(parts[-1].values()):parts.pop()
    if not parts:parts=[dict(daste_id="",mablagh="",daste_jadid="") for _ in range(2)]
    cats=mali.dasteha(uid)
    return render_template("mali_taqsim.html",hazineha=costs,selected=selected,parts=parts,csrf=token,values=values,khata=khata,
        dasteha=[r for r in cats if r["noe"]=="hazine" and not r["arshiv"]],daste_map={r["id"]:r["esm"] for r in cats},
        hesab_map={r["id"]:r["esm"] for r in mali.hesabha(uid)},pool=lambda n:taghvim.to_persian_digits(f"{n:,}")),code,{"Cache-Control":"no-store"}


@app.route("/mali/bargasht", methods=["GET", "POST"])
@niaz_be_vorood
def mali_bargasht_safhe():
    import secrets
    import sqlite3
    from flask import abort
    uid=session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        if request.method=="POST":abort(403)
        return redirect(url_for("tanzimat_safhe"))
    token=session.setdefault("mali_csrf",secrets.token_urlsafe(32))
    values=request.form.to_dict() if request.method=="POST" else {}
    khata,code=None,200
    if request.method=="POST":
        if not secrets.compare_digest(token,values.get("csrf","")):abort(403)
        try:
            action=values.get("amal")
            if action=="sakhtan":mali_bargasht.sakhtan(uid,values)
            elif action in ("hazf","bazgardani"):
                mali_bargasht.taghir(uid,mali.shenase(values.get("rid")),values.get("noskhe"),action=="hazf")
            else:raise ValueError("عملیات معتبر نیست")
            return redirect(url_for("mali_bargasht_safhe"),code=303)
        except ValueError as err:khata,code=str(err),400
        except sqlite3.IntegrityError:khata,code="درخواست تکراری یا ارتباط اطلاعات نامعتبر است",400
    report=mali_bargasht.gozaresh(uid)
    if request.method=="GET" and request.args.get("sanad_id"):
        try:sid=mali.shenase(request.args["sanad_id"])
        except ValueError:abort(404)
        if sid not in {r["id"] for r in report["hazineha"]}:abort(404)
        values["sanad_id"]=str(sid)
        values["hesab_id"]=str(next(r["hesab_id"] for r in report["hazineha"] if r["id"]==sid))
    accounts=mali.hesabha(uid)
    return render_template("mali_bargasht.html",**report,hesabha=accounts,
        hesab_map={a["id"]:a["esm"] for a in accounts},csrf=token,values=values,khata=khata,
        key_new=values.get("darkhast",secrets.token_urlsafe(24)),emrooz=taghvim.today_string(),
        pool=lambda n:taghvim.to_persian_digits(f"{n:,}")),code,{"Cache-Control":"no-store"}


@app.route("/mali/gozaresh")
@app.route("/mali/gozaresh.csv", endpoint="mali_gozaresh_csv")
@niaz_be_vorood
def mali_gozaresh_safhe():
    from flask import abort, Response
    uid=session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        return redirect(url_for("tanzimat_safhe"))
    today=taghvim.today()
    az=request.args.get("az") or f"{today.year:04d}-{today.month:02d}-01"
    ta=request.args.get("ta") or taghvim.today_string()
    try:
        dade=mali_gozaresh.gozaresh(uid,az,ta,request.args.get("hesab",""))
    except ValueError as err:abort(400,description=str(err))
    if request.path.endswith(".csv"):
        return Response(mali_gozaresh.csv_matn(dade),content_type="text/csv; charset=utf-8",
            headers={"Content-Disposition":"attachment; filename=finance-report.csv","Cache-Control":"no-store","X-Content-Type-Options":"nosniff"})
    return render_template("mali_gozaresh.html",**dade,emrooz=taghvim.today_string(),
        pool=lambda n:taghvim.to_persian_digits(f"{n:,}")),200,{"Cache-Control":"no-store"}


@app.route("/mali/modir", methods=["GET", "POST"])
@niaz_be_vorood
def mali_modir_safhe():
    import secrets
    import sqlite3
    from flask import abort
    uid=session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        if request.method=="POST": abort(403)
        return redirect(url_for("tanzimat_safhe"))
    token=session.setdefault("mali_csrf",secrets.token_urlsafe(32))
    values=request.form.to_dict() if request.method=="POST" else {}
    khata,code=None,200
    if request.method=="POST":
        if not secrets.compare_digest(token,values.get("csrf","")):abort(403)
        try:
            mali_modir.taghir(uid,values)
            return redirect(url_for("mali_modir_safhe"),code=303)
        except ValueError as err:khata,code=str(err),400
        except sqlite3.IntegrityError:khata,code="نام تکراری است یا ارتباط اطلاعات معتبر نیست",400
    today=taghvim.today_string()
    return render_template("mali_modir.html",hesabha=mali.gozaresh(uid,today,today)["hesabha"],
        dasteha=mali.dasteha(uid),hesab_noe=mali.HESAB_NOE,noeha=mali.NOE,csrf=token,
        values=values,khata=khata,pool=lambda n:taghvim.to_persian_digits(f"{n:,}")),code,{"Cache-Control":"no-store"}


@app.route("/mali/tekrar", methods=["GET", "POST"])
@niaz_be_vorood
def mali_tekrar_safhe():
    import secrets
    import sqlite3
    from flask import abort
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        if request.method == "POST": abort(403)
        return redirect(url_for("tanzimat_safhe"))
    token = session.setdefault("mali_csrf", secrets.token_urlsafe(32))
    values = request.form.to_dict() if request.method == "POST" else {}
    khata, code = None, 200
    if request.method == "POST":
        if not secrets.compare_digest(token, values.get("csrf", "")): abort(403)
        try:
            if values.get("amal") == "sakhtan": mali_tekrar.sakhtan(uid, values)
            elif values.get("amal")=="virayesh": mali_tekrar.virayesh(uid, values)
            else: mali_tekrar.taghir(uid, values)
            return redirect(url_for("mali_tekrar_safhe"), code=303)
        except ValueError as err:
            khata, code = str(err), 400
        except sqlite3.IntegrityError:
            khata, code = "نوبت قبلا ثبت شده یا اطلاعات معتبر نیست؛ صفحه را تازه کن", 400
    report=mali_tekrar.gozaresh(uid);edit=None;edit_values={}
    raw=request.args.get("virayesh") if request.method=="GET" else values.get("rid") if values.get("amal")=="virayesh" else None
    if raw:
        try:rid=mali.shenase(raw)
        except ValueError:
            if request.method=="GET":abort(404)
            rid=None
        edit=next((r for r in report["tekrarha"] if r["id"]==rid),None)
        if not edit and request.method=="GET":abort(404)
        if edit:edit_values=values if request.method=="POST" else dict(edit)
    return render_template("mali_tekrar.html", **report,edit=edit,edit_values=edit_values,
        hesabha=mali.hesabha(uid), dasteha=[d for d in mali.dasteha(uid) if d["noe"]=="hazine"],
        csrf=token, khata=khata, values=values,
        key_new=values.get("darkhast",secrets.token_urlsafe(24)), emrooz=taghvim.today_string(),
        pool=lambda n:taghvim.to_persian_digits(f"{n:,}")),code,{"Cache-Control":"no-store"}


@app.route("/mali/bedehi", methods=["GET", "POST"])
@niaz_be_vorood
def mali_bedehi_safhe():
    import secrets
    import sqlite3
    from flask import abort
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        if request.method == "POST": abort(403)
        return redirect(url_for("tanzimat_safhe"))
    token = session.setdefault("mali_csrf", secrets.token_urlsafe(32))
    values = request.form.to_dict() if request.method == "POST" else {}
    khata = None
    code = 200
    if request.method == "POST":
        if not secrets.compare_digest(token, request.form.get("csrf", "")): abort(403)
        try:
            action = values.get("amal")
            if action == "bedehi": mali_bedehi.sakhtan(uid, values)
            elif action == "bedehi_virayesh": mali_bedehi.virayesh(uid, values)
            elif action == "tasvie": mali_bedehi.pardakht(uid, values)
            elif action in ("tasvie_hazf", "tasvie_bazgardani"):
                mali_bedehi.taghir_tasvie(uid,mali.shenase(values.get("rid")),values.get("noskhe"),action=="tasvie_hazf")
            elif action == "bedehi_laghv": mali_bedehi.laghv(uid,mali.shenase(values.get("rid")))
            else: raise ValueError("عملیات معتبر نیست")
            return redirect(url_for("mali_bedehi_safhe"), code=303)
        except ValueError as err:
            khata, code = str(err), 400
        except sqlite3.IntegrityError:
            khata, code = "اطلاعات یا ارتباط رکورد معتبر نیست", 400
    accounts=mali.hesabha(uid)
    report=mali_bedehi.gozaresh(uid);edit=None;edit_values={}
    raw=request.args.get("virayesh") if request.method=="GET" else values.get("rid") if values.get("amal")=="bedehi_virayesh" else None
    if raw:
        try:rid=mali.shenase(raw)
        except ValueError:
            if request.method=="GET":abort(404)
            rid=None
        edit=next((r for r in report["bedehiha"] if r["id"]==rid and not r["laghv"]),None)
        if not edit and request.method=="GET":abort(404)
        if edit:edit_values=values if request.method=="POST" else dict(edit,noskhe=edit["edit_noskhe"])
    return render_template("mali_bedehi.html", **report,edit=edit,edit_values=edit_values,hesabha=accounts,
        hesab_map={a["id"]:a["esm"] for a in accounts}, csrf=token, khata=khata, values=values,
        key_new=values.get("darkhast") if values.get("amal")=="bedehi" else secrets.token_urlsafe(24),
        key_pay=values.get("darkhast") if values.get("amal")=="tasvie" else secrets.token_urlsafe(24),
        emrooz=taghvim.today_string(), pool=lambda n:taghvim.to_persian_digits(f"{n:,}")),code,{"Cache-Control":"no-store"}


@app.route("/mali", methods=["GET", "POST"])
@niaz_be_vorood
def mali_safhe():
    import secrets
    import sqlite3
    from flask import abort
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        if request.method == "POST":
            abort(403)
        return redirect(url_for("tanzimat_safhe"))
    token = session.setdefault("mali_csrf", secrets.token_urlsafe(32))
    khata = None
    code = 200
    values = request.form.to_dict() if request.method == "POST" else {}
    if request.method == "POST":
        if not secrets.compare_digest(token, request.form.get("csrf", "")):
            abort(403)
        try:
            action = request.form.get("amal")
            if action == "hesab":
                mali.hesab_sakhtan(uid, values)
            elif action == "daste":
                mali.daste_sakhtan(uid, values)
            elif action == "boodje":
                mali.boodje_sakhtan(uid, values)
            elif action == "hadaf_mali":
                mali.hadaf_sakhtan(uid, values)
            elif action in ("boodje_virayesh", "hadaf_virayesh"):
                mali.barname_virayesh(uid,"boodje" if action=="boodje_virayesh" else "hadaf",values)
            elif action == "kenar":
                mali.kenar_sabt(uid, values)
            elif action in ("boodje_arshiv", "hadaf_arshiv"):
                mali.mali_arshiv(uid, "boodje" if action == "boodje_arshiv" else "hadaf", mali.shenase(values.get("rid")),mali.shenase(values.get("noskhe")))
            elif action == "sanad":
                sid = mali.shenase(values["sid"]) if values.get("sid") else None
                mali.sabt(uid, values, sid)
            elif action in ("hazf", "bazgardani"):
                mali.hazf_bazgardani(uid, mali.shenase(values.get("sid")), values.get("noskhe"), action == "hazf")
            else:
                raise ValueError("عملیات معتبر نیست")
            return redirect(url_for("mali_safhe"), code=303)
        except ValueError as err:
            khata, code = str(err), 400
        except sqlite3.IntegrityError:
            khata, code = "نام تکراری یا ارتباط نامعتبر است؛ اطلاعات را بررسی کن", 400
    today = taghvim.today()
    az = request.args.get("az") or f"{today.year}-{today.month:02d}-01"
    ta = request.args.get("ta") or f"{today.year}-{today.month:02d}-{taghvim.days_in_month(today.year,today.month):02d}"
    try:
        dade = mali.gozaresh(uid, az, ta)
    except ValueError as err:
        return str(err), 400
    edit = None
    events = []
    sid_value = request.args.get("virayesh")
    if sid_value:
        try:
            edit = mali.sanad(uid, mali.shenase(sid_value))
        except ValueError:
            abort(404)
        if not edit or edit["hazf"]:
            abort(404)
        events = mali.roydadha(uid, edit["id"])
    if request.method != "POST" and edit:
        values = dict(edit, sid=edit["id"])
    values.setdefault("tarikh", taghvim.today_string())
    values.setdefault("vaziat", "anjam")
    values.setdefault("noe", "hazine")
    txn = values if (request.method == "POST" and values.get("amal") == "sanad") or edit else {}
    txn.setdefault("noe", "hazine")
    txn.setdefault("vaziat", "anjam")
    txn.setdefault("tarikh", taghvim.today_string())
    bud_form = values if request.method=="POST" and values.get("amal") in ("boodje","boodje_virayesh") else {}
    goal_form = values if request.method=="POST" and values.get("amal") in ("hadaf_mali","hadaf_virayesh") else {}
    if request.method=="GET":
        if sum(bool(request.args.get(k)) for k in ("virayesh","boodje_virayesh","hadaf_virayesh"))>1:abort(400)
        for kind,key in (("boodje","boodje_virayesh"),("hadaf","hadaf_virayesh")):
            if request.args.get(key):
                try:row=mali.barname_gereftan(uid,kind,mali.shenase(request.args[key]))
                except ValueError:abort(404)
                if not row:abort(404)
                form=dict(row,rid=row["id"],amal=key)
                if kind=="boodje":bud_form=form
                else:goal_form=form
    return render_template("mali.html", **dade, **mali.barname_mali(uid), bud_form=bud_form, goal_form=goal_form, plan_new=request.args.get("form","") if request.method=="GET" else "", takhsis_key=values.get("darkhast") if values.get("amal")=="kenar" else secrets.token_urlsafe(24), khata=khata, csrf=token, values=values, txn=txn,
                           darkhast=txn.get("darkhast") or secrets.token_urlsafe(24),
                           edit=edit, roydadha=events, noeha=mali.NOE, hesab_noe=mali.HESAB_NOE,
                           emrooz=taghvim.today_string(), pool=lambda n: taghvim.to_persian_digits(f"{n:,}")), code, {"Cache-Control":"no-store"}



@app.route("/mali/darayi", methods=["GET", "POST"])
@niaz_be_vorood
def mali_darayi_safhe():
    import secrets, sqlite3
    from flask import abort
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        return redirect(url_for("tanzimat_safhe"))
    # darayi requires mali, even if darayi toggle is off we still allow page but hide link elsewhere
    token = session.setdefault("mali_csrf", secrets.token_urlsafe(32))
    khata = None
    code = 200
    if request.method == "POST":
        if not secrets.compare_digest(token, request.form.get("csrf","")):
            abort(403)
        try:
            amal = request.form.get("amal")
            if amal == "buy":
                mali_darayi.buy_darayi(uid, onvan=request.form.get("onvan"), noe=request.form.get("noe"), meghdar_str=request.form.get("meghdar"), karat=request.form.get("karat"), tarikh=request.form.get("tarikh"), mablagh_str=request.form.get("mablagh"), funding=request.form.get("funding"), hesab_id=request.form.get("hesab_id"), hadaf_id=request.form.get("hadaf_id"), tozih=request.form.get("tozih",""), darkhast=request.form.get("darkhast"), coin_type=request.form.get("coin_type"), bourse_namad=request.form.get("bourse_namad"))
            elif amal == "sell":
                mali_darayi.sell_darayi(uid, int(request.form.get("darayi_id")), meghdar_str=request.form.get("meghdar"), mablagh_str=request.form.get("mablagh"), hesab_id=request.form.get("hesab_id"), tarikh=request.form.get("tarikh"), darkhast=request.form.get("darkhast"))
            elif amal == "cancel_sale":
                mali_darayi.cancel_sale(uid, int(request.form.get("darayi_id")), int(request.form.get("forosh_id")))
            elif amal == "cancel":
                mali_darayi.cancel_darayi(uid, int(request.form.get("darayi_id")))
            elif amal == "edit":
                mali_darayi.edit_darayi(uid, int(request.form.get("darayi_id")), onvan=request.form.get("onvan"), meghdar_str=request.form.get("meghdar"), karat=request.form.get("karat"), tarikh=request.form.get("tarikh"), tozih=request.form.get("tozih"))
            else:
                raise ValueError("عملیات نامعتبر")
            return redirect(url_for("mali_darayi_safhe"), code=303)
        except Exception as e:
            khata, code = str(e), 400
    try:
        darayis = mali_darayi.list_darayi(uid)
    except Exception as e:
        darayis = []
        if "does not exist" in str(e):
            khata = "جدول دارایی ساخته شد، دوباره تلاش کن"
    return render_template("mali_darayi.html", darayis=darayis, csrf=token, khata=khata, hesabha=mali.hesabha(uid), hadafhaye_mali=[]), code, {"Cache-Control":"no-store"}

@app.route("/mali/darayi/baygani")
@niaz_be_vorood
def mali_darayi_baygani():
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        return redirect(url_for("tanzimat_safhe"))
    try:
        darayis = mali_darayi.list_darayi(uid, include_canceled=True)
        baygani = [d for d in darayis if d.get("laghv")]
    except:
        baygani = []
    return render_template("mali_darayi_baygani.html", bayganis=baygani)

@app.route("/mali/payamak", methods=["GET", "POST"])
@niaz_be_vorood
def mali_payamak_safhe():
    import secrets
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["mali"]:
        return redirect(url_for("tanzimat_safhe"))
    token = session.setdefault("mali_csrf", secrets.token_urlsafe(32))
    khata = None
    if request.method == "POST":
        if not secrets.compare_digest(token, request.form.get("csrf","")):
            from flask import abort; abort(403)
        try:
            amal = request.form.get("amal")
            pid = request.form.get("id")
            if amal == "classify":
                mali_payamak.update_payamak(uid, int(pid), daste_id=request.form.get("daste_id"), hesab_id=request.form.get("hesab_id"), tozih=request.form.get("tozih"), hidden=request.form.get("hidden")=="1")
            elif amal == "toggle_hidden":
                mali_payamak.update_payamak(uid, int(pid), hidden=request.form.get("hidden")=="1")
            elif amal == "delete":
                mali_payamak.delete_payamak(uid, int(pid))
            else:
                raise ValueError("عملیات نامعتبر")
            return redirect(url_for("mali_payamak_safhe"), code=303)
        except Exception as e:
            khata = str(e)
    try:
        payamaks = mali_payamak.list_payamak(uid)
    except Exception:
        payamaks = []
    # قالب اصلی تو payamakhha می‌خواهد — هر دو نام را می‌دهیم تا با هر قالبی کار کند
    try:
        dasteha = mali.dasteha(uid)
    except: dasteha = []
    try:
        hesabha = mali.hesabha(uid)
    except: hesabha = []
    return render_template("mali_payamak.html", payamaks=payamaks, payamakhha=payamaks, csrf=token, khata=khata, dasteha=dasteha, hesabha=hesabha)

@app.route("/period")
@niaz_be_vorood
def period_safhe():
    karbar_id = session["karbar_id"]
    if not tanzimat.gereftan(karbar_id)["period"]:
        return redirect(url_for("tanzimat_safhe"))

    try:
        tarikh_entekhab = tarikh_sabt_period(request.args.get("tarikh"))
        roban = dade_roban_period(karbar_id, tarikh_entekhab, request.args.get("roban"))
    except ValueError as khata:
        return str(khata), 400
    emrooz_obj = taghvim.parse(tarikh_entekhab)
    # Browsing a month does not silently change the form's chosen date.
    import re
    mah_darkhast = request.args.get("mah")
    try:
        if mah_darkhast:
            pak = mah_darkhast.strip().translate(str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")).replace("/", "-")
            if not re.fullmatch(r"[0-9]{4}-[0-9]{1,2}", pak):
                raise ValueError()
            year, month = map(int, pak.split("-"))
            mah_obj = taghvim.parse(f"{year:04d}-{month:02d}-01")
        else:
            mah_obj = taghvim.parse(f"{emrooz_obj.year:04d}-{emrooz_obj.month:02d}-01")
    except Exception:
        return "ماه معتبر نیست؛ قالب درست مانند 1405-07 است", 400
    year, month = mah_obj.year, mah_obj.month
    az = f"{year:04d}-{month:02d}-01"
    ta = f"{year:04d}-{month:02d}-{taghvim.days_in_month(year, month):02d}"
    khaneha = [f"{year:04d}-{month:02d}-{day:02d}" for day in range(1, taghvim.days_in_month(year, month) + 1)]
    prev_year, prev_month = (year - 1, 12) if month == 1 else (year, month - 1)
    next_year, next_month = (year + 1, 1) if month == 12 else (year, month + 1)
    mah_ghabl = f"{prev_year:04d}-{prev_month:02d}" if prev_year >= 1 else None
    mah_baad = f"{next_year:04d}-{next_month:02d}" if next_year <= 9377 else None
    from database import bekhoon
    # Read only dates for markers. No private note text is loaded for the calendar.
    daily = bekhoon(
        "SELECT DISTINCT tarikh FROM hal_barchasbha WHERE karbar_id=? AND tarikh>=? AND tarikh<=? "
        "UNION SELECT tarikh FROM period_yaddasht WHERE karbar_id=? AND tarikh>=? AND tarikh<=? AND TRIM(matn)!=''",
        (karbar_id, az, ta, karbar_id, az, ta),
    )
    recorded = {r["tarikh"] for r in daily}
    spotting = {r["tarikh"] for r in bekhoon(
        "SELECT DISTINCT tarikh FROM hal_barchasbha WHERE karbar_id=? AND tarikh>=? AND tarikh<=? "
        "AND goroh='lakebini' AND barchasb='داشتم'", (karbar_id, az, ta),
    )}
    actual = period.roozhaye_dore(karbar_id, az, ta)
    predicted = {t for t in period.roozhaye_pishbini(karbar_id, az, ta) if t >= taghvim.today_string() and t not in actual}

    return render_template(
        "period.html", **roban,
        payamha=period_payamha.payamhaye_safhe(karbar_id, tarikh_entekhab),
        vaziat=period.vaziat(karbar_id),
        dore_baz=period.dore_baz(karbar_id),
        doreha=period.hame(karbar_id),
        jarayanha=hal.JARAYANHA,
        dardha=hal.DARDHAYE_DORE,
        digarha=hal.DORE_DIGAR,
        dore_tasvir=hal.DORE_TASVIR,
        barchasbha=hal.barchasbhaye_rooz(karbar_id, tarikh_entekhab),
        gorohhaye_sabt=hal.GOROHHAYE_MOJAZ,
        onvan_gorohha=hal.ONVAN_GOROHHA,
        gorohhaye_taki=hal.GOROHHAYE_TAKI,
        alaem_delkhah=hal.alaem_delkhah(karbar_id),
        yaddasht_period=hal.yaddasht_period(karbar_id, tarikh_entekhab),
        tarikh_entekhab=tarikh_entekhab,
        tarikh_entekhab_matn=taghvim.format_short(emrooz_obj),
        khaneha=khaneha,
        roozhaye_dore=actual,
        roozhaye_pishbini=predicted,
        roozhaye_lakebini=spotting,
        roozhaye_sabt=recorded,
        mah_ghabl=mah_ghabl, mah_baad=mah_baad,
        roozhaye_hafte=taghvim.WEEKDAY_SHORT,
        khanehaye_khali=range(taghvim.weekday_index(mah_obj)),
        emrooz_str=taghvim.today_string(),
        mah_onvan=taghvim.month_label(year, month),
    )


def dade_gozaresh_period(karbar_id, args):
    """One server-side selection for preview and export; never trust client IDs."""
    from datetime import timedelta
    from database import bekhoon
    az = tarikh_sabt_period(args.get("az") or (taghvim.today() - timedelta(days=89)).strftime("%Y-%m-%d"))
    ta = tarikh_sabt_period(args.get("ta") or taghvim.today_string())
    if az > ta:
        raise ValueError("تاریخ شروع نباید بعد از تاریخ پایان باشد")
    hassas = {"sine", "tarashoh", "delkhah"}
    gorohha = list(hal.GOROHHAYE_MOJAZ)
    entekhab = args.get("entekhab") == "1"
    gozide = set(args.getlist("goroh")) & set(gorohha) if entekhab else set(gorohha) - hassas
    jensi = entekhab and args.get("jensi") == "1"
    namayesh_dore = not entekhab or args.get("dore") == "1"
    yaddashtha = bekhoon(
        "SELECT tarikh, matn FROM period_yaddasht WHERE karbar_id = ? "
        "AND tarikh >= ? AND tarikh <= ? AND TRIM(matn) != '' ORDER BY tarikh DESC",
        (karbar_id, az, ta),
    )
    note_dates = set(args.getlist("yaddasht")) if entekhab else set()
    note_dates &= {n["tarikh"] for n in yaddashtha}
    radifha = bekhoon(
        "SELECT tarikh, goroh, barchasb FROM hal_barchasbha WHERE karbar_id = ? "
        "AND tarikh >= ? AND tarikh <= ? ORDER BY tarikh DESC, goroh, barchasb",
        (karbar_id, az, ta),
    )
    # Unknown legacy groups are excluded; sexual labels require explicit consent.
    radifha = [r for r in radifha if r["goroh"] in gozide and
               (jensi or r["barchasb"] not in {"میل کم", "میل زیاد"})]
    doreha = []
    if namayesh_dore:
        for d in period.hame(karbar_id):
            r = d["radif"]
            payan = r["payan"] or taghvim.today_string()
            if r["shoroo"] <= ta and payan >= az:
                shoroo_mahdood, payan_mahdood = max(az, r["shoroo"]), min(ta, payan)
                doreha.append({
                    "az": shoroo_mahdood, "ta": payan_mahdood,
                    "shoroo_matn": taghvim.format_short(taghvim.parse(shoroo_mahdood)),
                    "payan_matn": taghvim.format_short(taghvim.parse(payan_mahdood)),
                    "tool_dore": (taghvim.parse(payan_mahdood) - taghvim.parse(shoroo_mahdood)).days + 1,
                    "tool_charkhe": None,
                    "mahdood": shoroo_mahdood != r["shoroo"] or payan_mahdood != payan or not r["payan"],
                })
    # Do not leak cycle membership when cycle history is unchecked.
    hame_dore = period.roozhaye_dore(karbar_id, az, ta) if namayesh_dore else set()
    roozha = {}
    def rooz(tarikh):
        return roozha.setdefault(tarikh, {
            "tarikh": tarikh, "tarikh_matn": taghvim.format_short(taghvim.parse(tarikh)),
            "dar_dore": tarikh in hame_dore, "barchasbha": [], "gorohha": {}, "yaddasht": "",
        })
    for r in radifha:
        item = rooz(r["tarikh"])
        item["barchasbha"].append(r["barchasb"])
        item["gorohha"].setdefault(r["goroh"], []).append(r["barchasb"])
    for n in yaddashtha:
        if n["tarikh"] in note_dates:
            rooz(n["tarikh"])["yaddasht"] = n["matn"]
    return dict(
        az=az, ta=ta, gorohha=gorohha, gozide=gozide, hassas=hassas,
        jensi=jensi, namayesh_dore=namayesh_dore, yaddashtha=yaddashtha,
        note_dates=note_dates, radifha=radifha, doreha=doreha,
        liste_rooz=[roozha[t] for t in sorted(roozha, reverse=True)],
        onvan_gorohha=hal.ONVAN_GOROHHA,
    )


def dade_amar_period(karbar_id, args):
    from datetime import timedelta
    from database import bekhoon
    az = tarikh_sabt_period(args.get("az") or (taghvim.today() - timedelta(days=89)).strftime("%Y-%m-%d"))
    ta = tarikh_sabt_period(args.get("ta") or taghvim.today_string())
    if az > ta:
        raise ValueError("تاریخ شروع نباید بعد از تاریخ پایان باشد")
    gorohha = list(hal.GOROHHAYE_MOJAZ)
    hassas = {"sine", "tarashoh", "delkhah"}
    entekhab = args.get("entekhab") == "1"
    gozide = (set(args.getlist("goroh")) & set(gorohha)) if entekhab else set(gorohha) - hassas
    jensi = entekhab and args.get("jensi") == "1"
    # Notes, mood score, water, sleep and cycle predictions are never queried.
    rows = bekhoon(
        "SELECT DISTINCT tarikh, goroh, barchasb FROM hal_barchasbha "
        "WHERE karbar_id=? AND tarikh>=? AND tarikh<=? ORDER BY goroh, barchasb, tarikh",
        (karbar_id, az, ta),
    )
    rows = [r for r in rows if r["goroh"] in gozide and
            (jensi or r["barchasb"] not in {"میل کم", "میل زیاد"})]
    absent = {**hal.BARCHASBHAYE_HICH, "jarayan": "بدون خونریزی", "lakebini": "نداشتم",
              "lakhte": "نداشتم", "sheddat_dard": "بدون درد"}
    group_days, counts = {}, {}
    all_days = set()
    for r in rows:
        g, label, date = r["goroh"], r["barchasb"], r["tarikh"]
        all_days.add(date)
        group_days.setdefault(g, set()).add(date)
        counts.setdefault((g, label), set()).add(date)
    groups, ranking = [], []
    for g in gorohha:
        if g not in gozide:
            continue
        n = len(group_days.get(g, ()))
        items = []
        for (group, label), days in counts.items():
            if group != g:
                continue
            item = dict(goroh=g, barchasb=label, tedad=len(days),
                        darsad=round(100 * len(days) / n, 1), nabood=label == absent.get(g))
            items.append(item)
            if not item["nabood"]:
                ranking.append(item)
        items.sort(key=lambda item: (-item["tedad"], item["barchasb"]))
        groups.append(dict(goroh=g, tedad_rooz=n, gozineha=items))
    ranking.sort(key=lambda item: (-item["tedad"], item["goroh"], item["barchasb"]))
    span = (taghvim.parse(ta) - taghvim.parse(az)).days + 1
    return dict(
        az=az, ta=ta, gorohha=gorohha, hassas=hassas, gozide=gozide, jensi=jensi,
        onvan_gorohha=hal.ONVAN_GOROHHA, grooh_amar=groups, portekrar=ranking[:10],
        tedad_baze=span, tedad_rooz=len(all_days), bedoon_sabt=span - len(all_days),
        tedad_gozine=len(counts),
    )


@app.route("/period/amar")
@niaz_be_vorood
def period_amar():
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["period"]:
        return redirect(url_for("tanzimat_safhe"))
    try:
        dade = dade_amar_period(uid, request.args)
        khata = None
    except ValueError as err:
        # Never substitute a wider range on invalid input.
        from werkzeug.datastructures import MultiDict
        dade = dade_amar_period(uid, MultiDict())
        dade.update(grooh_amar=[], portekrar=[], tedad_rooz=0, tedad_gozine=0)
        khata = str(err)
    return render_template("period_amar.html", **dade, khata=khata), (400 if khata else 200), {
        "Cache-Control": "no-store", "Referrer-Policy": "no-referrer",
    }


@app.route("/period/gozaresh")
@niaz_be_vorood
def period_gozaresh():
    karbar_id = session["karbar_id"]
    if not tanzimat.gereftan(karbar_id)["period"]:
        return redirect(url_for("tanzimat_safhe"))
    khata = None
    try:
        dade = dade_gozaresh_period(karbar_id, request.args)
    except ValueError as err:
        khata = str(err)
        # Invalid input never silently becomes a wider report.
        from werkzeug.datastructures import MultiDict
        dade = dade_gozaresh_period(karbar_id, MultiDict())
        dade.update(liste_rooz=[], doreha=[], radifha=[])
    from urllib.parse import urlencode
    params = [("entekhab", "1"), ("az", dade["az"]), ("ta", dade["ta"])]
    params += [("goroh", g) for g in dade["gorohha"] if g in dade["gozide"]]
    params += [("yaddasht", t) for t in sorted(dade["note_dates"])]
    if dade["jensi"]:
        params.append(("jensi", "1"))
    if dade["namayesh_dore"]:
        params.append(("dore", "1"))
    return render_template(
        "period_gozaresh.html", **dade, khata=khata,
        csv_url=url_for("period_csv") + "?" + urlencode(params),
        # Compatibility while replacing the template; no forecast in new report.
        vaziat={"charkhe": "—", "halat": "hich"},
        emrooz_matn=taghvim.format_full(),
    ), (400 if khata else 200), {"Cache-Control": "no-store", "Referrer-Policy": "no-referrer"}


@app.route("/period/csv")
@niaz_be_vorood
def period_csv():
    karbar_id = session["karbar_id"]
    if not tanzimat.gereftan(karbar_id)["period"]:
        return redirect(url_for("tanzimat_safhe"))
    try:
        dade = dade_gozaresh_period(karbar_id, request.args)
    except ValueError as err:
        return str(err), 400
    import csv
    import io
    from flask import Response
    def amn(value):
        value = str(value)
        if value.lstrip().startswith(("=", "+", "-", "@")) or value.startswith(("\t", "\r", "\n")):
            return "'" + value
        return value
    out = io.StringIO(newline="")
    writer = csv.writer(out)
    writer.writerow(["tarikh", "dar_dore", "goroh", "barchasb"])
    for r in dade["liste_rooz"]:
        for g, labels in r["gorohha"].items():
            for label in labels:
                writer.writerow([r["tarikh"], int(r["dar_dore"]), g, amn(label)])
        if r["yaddasht"]:
            writer.writerow([r["tarikh"], int(r["dar_dore"]), "yaddasht_period", amn(r["yaddasht"])])
    for d in dade["doreha"]:
        writer.writerow([d["az"], 1, "dore", d["az"] + " تا " + d["ta"]])
    return Response(
        "\ufeff" + out.getvalue(), mimetype="text/csv",
        headers={"Content-Disposition": "attachment; filename=gozaresh_dore.csv", "Cache-Control": "no-store"},
    )


@app.post("/api/period/shoroo")
@niaz_be_vorood
def api_period_shoroo():
    if not tanzimat.gereftan(session["karbar_id"])["period"]:
        return jsonify(ok=False, khata="پریود ترکر در تنظیمات خاموش است"), 403
    if not period.shoroo(session["karbar_id"]):
        return jsonify(ok=False, khata="یک دوره باز داری — اول پایانش را بزن"), 400
    return jsonify(ok=True)


@app.post("/api/period/payan")
@niaz_be_vorood
def api_period_payan():
    if not tanzimat.gereftan(session["karbar_id"])["period"]:
        return jsonify(ok=False, khata="پریود ترکر در تنظیمات خاموش است"), 403
    if not period.payan(session["karbar_id"]):
        return jsonify(ok=False, khata="دوره بازی وجود ندارد"), 400
    return jsonify(ok=True)


@app.post("/api/period/<int:dore_id>/hazf")
@niaz_be_vorood
def api_period_hazf(dore_id):
    if not tanzimat.gereftan(session["karbar_id"])["period"]:
        return jsonify(ok=False, khata="پریود ترکر در تنظیمات خاموش است"), 403
    period.hazf(session["karbar_id"], dore_id)
    return jsonify(ok=True)


@app.post("/api/monasebat/afzoodan")
@niaz_be_vorood
def api_monasebat_afzoodan():
    karbar_id = session["karbar_id"]
    d = request.get_json(silent=True) or {}
    try:
        mid = monasebat.sakhtan(karbar_id, d.get("onvan"), d.get("rooz"), d.get("mah"), d.get("saat") or "")
        return jsonify({"ok": True, "id": mid})
    except Exception as e:
        return jsonify({"ok": False, "khata": str(e)}), 400

@app.post("/api/monasebat/<int:mon_id>/hazf")
@niaz_be_vorood
def api_monasebat_hazf(mon_id):
    karbar_id = session["karbar_id"]
    r = monasebat.ba_id(mon_id)
    if not r or r["karbar_id"] != karbar_id:
        return jsonify({"ok": False, "khata": "یافت نشد"}), 404
    monasebat.hazf(mon_id)
    return jsonify({"ok": True})

@app.post("/api/monasebat/<int:mon_id>/virayesh")
@niaz_be_vorood
def api_monasebat_virayesh(mon_id):
    karbar_id = session["karbar_id"]
    r = monasebat.ba_id(mon_id)
    if not r or r["karbar_id"] != karbar_id:
        return jsonify({"ok": False, "khata": "یافت نشد"}), 404
    d = request.get_json(silent=True) or {}
    try:
        monasebat.virayesh(mon_id, d.get("onvan"), d.get("rooz"), d.get("mah"), d.get("saat") or "")
        return jsonify({"ok": True})
    except Exception as e:
        return jsonify({"ok": False, "khata": str(e)}), 400

@app.post("/api/tanzimat")
@niaz_be_vorood
def api_tanzimat():
    dade = request.get_json(silent=True) or {}
    if not tanzimat.taghir(session["karbar_id"], dade.get("kelid"), dade.get("meghdar")):
        return jsonify(ok=False, khata="کلید نامعتبر است"), 400
    return jsonify(ok=True)


@app.post("/api/daste/<int:daste_id>/hazf")
@niaz_be_vorood
def api_daste_hazf(daste_id):
    d = daste.ba_id(daste_id)
    if not d or d["karbar_id"] != session["karbar_id"]:
        return jsonify({"ok": False}), 404
    daste.hazf(daste_id)
    return jsonify({"ok": True})


@app.post("/api/kar/afzoodan")
@niaz_be_vorood
def api_kar_afzoodan():
    karbar_id = session["karbar_id"]
    data = request.get_json() or {}
    onvan = (data.get("onvan") or "").strip()

    if not onvan:
        return jsonify({"ok": False, "khata": "عنوان خالی است"}), 400

    mohem = 1 if data.get("mohem") else 0
    if mohem and not kar.ja_darad(karbar_id):
        return jsonify({
            "ok": False,
            "khata": f"بیشتر از {MAX_FOCUS_TASKS} کار مهم نمی شود",
        }), 400

    daste_id = data.get("daste_id") or None
    if daste_id:
        d = daste.ba_id(daste_id)
        if not d or d["karbar_id"] != karbar_id:
            daste_id = None

    jozeiat = (data.get("jozeiat") or "").strip()[:500]
    kar_id = kar.sakhtan(karbar_id, onvan, mohem=mohem, daste_id=daste_id, jozeiat=jozeiat)
    rang = ""
    if daste_id:
        rang = daste.ba_id(daste_id)["rang"]
    return jsonify({"ok": True, "id": kar_id, "rang": rang})


@app.post("/api/hadaf/afzoodan")
@niaz_be_vorood
def api_hadaf_afzoodan():
    karbar_id = session["karbar_id"]
    data = request.get_json() or {}
    onvan = (data.get("onvan") or "").strip()

    if not onvan:
        return jsonify({"ok": False, "khata": "عنوان خالی است"}), 400

    mohlat = (data.get("mohlat") or "").strip()
    hadaf_id = hadaf.sakhtan(karbar_id, onvan, mohlat)
    return jsonify({"ok": True, "id": hadaf_id})


def hadaf_male_karbar(hadaf_id):
    h = hadaf.ba_id(hadaf_id)
    return h if h and h["karbar_id"] == session["karbar_id"] else None


@app.post("/api/hadaf/<int:hadaf_id>/hazf")
@niaz_be_vorood
def api_hadaf_hazf(hadaf_id):
    if not hadaf_male_karbar(hadaf_id):
        return jsonify({"ok": False}), 404
    hadaf.hazf(hadaf_id)
    return jsonify({"ok": True})


@app.post("/api/hadaf/<int:hadaf_id>/arshiv")
@niaz_be_vorood
def api_hadaf_arshiv(hadaf_id):
    if not hadaf_male_karbar(hadaf_id):
        return jsonify({"ok": False}), 404
    return jsonify({"ok": True, "arshiv": hadaf.arshiv(hadaf_id)})


@app.post("/api/hadaf/<int:hadaf_id>/zir")
@niaz_be_vorood
def api_zir_afzoodan(hadaf_id):
    if not hadaf_male_karbar(hadaf_id):
        return jsonify({"ok": False}), 404

    data = request.get_json() or {}
    onvan = (data.get("onvan") or "").strip()
    if not onvan:
        return jsonify({"ok": False, "khata": "عنوان خالی است"}), 400

    zir_id = hadaf.zir_sakhtan(hadaf_id, onvan)
    return jsonify({"ok": True, "id": zir_id, "amar": hadaf.amar_hadaf(hadaf_id)})


def zir_male_karbar(zir_id):
    z = hadaf.zir_ba_id(zir_id)
    if not z:
        return None
    return z if hadaf_male_karbar(z["hadaf_id"]) else None


@app.post("/api/zir/<int:zir_id>/tik")
@niaz_be_vorood
def api_zir_tik(zir_id):
    z = zir_male_karbar(zir_id)
    if not z:
        return jsonify({"ok": False}), 404
    zade = hadaf.zir_tik(zir_id)
    return jsonify({"ok": True, "zade": zade, "amar": hadaf.amar_hadaf(z["hadaf_id"])})


@app.post("/api/zir/<int:zir_id>/hazf")
@niaz_be_vorood
def api_zir_hazf(zir_id):
    z = zir_male_karbar(zir_id)
    if not z:
        return jsonify({"ok": False}), 404
    hadaf.zir_hazf(zir_id)
    return jsonify({"ok": True, "amar": hadaf.amar_hadaf(z["hadaf_id"])})


@app.post("/api/barname/afzoodan")
@niaz_be_vorood
def api_barname_afzoodan():
    karbar_id = session["karbar_id"]
    data = request.get_json() or {}
    onvan = (data.get("onvan") or "").strip()

    if not onvan:
        return jsonify({"ok": False, "khata": "عنوان خالی است"}), 400

    try:
        rooz = int(data.get("rooz"))
    except (TypeError, ValueError):
        rooz = -1
    if rooz < 0 or rooz > 6:
        return jsonify({"ok": False, "khata": "روز هفته را انتخاب کن"}), 400

    shoroo = barname.saat_pak(data.get("shoroo"))
    if not shoroo:
        return jsonify({"ok": False, "khata": "ساعت شروع درست نیست (مثلاً 8:00)"}), 400

    payan_vorodi = (data.get("payan") or "").strip()
    payan = barname.saat_pak(payan_vorodi)
    if payan_vorodi and not payan:
        return jsonify({"ok": False, "khata": "ساعت پایان درست نیست (مثلاً 10:00)"}), 400

    makan = (data.get("makan") or "").strip()

    kelas_id = barname.sakhtan(karbar_id, rooz, shoroo, payan, onvan, makan)
    return jsonify({"ok": True, "id": kelas_id})


def kelas_male_karbar(kelas_id):
    radif = barname.ba_id(kelas_id)
    return radif if radif and radif["karbar_id"] == session["karbar_id"] else None


@app.post("/api/barname/<int:kelas_id>/hazf")
@niaz_be_vorood
def api_barname_hazf(kelas_id):
    if not kelas_male_karbar(kelas_id):
        return jsonify({"ok": False}), 404
    barname.hazf(kelas_id)
    return jsonify({"ok": True})


@app.post("/api/emtehan/afzoodan")
@niaz_be_vorood
def api_emtehan_afzoodan():
    karbar_id = session["karbar_id"]
    data = request.get_json() or {}
    onvan = (data.get("onvan") or "").strip()
    tarikh = (data.get("tarikh") or "").strip()

    if not onvan:
        return jsonify({"ok": False, "khata": "عنوان یادآوری خالی است"}), 400
    if not tarikh:
        return jsonify({"ok": False, "khata": "تاریخ یادآوری را کامل انتخاب کن"}), 400
    try:
        taghvim.parse(tarikh)
    except Exception:
        return jsonify({"ok": False, "khata": "تاریخ معتبر نیست"}), 400

    emtehan_id = barname.emtehan_sakhtan(karbar_id, onvan, tarikh)
    return jsonify({"ok": True, "id": emtehan_id})


def emtehan_male_karbar(emtehan_id):
    radif = barname.emtehan_ba_id(emtehan_id)
    return radif if radif and radif["karbar_id"] == session["karbar_id"] else None


@app.post("/api/emtehan/<int:emtehan_id>/hazf")
@niaz_be_vorood
def api_emtehan_hazf(emtehan_id):
    if not emtehan_male_karbar(emtehan_id):
        return jsonify({"ok": False}), 404
    barname.emtehan_hazf(emtehan_id)
    return jsonify({"ok": True})





@app.post("/api/rooz/azad")
@niaz_be_vorood
def api_rooz_azad():
    dade = request.get_json(silent=True) or {}
    noe = dade.get("noe")
    if noe == "":
        rooz_azad.hazf(session["karbar_id"])
        return jsonify(ok=True)
    if not rooz_azad.sabt(session["karbar_id"], noe):
        return jsonify(ok=False, khata="نوع روز نامعتبر است"), 400
    return jsonify(ok=True)


@app.post("/api/tamarkoz/sabt")
@niaz_be_vorood
def api_tamarkoz_sabt():
    import secrets
    if not tanzimat.gereftan(session["karbar_id"])["tamarkoz"]:
        return jsonify(ok=False,khata="تایمر در تنظیمات خاموش است"),403
    data=request.get_json(silent=True)
    if not isinstance(data,dict):return jsonify(ok=False,khata="اطلاعات نوبت معتبر نیست"),400
    token=session.get("timer_csrf","");provided=data.get("csrf","")
    if not token or not isinstance(provided,str) or not provided.isascii() or not secrets.compare_digest(token,provided):
        return jsonify(ok=False,khata="صفحه را تازه کن؛ مجوز ثبت معتبر نیست"),403
    try:result=tamarkoz.sabt_neshast(session["karbar_id"],data)
    except ValueError as err:return jsonify(ok=False,khata=str(err)),400
    return jsonify(ok=True,**result),200,{"Cache-Control":"no-store"}


@app.post("/api/gharardad/sabt")
@niaz_be_vorood
def api_gharardad_sabt():
    dade = request.get_json(silent=True) or {}
    matn = (dade.get("matn") or "").strip()
    if not matn:
        return jsonify(ok=False, khata="متن قول خالی است"), 400
    if len(matn) > 120:
        return jsonify(ok=False, khata="قول کوتاه تر بنویس (حداکثر ۱۲۰ حرف)"), 400
    gharardad.sabt(session["karbar_id"], matn)
    return jsonify(ok=True)


@app.post("/api/gharardad/natije")
@niaz_be_vorood
def api_gharardad_natije():
    dade = request.get_json(silent=True) or {}
    if not gharardad.natije_sabt(session["karbar_id"], dade.get("natije")):
        return jsonify(ok=False, khata="اول باید قول این هفته ثبت شده باشد"), 400
    return jsonify(ok=True)


@app.post("/api/daste/afzoodan")
@niaz_be_vorood
def api_daste_afzoodan():
    karbar_id = session["karbar_id"]
    data = request.get_json() or {}
    esm = (data.get("esm") or "").strip()

    if not esm:
        return jsonify({"ok": False, "khata": "اسم خالی است"}), 400

    tedad = len(daste.hame(karbar_id))
    if tedad >= 12:
        return jsonify({"ok": False, "khata": "بیشتر از ۱۲ دسته نمی شود"}), 400

    rang = RANGHAYE_ADAT[tedad % len(RANGHAYE_ADAT)]
    daste_id = daste.sakhtan(karbar_id, esm, rang, tedad)
    return jsonify({"ok": True, "id": daste_id, "rang": rang, "esm": esm})


@app.post("/api/kar/<int:kar_id>/tik")
@niaz_be_vorood
def api_kar_tik(kar_id):
    karbar_id = session["karbar_id"]
    radif = kar.ba_id(kar_id)
    if not radif or radif["karbar_id"] != karbar_id:
        return jsonify({"ok": False}), 404

    zade = kar.tik(kar_id)
    amar = kar.darsad_rooz(karbar_id)
    halat = angize.halat_pishraft(amar["darsad"])
    return jsonify({
        "ok": True,
        "zade": zade,
        "amar": amar,
        "halat": halat,
        "payan": angize.jomle_payan() if amar["darsad"] == 100 else "",
    })


@app.post("/api/kar/<int:kar_id>/virayesh")
@niaz_be_vorood
def api_kar_virayesh(kar_id):
    karbar_id = session["karbar_id"]
    radif = kar.ba_id(kar_id)
    if not radif or radif["karbar_id"] != karbar_id:
        return jsonify({"ok": False}), 404

    data = request.get_json() or {}
    onvan = (data.get("onvan") or "").strip()
    if not onvan:
        return jsonify({"ok": False, "khata": "عنوان خالی است"}), 400

    jozeiat = (data.get("jozeiat") or "").strip()[:500]
    kar.virayesh(kar_id, onvan, jozeiat)
    return jsonify({"ok": True})


@app.post("/api/kar/<int:kar_id>/hazf")
@niaz_be_vorood
def api_kar_hazf(kar_id):
    karbar_id = session["karbar_id"]
    radif = kar.ba_id(kar_id)
    if not radif or radif["karbar_id"] != karbar_id:
        return jsonify({"ok": False}), 404
    kar.hazf(kar_id)
    return jsonify({"ok": True, "amar": kar.darsad_rooz(karbar_id)})


@app.post("/api/kar/<int:kar_id>/farda")
@niaz_be_vorood
def api_kar_farda(kar_id):
    karbar_id = session["karbar_id"]
    radif = kar.ba_id(kar_id)
    if not radif or radif["karbar_id"] != karbar_id:
        return jsonify({"ok": False}), 404
    return jsonify({"ok": True, "tarikh": kar.beferest_farda(kar_id)})


@app.post("/api/adat/afzoodan")
@niaz_be_vorood
def api_adat_afzoodan():
    karbar_id = session["karbar_id"]
    data = request.get_json() or {}
    esm = (data.get("esm") or "").strip()

    if not esm:
        return jsonify({"ok": False, "khata": "اسم عادت خالی است"}), 400

    ghablia = adat.hame(karbar_id)
    if len(ghablia) >= 8:
        return jsonify({"ok": False, "khata": "بیشتر از ۸ عادت نمی شود"}), 400

    tartib = len(ghablia)
    rang = RANGHAYE_ADAT[tartib % len(RANGHAYE_ADAT)]
    adat_id = adat.sakhtan(karbar_id, esm, rang, 7, tartib)

    return jsonify({"ok": True, "id": adat_id, "rang": rang})


@app.post("/api/adat/<int:adat_id>/hazf")
@niaz_be_vorood
def api_adat_hazf(adat_id):
    karbar_id = session["karbar_id"]
    radif = adat.ba_id(adat_id)
    if not radif or radif["karbar_id"] != karbar_id:
        return jsonify({"ok": False}), 404
    adat.hazf(adat_id)
    return jsonify({"ok": True, "tedad_emrooz": adat.tedad_emrooz(karbar_id)})


@app.post("/api/adat/<int:adat_id>/tik")
@niaz_be_vorood
def api_adat_tik(adat_id):
    karbar_id = session["karbar_id"]
    radif = adat.ba_id(adat_id)
    if not radif or radif["karbar_id"] != karbar_id:
        return jsonify({"ok": False}), 404

    data = request.get_json() or {}
    tarikh = data.get("tarikh") or taghvim.today_string()
    zade = adat.tik(adat_id, tarikh)
    return jsonify({
        "ok": True,
        "zade": zade,
        "streak": adat.streak(adat_id),
        "tedad_emrooz": adat.tedad_emrooz(karbar_id),
    })


@app.post("/api/hal")
@niaz_be_vorood
def api_hal():
    data = request.get_json() or {}
    nomre = hal.sabt_hal(session["karbar_id"], data.get("nomre", 5))
    return jsonify({
        "ok": True,
        "nomre": nomre,
        "estiker": hal.estiker(nomre),
        "matn": hal.matn(nomre),
    })


@app.post("/api/khab")
@niaz_be_vorood
def api_khab():
    data = request.get_json() or {}
    karbar_id = session["karbar_id"]

    if "keyfiat" in data:
        if not hal.sabt_khab_keyfiat(karbar_id, data.get("keyfiat")):
            return jsonify({"ok": False, "khata": "کیفیت نامعتبر است"}), 400
        return jsonify({"ok": True})

    if "zohr" in data:
        natije = hal.sabt_khab_zohr(karbar_id, data.get("zohr"))
        if natije is None:
            return jsonify({"ok": False, "khata": "خواب ظهر باید عددی بین 0 تا 12 باشد"}), 400
        return jsonify({"ok": True})

    if "sotoon" in data:
        natije = hal.sabt_saat_khab(karbar_id, data.get("sotoon"), data.get("meghdar"))
        if natije is None:
            return jsonify({"ok": False, "khata": "ساعت درست نیست (مثلا 23 یا 1:30)"}), 400
        return jsonify({"ok": True})

    saat = hal.sabt_khab(karbar_id, data.get("saat"))
    if saat is None:
        return jsonify({"ok": False, "khata": "ساعت خواب باید عددی بین 0 تا 24 باشد"}), 400
    return jsonify({"ok": True, "saat": saat})


@app.post("/api/ab")
@niaz_be_vorood
def api_ab():
    data = request.get_json() or {}
    meghdar = hal.sabt_ab(session["karbar_id"], data.get("meghdar"))
    if meghdar is None:
        return jsonify({"ok": False, "khata": "تعداد لیوان باید عددی بین 0 تا 30 باشد"}), 400
    return jsonify({"ok": True, "meghdar": meghdar})


@app.post("/api/hal/barchasb")
@niaz_be_vorood
def api_hal_barchasb():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify(ok=False, khata="اطلاعات معتبر نیست"), 400
    goroh = data.get("goroh")
    barchasb = data.get("barchasb")
    if not isinstance(goroh, str) or not isinstance(barchasb, str):
        return jsonify(ok=False, khata="برچسب نامعتبر است"), 400
    if not hal.barchasb_mojaz(session["karbar_id"], goroh, barchasb):
        return jsonify(ok=False, khata="برچسب نامعتبر است"), 400
    karbar_id = session["karbar_id"]
    if not tanzimat.gereftan(karbar_id)["period"]:
        return jsonify(ok=False, khata="پریود ترکر در تنظیمات خاموش است"), 403
    try:
        tarikh = tarikh_sabt_period(data.get("tarikh"))
    except ValueError as khata:
        return jsonify(ok=False, khata=str(khata)), 400
    if hal.gereftan(karbar_id, tarikh)["tamam_shode"]:
        return jsonify(ok=False, khata="این روز بسته شده؛ برای ویرایش ابتدا روز را باز کن"), 423
    zade = hal.barchasb_tik(karbar_id, goroh, barchasb, tarikh)
    entekhabha = {
        kelid: sorted(meghdar)
        for kelid, meghdar in hal.barchasbhaye_rooz(karbar_id, tarikh).items()
    }
    return jsonify(ok=True, zade=zade, tarikh=tarikh, barchasbha=entekhabha)


@app.post("/api/period/alamat-delkhah")
@niaz_be_vorood
def api_period_alamat_delkhah():
    dade = request.get_json(silent=True)
    if not isinstance(dade, dict):
        return jsonify(ok=False, khata="اطلاعات معتبر نیست"), 400
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["period"]:
        return jsonify(ok=False, khata="پریود ترکر خاموش است"), 403
    try:
        tarikh = tarikh_sabt_period(dade.get("tarikh"))
    except ValueError as khata:
        return jsonify(ok=False, khata=str(khata)), 400
    if hal.gereftan(uid, tarikh)["tamam_shode"]:
        return jsonify(ok=False, khata="این روز بسته شده است"), 423
    esm = hal.sakhtan_alamat_delkhah(uid, dade.get("esm"))
    if esm is None:
        return jsonify(ok=False, khata="نام علامت باید ۱ تا ۶۰ حرف باشد؛ حداکثر ۱۰۰ علامت دلخواه می توانی داشته باشی"), 400
    if esm not in hal.barchasbhaye_rooz(uid, tarikh)["delkhah"]:
        hal.barchasb_tik(uid, "delkhah", esm, tarikh)
    return jsonify(ok=True, esm=esm, tarikh=tarikh)


@app.post("/api/period/yaddasht")
@niaz_be_vorood
def api_period_yaddasht():
    dade = request.get_json(silent=True)
    if not isinstance(dade, dict):
        return jsonify(ok=False, khata="اطلاعات معتبر نیست"), 400
    uid = session["karbar_id"]
    if not tanzimat.gereftan(uid)["period"]:
        return jsonify(ok=False, khata="پریود ترکر خاموش است"), 403
    try:
        tarikh = tarikh_sabt_period(dade.get("tarikh"))
    except ValueError as khata:
        return jsonify(ok=False, khata=str(khata)), 400
    if hal.gereftan(uid, tarikh)["tamam_shode"]:
        return jsonify(ok=False, khata="این روز بسته شده است"), 423
    if not hal.sabt_yaddasht_period(uid, dade.get("matn"), tarikh):
        return jsonify(ok=False, khata="یادداشت باید متن و حداکثر ۲۰۰۰ حرف باشد"), 400
    return jsonify(ok=True, tarikh=tarikh)


@app.post("/api/matnha")
@niaz_be_vorood
def api_matnha():
    data = request.get_json() or {}
    hal.sabt_matnha(
        session["karbar_id"],
        data.get("che_adami", ""),
        data.get("zehn_dargir", ""),
    )
    return jsonify({"ok": True})


@app.post("/api/tamam")
@niaz_be_vorood
def api_tamam():
    tamam = hal.tamam_kardan(session["karbar_id"])
    return jsonify({
        "ok": True,
        "tamam": tamam,
        "payam": angize.jomle_payan() if tamam else "",
    })


@app.post("/api/tam")
@niaz_be_vorood
def api_tam():
    data = request.get_json() or {}
    tam = data.get("tam", "dark")
    karbar.taghir_tam(session["karbar_id"], tam)
    return jsonify({"ok": True, "tam": tam})


if __name__ == "__main__":
    rah_andazi()
    print(f"\n  پلنر آماده است  →  http://127.0.0.1:{PORT}\n")
    app.run(debug=DEBUG, host=HOST, port=PORT)
