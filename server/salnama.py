import calendar_utils as taghvim
import database


def _sath(tedad):
    if tedad <= 0:
        return 0
    if tedad <= 2:
        return 1
    if tedad <= 4:
        return 2
    if tedad <= 7:
        return 3
    return 4


def _faliat_sal(karbar_id, sal):
    aval = f"{sal:04d}-01-01"
    akhar = f"{sal:04d}-12-31"

    faliat = {}

    radifha = database.bekhoon(
        "SELECT tarikh, COUNT(*) AS hame, SUM(anjam_shode) AS shode "
        "FROM karha WHERE karbar_id = ? AND tarikh BETWEEN ? AND ? "
        "GROUP BY tarikh",
        (karbar_id, aval, akhar),
    )
    for r in radifha:
        faliat[r["tarikh"]] = {"hame": r["hame"], "shode": r["shode"] or 0, "tik": 0, "hal": 0}

    radifha = database.bekhoon(
        "SELECT t.tarikh, COUNT(*) AS tik FROM adat_tikha t "
        "JOIN adatha a ON a.id = t.adat_id "
        "WHERE a.karbar_id = ? AND t.tarikh BETWEEN ? AND ? "
        "GROUP BY t.tarikh",
        (karbar_id, aval, akhar),
    )
    for r in radifha:
        if r["tarikh"] not in faliat:
            faliat[r["tarikh"]] = {"hame": 0, "shode": 0, "tik": 0, "hal": 0}
        faliat[r["tarikh"]]["tik"] = r["tik"]

    radifha = database.bekhoon(
        "SELECT tarikh FROM hal_rooz "
        "WHERE karbar_id = ? AND tarikh BETWEEN ? AND ? AND hal IS NOT NULL",
        (karbar_id, aval, akhar),
    )
    for r in radifha:
        if r["tarikh"] not in faliat:
            faliat[r["tarikh"]] = {"hame": 0, "shode": 0, "tik": 0, "hal": 0}
        faliat[r["tarikh"]]["hal"] = 1

    return faliat


def naghshe(karbar_id, sal):
    emrooz = taghvim.today_string()
    faliat = _faliat_sal(karbar_id, sal)

    hafteha = []
    barchasbha = []
    hafte = []
    mah_ghabli = 0

    aval_sal = f"{sal:04d}-01-01"
    jaye_aval = taghvim.weekday_index(taghvim.parse(aval_sal))
    for _ in range(jaye_aval):
        hafte.append(None)

    roozhaye_faal = 0
    shode_kar = 0
    tik_adat = 0
    faal_dar_mah = [0] * 12

    for mah in range(1, 13):
        tedad_rooz = taghvim.days_in_month(sal, mah)
        for rooz in range(1, tedad_rooz + 1):
            tarikh = f"{sal:04d}-{mah:02d}-{rooz:02d}"
            f = faliat.get(tarikh)

            emtiyaz = 0
            if f:
                emtiyaz = f["shode"] + f["tik"] + f["hal"]
                shode_kar += f["shode"]
                tik_adat += f["tik"]

            sath = _sath(emtiyaz)
            if sath > 0:
                roozhaye_faal += 1
                faal_dar_mah[mah - 1] += 1

            hafte.append({
                "tarikh": tarikh,
                "rooz": rooz,
                "mah": mah,
                "sath": sath,
                "emtiyaz": emtiyaz,
                "emrooz": tarikh == emrooz,
                "matn": taghvim.format_short(taghvim.parse(tarikh)),
            })

            if len(hafte) == 7:
                mah_e_hafte = next((kh["mah"] for kh in hafte if kh), 0)
                if mah_e_hafte != mah_ghabli:
                    barchasbha.append(taghvim.MONTH_NAMES[mah_e_hafte - 1])
                    mah_ghabli = mah_e_hafte
                else:
                    barchasbha.append("")
                hafteha.append(hafte)
                hafte = []

    if hafte:
        while len(hafte) < 7:
            hafte.append(None)
        mah_e_hafte = next((kh["mah"] for kh in hafte if kh), 0)
        if mah_e_hafte != mah_ghabli:
            barchasbha.append(taghvim.MONTH_NAMES[mah_e_hafte - 1])
        else:
            barchasbha.append("")
        hafteha.append(hafte)

    behtarin = max(range(12), key=lambda i: faal_dar_mah[i])
    behtarin_mah = taghvim.MONTH_NAMES[behtarin] if faal_dar_mah[behtarin] > 0 else "—"

    sal_emrooz = int(emrooz[:4])

    return {
        "sal": sal,
        "hafteha": hafteha,
        "barchasbha": barchasbha,
        "insal": sal == sal_emrooz,
        "ghabli": sal - 1,
        "badi": sal + 1,
        "amar": {
            "roozhaye_faal": roozhaye_faal,
            "shode_kar": shode_kar,
            "tik_adat": tik_adat,
            "behtarin_mah": behtarin_mah,
        },
    }