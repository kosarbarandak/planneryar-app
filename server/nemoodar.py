import jdatetime

import calendar_utils as taghvim
from database import bekhoon


BAZEHHA = [
    ("hafte", "هفته"),
    ("mah", "ماه"),
    ("sal", "سال"),
    ("koll", "کل"),
]

PAHNA = 900
BOLANDI = 250
CHAP = 34
RAST = 16
BALA = 14
PAEEN = 40


def _avvalin_tarikh(karbar_id):
    radif = bekhoon(
        "SELECT MIN(t) AS avval FROM ("
        "SELECT MIN(tarikh) AS t FROM karha WHERE karbar_id = ? "
        "UNION SELECT MIN(tarikh) AS t FROM hal_rooz WHERE karbar_id = ?)",
        (karbar_id, karbar_id),
        yeki=True,
    )
    return radif["avval"] if radif and radif["avval"] else taghvim.today_string()


def _sabadha(karbar_id, bazeh):
    emrooz = taghvim.today()

    if bazeh == "hafte":
        roozha = taghvim.week_dates()
        return [
            (r.strftime("%Y-%m-%d"), r.strftime("%Y-%m-%d"),
             taghvim.WEEKDAY_SHORT[taghvim.weekday_index(r)])
            for r in roozha
        ]

    if bazeh == "mah":
        tedad = taghvim.days_in_month(emrooz.year, emrooz.month)
        sabadha = []
        for rooz in range(1, tedad + 1):
            t = jdatetime.date(emrooz.year, emrooz.month, rooz).strftime("%Y-%m-%d")
            barchasb = taghvim.to_persian_digits(rooz) if rooz % 5 == 0 or rooz == 1 else ""
            sabadha.append((t, t, barchasb))
        return sabadha

    if bazeh == "sal":
        return [
            (f"{emrooz.year}-{mah:02d}-01", f"{emrooz.year}-{mah:02d}-31",
             taghvim.MONTH_NAMES[mah - 1])
            for mah in range(1, 13)
        ]

    avval = _avvalin_tarikh(karbar_id)
    sal_a, mah_a = int(avval[:4]), int(avval[5:7])

    hame = []
    sal, mah = sal_a, mah_a
    while (sal, mah) <= (emrooz.year, emrooz.month):
        hame.append((sal, mah))
        mah += 1
        if mah > 12:
            mah, sal = 1, sal + 1
    hame = hame[-24:]

    fasele = 1 if len(hame) <= 8 else (2 if len(hame) <= 16 else 3)
    akhar = len(hame) - 1

    sabadha = []
    for i, (sal, mah) in enumerate(hame):
        neshan = (akhar - i) % fasele == 0
        barchasb = taghvim.MONTH_NAMES[mah - 1] if neshan else ""
        if neshan and (mah == 1 or i == 0):
            barchasb += " " + taghvim.to_persian_digits(str(sal)[-2:])
        sabadha.append((f"{sal}-{mah:02d}-01", f"{sal}-{mah:02d}-31", barchasb))
    return sabadha


def _dadehaye_kham(karbar_id, az, ta):
    karha = bekhoon(
        "SELECT tarikh, COUNT(*) AS hame, SUM(anjam_shode) AS shode FROM karha "
        "WHERE karbar_id = ? AND tarikh BETWEEN ? AND ? GROUP BY tarikh",
        (karbar_id, az, ta),
    )
    halha = bekhoon(
        "SELECT tarikh, hal, khab FROM hal_rooz "
        "WHERE karbar_id = ? AND tarikh BETWEEN ? AND ?",
        (karbar_id, az, ta),
    )
    return (
        {r["tarikh"]: (r["hame"], r["shode"] or 0) for r in karha},
        {r["tarikh"]: (r["hal"], r["khab"]) for r in halha},
    )


def _miangin(adadha):
    adadha = [a for a in adadha if a is not None]
    if not adadha:
        return None
    return sum(adadha) / len(adadha)


