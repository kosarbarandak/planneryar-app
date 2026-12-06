import calendar_utils as taghvim
import database
import hadaf


SAATHA = []
for h in range(1, 25):
    SAATHA.append(f"{h:02d}:00")
    if h != 24:
        SAATHA.append(f"{h:02d}:30")


def saat_fa(saat):
    if not saat:
        return ""
    bakhsh = saat.split(":")
    return taghvim.to_persian_digits(f"{int(bakhsh[0])}:{bakhsh[1]}")


def saat_pak(matn):
    if not matn:
        return ""
    matn = str(matn).strip()
    for i, raghame_farsi in enumerate("۰۱۲۳۴۵۶۷۸۹"):
        matn = matn.replace(raghame_farsi, str(i))
    for i, raghame_arabi in enumerate("٠١٢٣٤٥٦٧٨٩"):
        matn = matn.replace(raghame_arabi, str(i))
    matn = matn.replace("：", ":").replace(".", ":").replace("/", ":").replace("،", ":")
    bakhsh = matn.split(":")
    try:
        h = int(bakhsh[0])
        m = int(bakhsh[1]) if len(bakhsh) > 1 and bakhsh[1] != "" else 0
    except (ValueError, IndexError):
        return ""
    if h < 1 or h > 24 or m < 0 or m > 59:
        return ""
    return f"{h:02d}:{m:02d}"


def sakhtan(karbar_id, rooz, shoroo, payan, onvan, makan=""):
    return database.benevis(
        "INSERT INTO barname_haftegi (karbar_id, rooz, shoroo, payan, onvan, makan)"
        " VALUES (?, ?, ?, ?, ?, ?)",
        (karbar_id, rooz, shoroo, payan, onvan.strip(), makan.strip()),
    )


def ba_id(kelas_id):
    return database.bekhoon(
        "SELECT * FROM barname_haftegi WHERE id = ?", (kelas_id,), yeki=True
    )


def hazf(kelas_id):
    database.benevis("DELETE FROM barname_haftegi WHERE id = ?", (kelas_id,))


def virayesh(kelas_id, onvan, rooz, shoroo, payan, makan=""):
    database.benevis(
        "UPDATE barname_haftegi SET onvan=?, rooz=?, shoroo=?, payan=?, makan=? WHERE id=?",
        (onvan.strip(), rooz, shoroo, payan, makan.strip(), kelas_id),
    )


def hame(karbar_id):
    radifha = database.bekhoon(
        "SELECT * FROM barname_haftegi WHERE karbar_id = ? ORDER BY rooz, shoroo, id",
        (karbar_id,),
    )
    roozha = [[] for _ in range(7)]
    for r in radifha:
        if 0 <= r["rooz"] <= 6:
            roozha[r["rooz"]].append(r)
    return roozha


def tedad(karbar_id):
    radif = database.bekhoon(
        "SELECT COUNT(*) AS n FROM barname_haftegi WHERE karbar_id = ?",
        (karbar_id,), yeki=True,
    )
    return radif["n"]


def emrooz_kelasha(karbar_id):
    return database.bekhoon(
        "SELECT * FROM barname_haftegi WHERE karbar_id = ? AND rooz = ?"
        " ORDER BY shoroo, id",
        (karbar_id, taghvim.weekday_index()),
    )


def emtehan_sakhtan(karbar_id, onvan, tarikh):
    return database.benevis(
        "INSERT INTO emtehanha (karbar_id, onvan, tarikh) VALUES (?, ?, ?)",
        (karbar_id, onvan.strip(), tarikh),
    )


def emtehan_ba_id(emtehan_id):
    return database.bekhoon(
        "SELECT * FROM emtehanha WHERE id = ?", (emtehan_id,), yeki=True
    )


def emtehan_hazf(emtehan_id):
    database.benevis("DELETE FROM emtehanha WHERE id = ?", (emtehan_id,))


def emtehan_virayesh(emtehan_id, onvan, tarikh):
    database.benevis("UPDATE emtehanha SET onvan=?, tarikh=? WHERE id=?", (onvan.strip(), tarikh, emtehan_id))


def emtehan_hame(karbar_id):
    radifha = database.bekhoon(
        "SELECT * FROM emtehanha WHERE karbar_id = ? ORDER BY tarikh, id",
        (karbar_id,),
    )
    natije = []
    for r in radifha:
        mande = hadaf.rooz_mande(r["tarikh"])
        tarikh_matn = ""
        try:
            tarikh_matn = taghvim.format_short(taghvim.parse(r["tarikh"]))
        except Exception:
            pass
        natije.append({"radif": r, "mande": mande, "tarikh_matn": tarikh_matn})
    return natije


def emtehan_nazdik(karbar_id):
    nazdik = []
    for e in emtehan_hame(karbar_id):
        if e["mande"] is not None and 0 <= e["mande"] <= 7:
            nazdik.append(e)
    return nazdik


def tedad_emtehan(karbar_id):
    radif = database.bekhoon(
        "SELECT COUNT(*) AS n FROM emtehanha WHERE karbar_id = ?",
        (karbar_id,), yeki=True,
    )
    return radif["n"]
