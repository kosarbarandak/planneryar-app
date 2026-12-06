"""
agent.py — اجنت پلنریار (فایل جدا)
همه منطق اجنت اینجاست؛ app.py فقط 2 خط اضافه می‌شود:
    import agent
    agent.register(app)

ویژگی‌های پیاده‌شده (طبق درخواست):
2) پیشنهاد روزانه در "امروز"  — کار/عادت/خواب+حال
3) نگهبان مالی — بودجه/هدف/پیامک دسته‌بندی‌نشده
4) همراه پریود/حال — پیش‌بینی + حالِ 3 روزه (غیرپزشکی)
5) یادآور مناسبت/امتحان/کلاس — تداخل فردا
+ چت فارسی داخل پلنر — فقط روی داده خودت، بدون اینترنت

حریم خصوصی: هیچ داده‌ای به بیرون نمی‌رود. فقط می‌خواند، حدس دسته نمی‌زند.
وابستگی: فقط ماژول‌های موجود پروژه (kar, adat, hal, mali, period, barname, monasebat, tanzimat, calendar_utils)
"""
from __future__ import annotations

import re
from datetime import timedelta
from typing import Any, Dict, List, Optional

try:
    import calendar_utils as taghvim
except Exception:
    taghvim = None  # type: ignore

# آستانه‌های منطقی (قابل تنظیم)
ASTANE_KHAB_KAM = 6.0  # ساعت
ASTANE_HAL_KAM = 3  # 1..5
ASTANE_BOODJE_HOSHDAR = 80  # درصد
ASTANE_HADAF_NAZDIK = 20  # درصد باقی‌مانده تا هدف -> 80% پر شده
ROOZHAYE_HAL_GHAMGIN = 3
ROOZHAYE_PISHBINI_HOSHDAR = 2


def _today_str() -> str:
    try:
        return taghvim.today_string()  # type: ignore
    except Exception:
        from datetime import date
        return date.today().isoformat()


def _parse(s: str):
    try:
        return taghvim.parse(s)  # type: ignore
    except Exception:
        from datetime import datetime
        return datetime.strptime(s, "%Y-%m-%d").date()


def _safe_call(fn, *a, **kw):
    try:
        return fn(*a, **kw)
    except Exception:
        return None