def dade(karbar_id, bazeh="hafte"):
    if bazeh not in dict(BAZEHHA):
        bazeh = "hafte"

    sabadha = _sabadha(karbar_id, bazeh)
    kar_map, hal_map = _dadehaye_kham(karbar_id, sabadha[0][0], sabadha[-1][1])

    noghteha = []
    for az, ta, barchasb in sabadha:
        darsadha, halha, khabha = [], [], []
        for tarikh, (hame, shode) in kar_map.items():
            if az <= tarikh <= ta and hame:
                darsadha.append(shode / hame * 100)
        for tarikh, (hal, khab) in hal_map.items():
            if az <= tarikh <= ta:
                if hal:
                    halha.append(hal)
                if khab:
                    khabha.append(khab)

        noghteha.append({
            "barchasb": barchasb,
            "kar": round(_miangin(darsadha)) if darsadha else 0,
            "khali": not darsadha,
            "hal": round(_miangin(halha), 1) if halha else None,
            "khab": round(_miangin(khabha), 1) if khabha else None,
        })

    return _handese(noghteha, bazeh)


def _handese(noghteha, bazeh):
    n = len(noghteha)
    pahnaye_kar = PAHNA - CHAP - RAST
    bolandiye_kar = BOLANDI - BALA - PAEEN

    def y_az(darsad):
        return round(BALA + bolandiye_kar * (1 - darsad / 100), 1)

    gam = pahnaye_kar / n
    for i, noghte in enumerate(noghteha):
        markaz = PAHNA - RAST - (i + 0.5) * gam
        noghte["x"] = round(markaz, 1)
        noghte["y_kar"] = y_az(noghte["kar"])
        noghte["y_hal"] = y_az((noghte["hal"] - 1) / 9 * 100) if noghte["hal"] else None
        noghte["y_khab"] = y_az(min(noghte["khab"], 12) / 12 * 100) if noghte["khab"] else None

        arz = min(gam * 0.56, 34)
        noghte["mile_x"] = round(markaz - arz / 2, 1)
        noghte["mile_arz"] = round(arz, 1)
        noghte["mile_bolandi"] = round(BALA + bolandiye_kar - noghte["y_kar"], 1)

    khatha = {}
    for kelid, mahak in (("hal", "y_hal"), ("khab", "y_khab")):
        joft = [(p["x"], p[mahak]) for p in noghteha if p[mahak] is not None]
        khatha[kelid] = " ".join(
            f"{'M' if i == 0 else 'L'}{x} {y}" for i, (x, y) in enumerate(joft)
        )
        khatha[kelid + "_noghteha"] = joft

    sath = ""
    joft = [(p["x"], p["y_kar"]) for p in noghteha]
    if joft:
        payin = BALA + bolandiye_kar
        sath = (f"M{joft[0][0]} {payin} "
                + " ".join(f"L{x} {y}" for x, y in joft)
                + f" L{joft[-1][0]} {payin} Z")

    khatte_kar = " ".join(
        f"{'M' if i == 0 else 'L'}{x} {y}" for i, (x, y) in enumerate(joft)
    )

    khatoot = [
        {"y": y_az(d), "barchasb": taghvim.to_persian_digits(d)}
        for d in (0, 25, 50, 75, 100)
    ]

    hame_kar = [p["kar"] for p in noghteha if not p["khali"]]
    hame_hal = [p["hal"] for p in noghteha if p["hal"]]
    hame_khab = [p["khab"] for p in noghteha if p["khab"]]

    return {
        "bazeh": bazeh,
        "mileei": bazeh == "hafte",
        "noghteha": noghteha,
        "sath_kar": sath,
        "khatte_kar": khatte_kar,
        "khatte_hal": khatha["hal"],
        "khatte_khab": khatha["khab"],
        "noghtehaye_hal": khatha["hal_noghteha"],
        "noghtehaye_khab": khatha["khab_noghteha"],
        "khatoot": khatoot,
        "pahna": PAHNA,
        "bolandi": BOLANDI,
        "paye": BALA + (BOLANDI - BALA - PAEEN),
        "miangin": {
            "kar": round(_miangin(hame_kar)) if hame_kar else 0,
            "hal": round(_miangin(hame_hal), 1) if hame_hal else 0,
            "khab": round(_miangin(hame_khab), 1) if hame_khab else 0,
        },
        "khali": not (hame_kar or hame_hal or hame_khab),
    }