import calendar_utils as taghvim
import database


SAGHF_DAGHIGHE = 180


def afzoodan(karbar_id, daghighe, barchasb=""):
    try:
        daghighe = int(daghighe)
    except (TypeError, ValueError):
        return None
    if daghighe < 1 or daghighe > SAGHF_DAGHIGHE:
        return None
    barchasb = (barchasb or "").strip()[:60]
    database.benevis(
        "INSERT INTO tamarkozha (karbar_id, tarikh, daghighe, barchasb)"
        " VALUES (?, ?, ?, ?)",
        (karbar_id, taghvim.today_string(), daghighe, barchasb),
    )
    return emrooz(karbar_id)


def emrooz(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    radif = database.bekhoon(
        "SELECT COALESCE(SUM(daghighe), 0) AS j FROM tamarkozha"
        " WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, tarikh), yeki=True,
    )
    return radif["j"]


def hafte(karbar_id, roozha):
    ja = ",".join("?" * len(roozha))
    radifha = database.bekhoon(
        f"SELECT tarikh, SUM(daghighe) AS j FROM tamarkozha"
        f" WHERE karbar_id = ? AND tarikh IN ({ja}) GROUP BY tarikh",
        (karbar_id, *roozha),
    )
    return {r["tarikh"]: r["j"] for r in radifha}


def sabt_neshast(karbar_id, data):
    """Wrapper for /api/tamarkoz/sabt - validates csrf already outside, stores minutes."""
    if not isinstance(data, dict):
        raise ValueError("اطلاعات نوبت معتبر نیست")
    daghighe = data.get("daghighe")
    barchasb = data.get("barchasb", "")
    # allow Persian digits
    if isinstance(daghighe, str):
        daghighe = daghighe.strip().translate(str.maketrans("۰۱۲۳۴۵۶۷۸۹", "0123456789"))
    try:
        daghighe = int(daghighe)
    except Exception:
        raise ValueError("دقیقه معتبر نیست (۱ تا ۱۸۰)")
    if daghighe < 1 or daghighe > SAGHF_DAGHIGHE:
        raise ValueError("دقیقه باید بین ۱ تا ۱۸۰ باشد")
    barchasb = str(barchasb or "").strip()[:60]
    jam = afzoodan(karbar_id, daghighe, barchasb)
    if jam is None:
        raise ValueError("ثبت دقیقه ممکن نشد")
    return {"jam": jam, "daghighe": daghighe}