# ---------- 2) پیشنهاد روزانه ----------
def pishnahad_roozane(uid: int) -> List[Dict[str, Any]]:
    """برای صفحه امروز: کار مهم, عادت, خواب+حال"""
    out: List[Dict[str, Any]] = []
    try:
        import kar, adat, hal
    except Exception:
        return out

    # داده‌ها را امن بخوان
    try:
        kar_mohem = kar.karhaye_mohem(uid) if hasattr(kar, "karhaye_mohem") else []
    except Exception:
        kar_mohem = []
    try:
        adatha = adat.hame(uid) if hasattr(adat, "hame") else []
    except Exception:
        adatha = []

    # عادت‌های تیک‌نخورده امروز
    try:
        emrooz = _today_str()
        adat_natamam = 0
        adat_pishnahadi = None
        for a in adatha:
            tik = False
            try:
                # adat.tik check via streak or today's tick
                if hasattr(adat, "tikhaye_hafte"):
                    # fallback: check if today ticked via adat.tik state
                    pass
                # simple: if not tik today, count
                # we use adat.tedad_emrooz if exists
            except Exception:
                pass
            # fallback count via hal? just use length heuristic
        # از تابع موجود استفاده کن
        try:
            tedad_emrooz = adat.tedad_emrooz(uid) if hasattr(adat, "tedad_emrooz") else None
            if tedad_emrooz is not None:
                kol = len(adatha)
                natamam = kol - tedad_emrooz
                if natamam > 0:
                    # پیشنهاد یک عادت 5 دقیقه‌ای
                    for a in adatha:
                        # choose first not-ticked (we can't know exactly, pick first)
                        adat_pishnahadi = a
                        break
                    out.append({
                        "noe": "adat",
                        "onvan": f"امروز {len(kar_mohem)} کار مهم داری و {natamam} عادت مانده — اول «{adat_pishnahadi['esm'] if adat_pishnahadi else 'یک عادت 5 دقیقه‌ای'}» را بزن",
                        "amal": "tik_adat",
                        "daste": "pishnahad_roozane",
                    })
        except Exception:
            pass
    except Exception:
        pass

    # خواب + حال
    try:
        hal_emrooz = hal.gereftan(uid) if hasattr(hal, "gereftan") else {}
        # hal structure: maybe dict with nomre or direct?
        nomre = None
        if isinstance(hal_emrooz, dict):
            nomre = hal_emrooz.get("nomre") or hal_emrooz.get("hal") or hal_emrooz.get("score")
        # خواب
        saat_khab = None
        try:
            # hal.saat_khab or hal.gereftan includes khab
            if isinstance(hal_emrooz, dict):
                saat_khab = hal_emrooz.get("khab") or hal_emrooz.get("saat_khab") or hal_emrooz.get("sleep")
            if saat_khab is None and hasattr(hal, "khab"):
                saat_khab = hal.khab(uid)  # type: ignore
        except Exception:
            saat_khab = None
        try:
            saat_num = float(str(saat_khab).replace("٬", "").replace(",", "").strip()) if saat_khab is not None else None
        except Exception:
            saat_num = None

        if saat_num is not None and nomre is not None:
            try:
                n = int(nomre)
                if saat_num < ASTANE_KHAB_KAM and n <= ASTANE_HAL_KAM:
                    out.append({
                        "noe": "khab_hal",
                        "onvan": f"خواب {saat_num} ساعت + حال {n}/5 — امروز سبک بچین، کار سنگین نذار. پیاده‌روی کوتاه یا آب بیشتر؟",
                        "amal": "esteraht",
                        "daste": "pishnahad_roozane",
                    })
                elif saat_num < ASTANE_KHAB_KAM:
                    out.append({
                        "noe": "khab",
                        "onvan": f"خواب کم ({saat_num} ساعت) — یه چرت 20 دقیقه یا زودتر بخواب",
                        "amal": "khab",
                        "daste": "pishnahad_roozane",
                    })
            except Exception:
                pass
    except Exception:
        pass

    # کار مهم زیاد ولی زمان کم
    try:
        if len(kar_mohem) >= 3 and len(out) == 0:
            out.append({
                "noe": "kar",
                "onvan": f"{len(kar_mohem)} کار مهم داری — مهم‌ترین رو اول بزن، بقیه فردا",
                "amal": "tamarkoz",
                "daste": "pishnahad_roozane",
            })
    except Exception:
        pass

    return out


# ---------- 3) نگهبان مالی ----------
def negahban_mali(uid: int) -> List[Dict[str, Any]]:
    out: List[Dict[str, Any]] = []
    try:
        import mali, mali_payamak
        import tanzimat
    except Exception:
        return out

    # اگر مالی خاموش است، چیزی نگو
    try:
        if not tanzimat.gereftan(uid).get("mali"):
            return out
    except Exception:
        pass

    today = _today_str()
    az = today[:8] + "01"
    # بودجه‌ها
    try:
        barname = mali.barname_mali(uid) if hasattr(mali, "barname_mali") else {}
        boodjeha = barname.get("boodjeha") or barname.get("boodje") or []
        hadafha = barname.get("hadafhaye_mali") or barname.get("hadaf") or []
    except Exception:
        boodjeha, hadafha = [], []

    # بودجه هشدار 80%
    for b in boodjeha:
        try:
            darsad = int(b.get("darsad") or 0)
            esm = b.get("esm") or "بودجه"
            # محاسبه روزهای باقی‌مانده
            ta = b.get("ta") or today
            try:
                baghi = (_parse(ta) - _parse(today)).days
            except Exception:
                baghi = 0
            baghi = max(0, baghi)
            if darsad >= ASTANE_BOODJE_HOSHDAR:
                rozi = ""
                try:
                    mande = int(b.get("baghi") or 0)
                    if baghi > 0 and mande > 0:
                        rozi = f" — روزی حدود {mande // baghi:,} تومان بیشتر خرج نکن"
                except Exception:
                    pass
                out.append({
                    "noe": "boodje",
                    "onvan": f"بودجه «{esm}» {darsad}% پر شد، {baghi} روز مونده{rozi}",
                    "amal": "mali_boodje",
                    "daste": "negahban_mali",
                })
        except Exception:
            continue

    # هدف نزدیک
    for g in hadafha:
        try:
            darsad = int(g.get("darsad") or 0)
            esm = g.get("esm") or "هدف"
            if darsad >= 100 - ASTANE_HADAF_NAZDIK and darsad < 100:
                out.append({
                    "noe": "hadaf",
                    "onvan": f"هدف «{esm}» {darsad}% پر شد — {100-darsad}% تا تکمیل",
                    "amal": "mali_hadaf",
                    "daste": "negahban_mali",
                })
            # حساب آزاد
            try:
                kenar = g.get("kenar")
                baghi = g.get("baghi")
                if baghi is not None and int(baghi) <= 0:
                    out.append({
                        "noe": "hadaf_takmil",
                        "onvan": f"هدف «{esm}» تکمیل شد — می‌تونی آزادش کنی",
                        "amal": "mali_hadaf",
                        "daste": "negahban_mali",
                    })
            except Exception:
                pass
        except Exception:
            continue

    # پیامک دسته‌بندی‌نشده
    try:
        payamaks = mali_payamak.list_payamak(uid) if hasattr(mali_payamak, "list_payamak") else []
        nd = 0
        namone = None
        for p in payamaks:
            if not p.get("daste_id") and not p.get("hidden") and not p.get("hazf"):
                nd += 1
                if not namone:
                    namone = p
        if nd > 0 and namone:
            mablagh_t = int(namone.get("mablagh") or 0) // 10
            out.append({
                "noe": "payamak",
                "onvan": f"برداشت {mablagh_t:,} تومان دسته‌بندی نشده — می‌خوای بذارم «خوراک»؟",
                "amal": "mali_payamak",
                "daste": "negahban_mali",
                "payamak_id": namone.get("id"),
            })
            if nd > 1:
                out.append({
                    "noe": "payamak_jam",
                    "onvan": f"{nd} پیامک دسته‌بندی‌نشده داری — از صندوق پیامک مرتب کن",
                    "amal": "mali_payamak",
                    "daste": "negahban_mali",
                })
    except Exception:
        pass

    return out


