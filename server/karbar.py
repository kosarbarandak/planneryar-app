from datetime import datetime

from werkzeug.security import generate_password_hash, check_password_hash

import calendar_utils as taghvim
from database import bekhoon, benevis


def alan():
    return datetime.now().isoformat(timespec="seconds")


def sakhtan(esm, nam_karbari, ramz, tavallod="", modir=0):
    return benevis(
        "INSERT INTO karbaran (esm, nam_karbari, ramz_hash, tavallod, modir, tarikh_sakht) "
        "VALUES (?, ?, ?, ?, ?, ?)",
        (esm.strip(), nam_karbari.lower().strip(), generate_password_hash(ramz),
         tavallod.strip(), modir, alan()),
    )


def ba_id(karbar_id):
    return bekhoon("SELECT * FROM karbaran WHERE id = ?", (karbar_id,), yeki=True)


def ba_nam(nam_karbari):
    return bekhoon(
        "SELECT * FROM karbaran WHERE nam_karbari = ?",
        (nam_karbari.lower().strip(),),
        yeki=True,
    )


def hame():
    return bekhoon("SELECT * FROM karbaran ORDER BY id DESC")


def nam_gerefte_shode(nam_karbari):
    return ba_nam(nam_karbari) is not None


def vorood(nam_karbari, ramz):
    karbar = ba_nam(nam_karbari)
    if not karbar:
        return None
    if not karbar["faal"]:
        return None
    if not check_password_hash(karbar["ramz_hash"], ramz):
        return None
    return karbar


def tavallod_emrooz(karbar, rooz=None):
    if not karbar["tavallod"]:
        return False
    rooz = rooz or taghvim.today()
    mah, mahe_rooz = karbar["tavallod"].split("-")
    return int(mah) == rooz.month and int(mahe_rooz) == rooz.day


def taghir_ramz(karbar_id, ramz_jadid):
    benevis(
        "UPDATE karbaran SET ramz_hash = ? WHERE id = ?",
        (generate_password_hash(ramz_jadid), karbar_id),
    )


def taghir_tam(karbar_id, tam):
    if tam not in ("dark", "light"):
        tam = "dark"
    benevis("UPDATE karbaran SET tam = ? WHERE id = ?", (tam, karbar_id))


def faal_kardan(karbar_id, faal):
    benevis("UPDATE karbaran SET faal = ? WHERE id = ?", (1 if faal else 0, karbar_id))