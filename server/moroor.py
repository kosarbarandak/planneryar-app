from datetime import datetime

import calendar_utils as taghvim
import hal
import kar
from database import bekhoon, benevis


def alan():
    return datetime.now().isoformat(timespec="seconds")


def shanbe_hafte(rooz=None):
    return taghvim.week_start(rooz).strftime("%Y-%m-%d")


def gereftan(karbar_id, shanbe=None):
    shanbe = shanbe or shanbe_hafte()
    return bekhoon(
        "SELECT * FROM moroor_hafte WHERE karbar_id = ? AND shanbe = ?",
        (karbar_id, shanbe),
        yeki=True,
    )


def sabt(karbar_id, khoob_bood, bad_bood, taghir_badi, shanbe=None):
    shanbe = shanbe or shanbe_hafte()
    nomre = kar.miangin_hafte(karbar_id)

    ghabli = gereftan(karbar_id, shanbe)
    if ghabli:
        benevis(
            "UPDATE moroor_hafte SET khoob_bood = ?, bad_bood = ?, "
            "taghir_badi = ?, nomre = ? WHERE id = ?",
            (khoob_bood.strip(), bad_bood.strip(), taghir_badi.strip(),
             nomre, ghabli["id"]),
        )
        return ghabli["id"]

    return benevis(
        "INSERT INTO moroor_hafte (karbar_id, shanbe, khoob_bood, bad_bood, "
        "taghir_badi, nomre, tarikh_sakht) VALUES (?, ?, ?, ?, ?, ?, ?)",
        (karbar_id, shanbe, khoob_bood.strip(), bad_bood.strip(),
         taghir_badi.strip(), nomre, alan()),
    )


def tarikhche(karbar_id, tedad=10):
    return bekhoon(
        "SELECT * FROM moroor_hafte WHERE karbar_id = ? "
        "ORDER BY shanbe DESC LIMIT ?",
        (karbar_id, tedad),
    )


def gozaresh_hafte(karbar_id, roozha=None):
    roozha = roozha or taghvim.week_dates()
    karha = kar.darsad_hafte(karbar_id, roozha)
    halha = hal.hafte(karbar_id, roozha)

    natije = []
    for i, rooz_obj in enumerate(roozha):
        natije.append({
            "barchasb": karha[i]["barchasb"],
            "tarikh": karha[i]["tarikh"],
            "darsad": karha[i]["darsad"],
            "hal": halha[i]["hal"],
            "khab": halha[i]["khab"],
        })
    return natije