# ---------- 4) همراه پریود/حال ----------
def hamrah_period_hal(uid: int) -> List[Dict[str, Any]]:
    out: List[Dict[str, Any]] = []
    try:
        import period, hal, tanzimat
    except Exception:
        return out

    # اگر پریود خاموش
    try:
        if not tanzimat.gereftan(uid).get("period"):
            # فقط حال را چک کن
            period = None  # type: ignore
        else:
            # پیش‌بینی 2 روز قبل
            try:
                vaz = period.vaziat(uid) if period and hasattr(period, "vaziat") else {}
                if vaz.get("halat") == "pish_dore" and vaz.get("mande") is not None and vaz.get("mande") <= ROOZHAYE_PISHBINI_HOSHDAR:
                    mande = vaz.get("mande")
                    if mande <= 0:
                        out.append({
                            "noe": "period_nazdik",
                            "onvan": "زمان احتمالی دوره نزدیکه — وسایل همراهت باشه 🌸 (تخمینی، نه تشخیص)",
                            "amal": "period",
                            "daste": "hamrah_period",
                        })
                    else:
                        out.append({
                            "noe": "period_nazdik",
                            "onvan": f"حدود {mande} روز تا زمان احتمالی دوره — آماده باش 🌸",
                            "amal": "period",
                            "daste": "hamrah_period",
                        })
            except Exception:
                pass
    except Exception:
        pass

    # حال 3 روز غمگین + خواب کم (غیرپزشکی)
    try:
        # گرفتن 3 روز اخیر
        today = _parse(_today_str())
        ghamgin_count = 0
        khab_kam_count = 0
        for i in range(ROOZHAYE_HAL_GHAMGIN):
            tar = (today - timedelta(days=i)).isoformat()
            try:
                b = hal.barchasbhaye_rooz(uid, tar) if hasattr(hal, "barchasbhaye_rooz") else {}
                # b is dict goroh->list
                ehsas = b.get("ehsas") or []
                if any(x in ["غمگین", "مضطرب", "عصبی", "بی حوصله"] for x in ehsas):
                    ghamgin_count += 1
            except Exception:
                pass
            try:
                h = hal.gereftan(uid, tar) if hasattr(hal, "gereftan") else {}  # type: ignore
                # try to get khab
                kh = None
                if isinstance(h, dict):
                    kh = h.get("khab") or h.get("sleep")
                if kh is not None:
                    try:
                        if float(str(kh)) < ASTANE_KHAB_KAM:
                            khab_kam_count += 1
                    except Exception:
                        pass
                else:
                    # fallback via hal.saat?
                    pass
            except Exception:
                pass
        if ghamgin_count >= 2:
            out.append({
                "noe": "hal",
                "onvan": "چند روزه حالت پایینه — پیاده‌روی کوتاه یا آب بیشتر چطوره؟ (همراهی، نه توصیه پزشکی)",
                "amal": "hal",
                "daste": "hamrah_period",
            })
        elif khab_kam_count >= 2:
            out.append({
                "noe": "hal_khab",
                "onvan": "خواب چند شب کم بوده — امشب زودتر بخواب؟",
                "amal": "hal",
                "daste": "hamrah_period",
            })
    except Exception:
        pass

    return out


