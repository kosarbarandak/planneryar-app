import calendar_utils as taghvim
import database


NATIJEHAYE_MOJAZ = {"kamel", "nesbi", "nashod"}


def hafte_alan():
    return taghvim.week_start().strftime("%Y-%m-%d")


def gereftan(karbar_id):
    return database.bekhoon(
        "SELECT * FROM gharardadha WHERE karbar_id = ? AND hafte = ?",
        (karbar_id, hafte_alan()), yeki=True,
    )


def sabt(karbar_id, matn):
    matn = (matn or "").strip()
    if not matn:
        return None
    database.benevis(
        "INSERT INTO gharardadha (karbar_id, hafte, matn) VALUES (?, ?, ?)"
        " ON CONFLICT (karbar_id, hafte) DO UPDATE SET matn = excluded.matn",
        (karbar_id, hafte_alan(), matn),
    )
    return gereftan(karbar_id)


def natije_sabt(karbar_id, natije):
    if natije not in NATIJEHAYE_MOJAZ:
        return False
    radif = gereftan(karbar_id)
    if not radif:
        return False
    database.benevis(
        "UPDATE gharardadha SET natije = ? WHERE id = ?",
        (natije, radif["id"]),
    )
    return True


def tarikhche(karbar_id, tedad=8):
    return database.bekhoon(
        "SELECT * FROM gharardadha WHERE karbar_id = ? AND hafte < ?"
        " ORDER BY hafte DESC LIMIT ?",
        (karbar_id, hafte_alan(), tedad),
    )