import jdatetime

import calendar_utils as taghvim
from database import bekhoon, benevis


def sakhtan(karbar_id, esm, rang="#7c5cff", hadaf_hafte=7, tartib=0):
    return benevis(
        "INSERT INTO adatha (karbar_id, esm, rang, hadaf_hafte, tartib) "
        "VALUES (?, ?, ?, ?, ?)",
        (karbar_id, esm.strip(), rang, hadaf_hafte, tartib),
    )


def ba_id(adat_id):
    return bekhoon("SELECT * FROM adatha WHERE id = ?", (adat_id,), yeki=True)


def hame(karbar_id):
    return bekhoon(
        "SELECT * FROM adatha WHERE karbar_id = ? AND faal = 1 ORDER BY tartib, id",
        (karbar_id,),
    )


def hazf(adat_id):
    benevis("DELETE FROM adatha WHERE id = ?", (adat_id,))


def virayesh(adat_id, esm, rang, hadaf_hafte):
    benevis(
        "UPDATE adatha SET esm = ?, rang = ?, hadaf_hafte = ? WHERE id = ?",
        (esm.strip(), rang, hadaf_hafte, adat_id),
    )


def tik(adat_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    ghabli = bekhoon(
        "SELECT id FROM adat_tikha WHERE adat_id = ? AND tarikh = ?",
        (adat_id, tarikh),
        yeki=True,
    )
    if ghabli:
        benevis("DELETE FROM adat_tikha WHERE id = ?", (ghabli["id"],))
        return False
    benevis("INSERT INTO adat_tikha (adat_id, tarikh) VALUES (?, ?)", (adat_id, tarikh))
    return True


def tikhaye_hafte(adat_id, roozha=None):
    roozha = roozha or taghvim.week_dates()
    tarikhha = [r.strftime("%Y-%m-%d") for r in roozha]
    jaha = ",".join("?" * len(tarikhha))
    radifha = bekhoon(
        f"SELECT tarikh FROM adat_tikha WHERE adat_id = ? AND tarikh IN ({jaha})",
        (adat_id, *tarikhha),
    )
    zade_shode = {r["tarikh"] for r in radifha}
    return [t in zade_shode for t in tarikhha]


def streak(adat_id):
    radifha = bekhoon(
        "SELECT tarikh FROM adat_tikha WHERE adat_id = ? ORDER BY tarikh DESC",
        (adat_id,),
    )
    if not radifha:
        return 0

    zade_shode = {r["tarikh"] for r in radifha}

    sahib = bekhoon("SELECT karbar_id FROM adatha WHERE id = ?", (adat_id,), yeki=True)
    azadha = set()
    if sahib:
        azadha = {
            r["tarikh"] for r in bekhoon(
                "SELECT tarikh FROM roozhaye_azad WHERE karbar_id = ?",
                (sahib["karbar_id"],),
            )
        }

    shomarande = 0
    rooz = taghvim.today()

    if rooz.strftime("%Y-%m-%d") not in zade_shode:
        rooz = rooz - jdatetime.timedelta(days=1)

    while True:
        t = rooz.strftime("%Y-%m-%d")
        if t in zade_shode:
            shomarande += 1
        elif t not in azadha:
            break
        rooz = rooz - jdatetime.timedelta(days=1)

    return shomarande


def behtarin_streak(karbar_id):
    adatha = hame(karbar_id)
    if not adatha:
        return 0
    return max(streak(a["id"]) for a in adatha)


def tedad_emrooz(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    radif = bekhoon(
        "SELECT COUNT(*) AS n FROM adat_tikha t "
        "JOIN adatha a ON a.id = t.adat_id "
        "WHERE a.karbar_id = ? AND t.tarikh = ?",
        (karbar_id, tarikh),
        yeki=True,
    )
    return radif["n"]