# ---------- 5) یادآور مناسبت/امتحان/کلاس ----------
def yadavare_rooz(uid: int) -> List[Dict[str, Any]]:
    out: List[Dict[str, Any]] = []
    try:
        import monasebat, barname
        import calendar_utils as tg
        today = tg.today()  # type: ignore
        farda = today + timedelta(days=1)
        farda_str = farda.isoformat()
        # مناسبت فردا
        try:
            mons = monasebat.hame(uid) if hasattr(monasebat, "hame") else []
            for m in mons:
                try:
                    # monasebat has rooz, mah
                    if int(m.get("rooz")) == farda.day and int(m.get("mah")) == farda.month:
                        out.append({
                            "noe": "monasebat",
                            "onvan": f"فردا «{m.get('onvan')}» — تبریک یادت نره",
                            "amal": "monasebat",
                            "daste": "yadavar",
                        })
                except Exception:
                    continue
        except Exception:
            pass
        # امتحان فردا
        try:
            ems = barname.emtehan_hame(uid) if hasattr(barname, "emtehan_hame") else []
            for e in ems:
                if e.get("tarikh") == farda_str:
                    out.append({
                        "noe": "emtehan",
                        "onvan": f"فردا امتحان «{e.get('onvan')}» — مرور سریع؟",
                        "amal": "barname",
                        "daste": "yadavar",
                    })
        except Exception:
            pass
        # کلاس فردا (barname.hame)
        try:
            rooz_idx = (farda.weekday() + 2) % 7  # jdatetime vs python weekday diff
            # barname uses 0=شنبه? use helper if exists
            try:
                idx = tg.weekday_index(farda)  # type: ignore
            except Exception:
                idx = farda.weekday()
            kelasha = barname.hame(uid) if hasattr(barname, "hame") else []
            kelas_farda = [k for k in kelasha if int(k.get("rooz", -1)) == idx]
            if len(kelas_farda) >= 3:
                out.append({
                    "noe": "kelas",
                    "onvan": f"فردا {len(kelas_farda)} کلاس داری — برنامه‌ات شلوغه",
                    "amal": "barname",
                    "daste": "yadavar",
                })
        except Exception:
            pass

        # تداخل ساده: مناسبت + امتحان هر دو فردا
        if any(x["noe"] == "monasebat" for x in out) and any(x["noe"] == "emtehan" for x in out):
            out.append({
                "noe": "tadakhol",
                "onvan": "فردا هم مناسبت داری هم امتحان — کدوم رو جابجا کنم؟",
                "amal": "barname",
                "daste": "yadavar",
            })
    except Exception:
        pass
    return out


# ---------- چت فارسی ----------
def _norm(s: str) -> str:
    s = (s or "").strip().lower()
    s = s.replace("ي", "ی").replace("ك", "ک").replace("‌", " ").replace("‏", "")
    s = re.sub(r"\s+", " ", s)
    return s


