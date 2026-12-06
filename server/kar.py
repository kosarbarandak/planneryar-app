from datetime import datetime

import calendar_utils as taghvim
from database import bekhoon, benevis
from config import MAX_FOCUS_TASKS


def alan():
    return datetime.now().isoformat(timespec="seconds")


def sakhtan(karbar_id, onvan, tarikh=None, mohem=0, daste_id=None, jozeiat=""):
    tarikh = tarikh or taghvim.today_string()
    return benevis(
        "INSERT INTO karha (karbar_id, onvan, tarikh, mohem, daste_id, tarikh_sakht, jozeiat) "
        "VALUES (?, ?, ?, ?, ?, ?, ?)",
        (karbar_id, onvan.strip(), tarikh, mohem, daste_id, alan(), (jozeiat or "").strip()),
    )


def ba_id(kar_id):
    return bekhoon("SELECT * FROM karha WHERE id = ?", (kar_id,), yeki=True)


def rooz(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    return bekhoon(
        "SELECT k.*, d.rang AS daste_rang, d.esm AS daste_esm FROM karha k "
        "LEFT JOIN dasteha d ON d.id = k.daste_id "
        "WHERE k.karbar_id = ? AND k.tarikh = ? "
        "ORDER BY k.mohem DESC, k.tartib, k.id",
        (karbar_id, tarikh),
    )


def karhaye_mohem(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    return bekhoon(
        "SELECT k.*, d.rang AS daste_rang, d.esm AS daste_esm FROM karha k "
        "LEFT JOIN dasteha d ON d.id = k.daste_id "
        "WHERE k.karbar_id = ? AND k.tarikh = ? AND k.mohem = 1 "
        "ORDER BY k.tartib, k.id",
        (karbar_id, tarikh),
    )


def karhaye_adi(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    return bekhoon(
        "SELECT k.*, d.rang AS daste_rang, d.esm AS daste_esm FROM karha k "
        "LEFT JOIN dasteha d ON d.id = k.daste_id "
        "WHERE k.karbar_id = ? AND k.tarikh = ? AND k.mohem = 0 "
        "ORDER BY k.tartib, k.id",
        (karbar_id, tarikh),
    )


def tedad_mohem(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    radif = bekhoon(
        "SELECT COUNT(*) AS n FROM karha WHERE karbar_id = ? AND tarikh = ? AND mohem = 1",
        (karbar_id, tarikh),
        yeki=True,
    )
    return radif["n"]


def ja_darad(karbar_id, tarikh=None):
    return tedad_mohem(karbar_id, tarikh) < MAX_FOCUS_TASKS


def tik(kar_id):
    benevis("UPDATE karha SET anjam_shode = 1 - anjam_shode WHERE id = ?", (kar_id,))
    radif = bekhoon("SELECT anjam_shode FROM karha WHERE id = ?", (kar_id,), yeki=True)
    return bool(radif["anjam_shode"]) if radif else False


def hazf(kar_id):
    benevis("DELETE FROM karha WHERE id = ?", (kar_id,))


def virayesh(kar_id, onvan, jozeiat=""):
    benevis(
        "UPDATE karha SET onvan = ?, jozeiat = ? WHERE id = ?",
        (onvan.strip(), (jozeiat or "").strip(), kar_id),
    )


def beferest_farda(kar_id):
    kar = ba_id(kar_id)
    if not kar:
        return None
    emrooz = taghvim.parse(kar["tarikh"])
    import jdatetime
    farda = emrooz + jdatetime.timedelta(days=1)
    benevis(
        "UPDATE karha SET tarikh = ? WHERE id = ?",
        (farda.strftime("%Y-%m-%d"), kar_id),
    )
    return farda.strftime("%Y-%m-%d")


def darsad_rooz(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    radif = bekhoon(
        "SELECT COUNT(*) AS hame, SUM(anjam_shode) AS shode FROM karha "
        "WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, tarikh),
        yeki=True,
    )
    hame = radif["hame"] or 0
    shode = radif["shode"] or 0
    return {
        "hame": hame,
        "shode": shode,
        "darsad": round(shode / hame * 100) if hame else 0,
    }


def darsad_hafte(karbar_id, roozha=None):
    roozha = roozha or taghvim.week_dates()
    natije = []
    for rooz_obj in roozha:
        tarikh = rooz_obj.strftime("%Y-%m-%d")
        amar = darsad_rooz(karbar_id, tarikh)
        natije.append({
            "tarikh": tarikh,
            "barchasb": taghvim.WEEKDAY_SHORT[taghvim.weekday_index(rooz_obj)],
            "darsad": amar["darsad"],
            "hame": amar["hame"],
            "shode": amar["shode"],
        })
    return natije


def miangin_hafte(karbar_id, roozha=None):
    roozha = roozha or taghvim.week_dates()
    roozhaye_faal = [r["darsad"] for r in darsad_hafte(karbar_id, roozha) if r["hame"] > 0]
    if not roozhaye_faal:
        return 0
    return round(sum(roozhaye_faal) / len(roozhaye_faal))


def taghire_daste(kar_id, daste_id):
    benevis("UPDATE karha SET daste_id = ? WHERE id = ?", (daste_id, kar_id))