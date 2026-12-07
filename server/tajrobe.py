import database


XP_KAR_MOHEM = 20
XP_KAR_ADI = 10
XP_TIK_ADAT = 5
XP_ZIRHADAF = 15

SATHHA = [
    (1, "جوانه", "🌱", 0),
    (2, "قدم‌زن", "🚶", 100),
    (3, "پیگیر", "🏃", 300),
    (4, "باثبات", "🧗", 600),
    (5, "حرفه‌ای", "⚡", 1000),
    (6, "آهنین", "🛡", 1500),
    (7, "استاد عادت‌ها", "🏆", 2200),
    (8, "افسانه", "🌟", 3000),
]


def jam_xp(karbar_id):
    karha = database.bekhoon(
        "SELECT SUM(CASE WHEN mohem = 1 THEN ? ELSE ? END) AS j"
        " FROM karha WHERE karbar_id = ? AND anjam_shode = 1",
        (XP_KAR_MOHEM, XP_KAR_ADI, karbar_id), yeki=True,
    )["j"] or 0

    tikha = database.bekhoon(
        "SELECT COUNT(*) AS n FROM adat_tikha t"
        " JOIN adatha a ON a.id = t.adat_id WHERE a.karbar_id = ?",
        (karbar_id,), yeki=True,
    )["n"] * XP_TIK_ADAT

    zirha = database.bekhoon(
        "SELECT COUNT(*) AS n FROM zirhadafha z"
        " JOIN hadafha h ON h.id = z.hadaf_id"
        " WHERE h.karbar_id = ? AND z.anjam_shode = 1",
        (karbar_id,), yeki=True,
    )["n"] * XP_ZIRHADAF

    return karha + tikha + zirha


def sath_az_xp(xp):
    alan = SATHHA[0]
    badi = None
    for s in SATHHA:
        if xp >= s[3]:
            alan = s
        else:
            badi = s
            break

    if badi:
        bazeh = badi[3] - alan[3]
        darsad = round((xp - alan[3]) * 100 / bazeh)
        mande = badi[3] - xp
    else:
        darsad = 100
        mande = 0

    return {
        "shomare": alan[0],
        "esm": alan[1],
        "emoji": alan[2],
        "darsad": darsad,
        "mande": mande,
        "badi_esm": badi[1] if badi else None,
    }


def kholase(karbar_id):
    xp = jam_xp(karbar_id)
    natije = sath_az_xp(xp)
    natije["xp"] = xp
    return natije