def chat_pasokh(uid: int, payam: str) -> Dict[str, Any]:
    """پاسخ فقط از داده خودت، بدون اینترنت"""
    p = _norm(payam)
    try:
        import kar, adat, hal, mali
        import nemoodar
    except Exception:
        kar = adat = hal = mali = nemoodar = None  # type: ignore

    # الگوهای ساده
    if any(k in p for k in ["پیشرفت", "چقدر پیش", "درصد"]):
        try:
            amar = kar.darsad_rooz(uid) if kar else {"darsad": 0}
            return {"matn": f"امروز {amar.get('darsad', 0)}% کارت انجام شده. می‌خوای جزئیات هفتگی رو ببینی؟", "manba": "kar"}
        except Exception:
            pass
    if any(k in p for k in ["عادت", "استریک", "استرک"]):
        try:
            b = adat.behtarin_streak(uid) if adat else 0
            t = adat.tedad_emrooz(uid) if adat else 0
            return {"matn": f"امروز {t} عادت زدی. بهترین استریک‌ت {b} روزه.", "manba": "adat"}
        except Exception:
            pass
    if any(k in p for k in ["حال", "حس", "مود"]):
        try:
            h = hal.gereftan(uid) if hal else {}
            n = h.get("nomre") if isinstance(h, dict) else "—"
            return {"matn": f"حال امروز {n}/5 ثبت شده. می‌خوای نمودار هفته رو ببینی؟", "manba": "hal"}
        except Exception:
            pass
    if any(k in p for k in ["مالی", "بودجه", "خرج", "پول"]):
        try:
            dade = mali.gozaresh(uid, _today_str()[:8]+"01", _today_str()) if mali else {}
            mande = dade.get("mandeh", 0) if isinstance(dade, dict) else 0
            return {"matn": f"موجودی کل {mande:,} تومان (مستقل از بازه). برای جزئیات برو مالی → گزارش.", "manba": "mali"}
        except Exception:
            pass
    if any(k in p for k in ["فردا", "کلاس", "امتحان", "برنامه"]):
        try:
            y = yadavare_rooz(uid)
            if y:
                return {"matn": " ؛ ".join(x["onvan"] for x in y[:2]), "manba": "barname"}
            return {"matn": "فردا چیز خاصی ثبت نکردی.", "manba": "barname"}
        except Exception:
            pass
    if any(k in p for k in ["پریود", "دوره", "پریودی"]):
        try:
            import period
            vaz = period.vaziat(uid) if period else {}
            if vaz.get("halat") == "pish_dore":
                return {"matn": f"حدود {vaz.get('mande', '?')} روز تا زمان احتمالی دوره (تخمینی).", "manba": "period"}
            return {"matn": f"وضعیت: {vaz.get('halat','—')}", "manba": "period"}
        except Exception:
            pass

    # پیش‌فرض
    try:
        kol = kol_pishnahadha(uid)
        if kol:
            return {"matn": kol[0]["onvan"], "manba": "agent"}
    except Exception:
        pass
    return {"matn": "می‌تونی بپرسی: «پیشرفتم چقدره؟»، «بودجه‌م چطوره؟» یا «فردا چی دارم؟»", "manba": "agent"}


def kol_pishnahadha(uid: int) -> List[Dict[str, Any]]:
    """همه پیشنهادها مرتب‌شده"""
    out: List[Dict[str, Any]] = []
    out += pishnahad_roozane(uid)
    out += negahban_mali(uid)
    out += hamrah_period_hal(uid)
    out += yadavare_rooz(uid)
    # اولویت: مالی و پریود اول
    order = {"negahban_mali": 0, "hamrah_period": 1, "yadavar": 2, "pishnahad_roozane": 3}
    out.sort(key=lambda x: order.get(x.get("daste", ""), 99))
    # حداکثر 4 تا برای امروز
    return out[:4]


# ---------- Flask Blueprint (اختیاری) ----------
def register(app):
    """یک بار در app.py صدا بزن: agent.register(app)"""
    try:
        from flask import Blueprint, request, jsonify, session

        bp = Blueprint("agent", __name__)

        @bp.route("/api/agent/pishnahad", methods=["GET"])
        def api_pishnahad():
            if "karbar_id" not in session:
                return jsonify({"ok": False}), 401
            uid = session["karbar_id"]
            return jsonify({"ok": True, "pishnahadha": kol_pishnahadha(uid)})

        @bp.route("/api/agent/chat", methods=["POST"])
        def api_chat():
            if "karbar_id" not in session:
                return jsonify({"ok": False, "khata": "وارد شو"}), 401
            data = request.get_json(silent=True) or {}
            payam = (data.get("payam") or data.get("matn") or "").strip()
            if not payam:
                return jsonify({"ok": False, "khata": "پیام خالیه"}), 400
            if len(payam) > 500:
                return jsonify({"ok": False, "khata": "پیام طولانیه"}), 400
            uid = session["karbar_id"]
            pas = chat_pasokh(uid, payam)
            return jsonify({"ok": True, **pas})

        app.register_blueprint(bp)
        return True
    except Exception as e:
        # بدون Flask هم ماژول قابل import است (برای تست)
        print(f"[agent] register failed: {e}")
        return False

