import calendar_utils as taghvim
import database


NOEHAYE_MOJAZ = {"kharab", "azad"}


def sabt(karbar_id, noe):
    if noe not in NOEHAYE_MOJAZ:
        return False
    database.benevis(
        "INSERT INTO roozhaye_azad (karbar_id, tarikh, noe) VALUES (?, ?, ?)"
        " ON CONFLICT (karbar_id, tarikh) DO UPDATE SET noe = excluded.noe",
        (karbar_id, taghvim.today_string(), noe),
    )
    return True


def hazf(karbar_id):
    database.benevis(
        "DELETE FROM roozhaye_azad WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, taghvim.today_string()),
    )


def emrooz(karbar_id):
    radif = database.bekhoon(
        "SELECT noe FROM roozhaye_azad WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, taghvim.today_string()), yeki=True,
    )
    return radif["noe"] if radif else None


def hame(karbar_id):
    radifha = database.bekhoon(
        "SELECT tarikh, noe FROM roozhaye_azad WHERE karbar_id = ?",
        (karbar_id,),
    )
    return {r["tarikh"]: r["noe"] for r in radifha}