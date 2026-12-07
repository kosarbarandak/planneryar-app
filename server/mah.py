import jdatetime

import adat
import calendar_utils as taghvim
import hal
from database import bekhoon


def _jabeja(sal, mah, gam):
    mah += gam
    if mah > 12:
        mah, sal = 1, sal + 1
    elif mah < 1:
        mah, sal = 12, sal - 1
    return sal, mah


def _bazeye_mah(sal, mah):
    tedad = taghvim.days_in_month(sal, mah)
    return f"{sal}-{mah:02d}-01", f"{sal}-{mah:02d}-{tedad:02d}"


def _karhaye_mah(karbar_id, az, ta):
    radifha = bekhoon(
        "SELECT tarikh, onvan, mohem, anjam_shode FROM karha "
        "WHERE karbar_id = ? AND tarikh BETWEEN ? AND ? "
        "ORDER BY mohem DESC, tartib, id",
        (karbar_id, az, ta),
    )
    natije = {}
    for r in radifha:
        natije.setdefault(r["tarikh"], []).append({
            "onvan": r["onvan"],
            "mohem": r["mohem"],
            "shode": r["anjam_shode"],
        })
    return natije


def _halhaye_mah(karbar_id, az, ta):
    radifha = bekhoon(
        "SELECT tarikh, hal, khab, tamam_shode FROM hal_rooz "
        "WHERE karbar_id = ? AND tarikh BETWEEN ? AND ?",
        (karbar_id, az, ta),
    )
    return {r["tarikh"]: r for r in radifha}


def _adathaye_mah(karbar_id, az, ta):
    radifha = bekhoon(
        "SELECT t.tarikh, a.rang FROM adat_tikha t "
        "JOIN adatha a ON a.id = t.adat_id "
        "WHERE a.karbar_id = ? AND t.tarikh BETWEEN ? AND ?",
        (karbar_id, az, ta),
    )
    natije = {}
    for r in radifha:
        natije.setdefault(r["tarikh"], []).append(r["rang"])
    return natije


def _tamarkozhaye_mah(karbar_id, az, ta):
    # جمع دقیقه تمرکز برای هر روز + تفکیک برحسب عنوان کار/عادت
    try:
        radifha = bekhoon(
            "SELECT tarikh, barchasb, SUM(daghighe) AS jam FROM tamarkozha "
            "WHERE karbar_id = ? AND tarikh BETWEEN ? AND ? GROUP BY tarikh, barchasb",
            (karbar_id, az, ta),
        )
    except Exception:
        return {}, {}
    per_barchasb = {}
    jam_kol = {}
    for r in radifha:
        tar = r["tarikh"]
        b = (r["barchasb"] or "").strip() or "مستقل"
        per_barchasb.setdefault(tar, []).append({"barchasb": b, "daghighe": int(r["jam"] or 0)})
        jam_kol[tar] = jam_kol.get(tar, 0) + int(r["jam"] or 0)
    return per_barchasb, jam_kol


def grid(karbar_id, sal=None, mah=None):
    emrooz = taghvim.today()
    sal = int(sal) if sal else emrooz.year
    mah = int(mah) if mah else emrooz.month
    mah = max(1, min(12, mah))

    az, ta = _bazeye_mah(sal, mah)
    karha = _karhaye_mah(karbar_id, az, ta)
    halha = _halhaye_mah(karbar_id, az, ta)
    adatha = _adathaye_mah(karbar_id, az, ta)
    tamarkoz_per, tamarkoz_jam = _tamarkozhaye_mah(karbar_id, az, ta)
    emrooz_str = taghvim.today_string()

    import rooz_azad
    azadha = rooz_azad.hame(karbar_id)

    import period
    import tanzimat
    dore_set, pishbini_set = set(), set()
    if tanzimat.gereftan(karbar_id)["period"]:
        dore_set = period.roozhaye_dore(karbar_id, az, ta)
        pishbini_set = period.roozhaye_pishbini(karbar_id, az, ta)

    hafteha = []
    for radif in taghvim.month_grid(sal, mah):
        khaneha = []
        for rooz_obj in radif:
            if rooz_obj is None:
                khaneha.append(None)
                continue

            tarikh = rooz_obj.strftime("%Y-%m-%d")
            liste_kar = karha.get(tarikh, [])
            shode = sum(1 for k in liste_kar if k["shode"])
            hame = len(liste_kar)
            h = halha.get(tarikh)
            rangha = adatha.get(tarikh, [])

            khaneha.append({
                "rooz": rooz_obj.day,
                "rooz_fa": taghvim.to_persian_digits(rooz_obj.day),
                "tarikh": tarikh,
                "emrooz": tarikh == emrooz_str,
                "gozashte": tarikh < emrooz_str,
                "jome": taghvim.weekday_index(rooz_obj) == 6,
                "karha": liste_kar[:3],
                "bishtar": max(0, hame - 3),
                "hame": hame,
                "shode": shode,
                "darsad": round(shode / hame * 100) if hame else 0,
                "azad": azadha.get(tarikh),
                "dore": tarikh in dore_set,
                "dore_pishbini": tarikh in pishbini_set,
                "hal": h["hal"] if h else None,
                "khab": h["khab"] if h else None,
                "baste": bool(h["tamam_shode"]) if h else False,
                "rangha": rangha[:6],
                "tedad_adat": len(rangha),
                "tamarkoz_jam": tamarkoz_jam.get(tarikh, 0),
                "tamarkoz_per": tamarkoz_per.get(tarikh, []),
            })
        hafteha.append(khaneha)

    hame_rooz = [kh for radif in hafteha for kh in radif if kh]
    faal = [kh for kh in hame_rooz if kh["hame"]]
    ba_hal = [kh["hal"] for kh in hame_rooz if kh["hal"]]
    kamel = [kh for kh in faal if kh["darsad"] == 100]

    sal_gh, mah_gh = _jabeja(sal, mah, -1)
    sal_bd, mah_bd = _jabeja(sal, mah, +1)

    return {
        "sal": sal,
        "mah": mah,
        "onvan": taghvim.month_label(sal, mah),
        "hafteha": hafteha,
        "ghabli": {"sal": sal_gh, "mah": mah_gh},
        "badi": {"sal": sal_bd, "mah": mah_bd},
        "inmah": (sal, mah) == (emrooz.year, emrooz.month),
        "amar": {
            "roozhaye_faal": len(faal),
            "roozhaye_kamel": len(kamel),
            "miangin_kar": round(sum(k["darsad"] for k in faal) / len(faal)) if faal else 0,
            "miangin_hal": round(sum(ba_hal) / len(ba_hal), 1) if ba_hal else 0,
            "hame_kar": sum(kh["hame"] for kh in hame_rooz),
            "shode_kar": sum(kh["shode"] for kh in hame_rooz),
        },
    }


def salha(karbar_id):
    radif = bekhoon(
        "SELECT MIN(tarikh) AS avval FROM karha WHERE karbar_id = ?",
        (karbar_id,), yeki=True,
    )
    emrooz = taghvim.today()
    aval = int(radif["avval"][:4]) if radif and radif["avval"] else emrooz.year
    return list(range(min(aval, emrooz.year), emrooz.year + 2))
