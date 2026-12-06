import calendar_utils as taghvim
from database import bekhoon, benevis


HAL_ESTIKER = {
    1: "😫", 2: "😔", 3: "😕", 4: "😐", 5: "🙂",
    6: "😊", 7: "😄", 8: "😃", 9: "🤩", 10: "🥳",
}

EHSASHA = [
    "آرام", "شاد", "پرانرژی", "قدردان", "امیدوار", "بی حوصله",
    "مضطرب", "عصبی", "غمگین", "استرس", "خسته ذهنی", "تنها",
]

ALAEMHA = [
    "سردرد", "بدن درد", "خستگی", "سرگیجه", "تهوع", "بی اشتهایی",
    "پرخوری", "نفخ", "دل درد", "مشکل گوارش", "بی خوابی", "هیچ علامتی",
]

KEYFIATHAYE_KHAB = ["راحت", "منقطع", "بی خوابی"]

CHIP_TASVIR = {
    "آرام": "chip_aram.png", "شاد": "chip_shad.png", "پرانرژی": "chip_porenerzhi.png",
    "قدردان": "chip_ghadrdan.png", "امیدوار": "chip_omidvar.png", "بی حوصله": "chip_bihosele.png",
    "مضطرب": "chip_mozlarab.png", "عصبی": "chip_asabi.png", "غمگین": "chip_ghamgin.png",
    "استرس": "chip_esteres.png", "خسته ذهنی": "chip_khastezehni.png", "تنها": "chip_tanha.png",
    "سردرد": "chip_sardard.png", "بدن درد": "chip_badandard.png", "خستگی": "chip_khastegi.png",
    "سرگیجه": "chip_sargije.png", "تهوع": "chip_tahavo.png", "بی اشتهایی": "chip_bieshtehai.png",
    "پرخوری": "chip_porkhori.png", "نفخ": "chip_nafkh.png", "دل درد": "chip_deldard.png",
    "مشکل گوارش": "chip_govaresh.png", "بی خوابی": "chip_bikhabi.png", "هیچ علامتی": "chip_hichalamat.png",
    "راحت": "chip_khabrahat.png", "منقطع": "chip_khabmonghate.png",
}

KEYFIAT_TASVIR = {"راحت": "chip_khabrahat.png", "منقطع": "chip_khabmonghate.png", "بی خوابی": "chip_jighad.png"}

JARAYANHA = ["بدون خونریزی", "کم", "متوسط", "زیاد"]

LAKEBINI = ["نداشتم", "داشتم"]
RANGHAYE_KHOON = ["صورتی", "قرمز روشن", "قرمز تیره", "قهوه ای", "نارنجی"]
LAKHTEHA = ["نداشتم", "کوچک", "بزرگ"]
SHEDDAT_DARD = ["بدون درد", "خفیف", "متوسط", "شدید"]
MAHAL_DARD = ["زیر شکم", "کمر", "سر", "سینه", "پاها"]
ALAEM_GOVARESH = ["هیچ علامتی", "نفخ", "تهوع", "یبوست", "اسهال", "کم اشتهایی", "پرخوری", "میل به شیرینی"]
ALAEM_POOST = ["هیچ علامتی", "جوش", "خشکی پوست", "چربی پوست", "خارش", "کهیر", "لک", "پوسته پوسته شدن"]
ALAEM_MOO = ["هیچ علامتی", "ریزش مو", "خشکی مو", "چربی مو", "خارش کف سر"]
ALAEM_SINE = ["هیچ علامتی", "درد", "حساسیت", "ورم", "خارش یا قرمزی", "ترشح", "توده", "تغییر پوست یا شکل"]
TARASHAHAT = ["بدون ترشح", "آبکی", "چسبناک", "کشدار", "غلیظ", "بوی غیرمعمول", "خارش", "خشکی"]
MORAGHEBATHA = ["استراحت", "کیسه آب گرم", "حرکت ملایم", "مسکن خوردم"]

DARDHAYE_DORE = ["کرامپ", "کمردرد", "میگرن", "حساسیت سینه", "پف"]

DORE_DIGAR = ["جوش", "ریزش مو", "میل کم", "میل زیاد", "مسکن خوردم"]

DORE_TASVIR = {
    "کم": "dore_kam.png", "متوسط": "dore_motevaset.png", "زیاد": "dore_ziad.png",
    "کرامپ": "dore_keramp.png", "کمردرد": "dore_kamardard.png", "میگرن": "chip_sardard.png",
    "حساسیت سینه": "dore_sine.png", "پف": "dore_pof.png",
    "جوش": "dore_joosh.png", "ریزش مو": "dore_moo.png",
    "میل کم": "dore_meyl_kam.png", "میل زیاد": "dore_meyl_ziad.png", "مسکن خوردم": "dore_mosaken.png",
}

GOROHHAYE_MOJAZ = {
    "delkhah": [],
    "ehsas": EHSASHA,
    "alaem": ALAEMHA,
    "jarayan": JARAYANHA,
    "dard_dore": DARDHAYE_DORE,
    "dore_digar": DORE_DIGAR,
    "lakebini": LAKEBINI,
    "rang_khoon": RANGHAYE_KHOON,
    "rang_lakebini": RANGHAYE_KHOON,
    "lakhte": LAKHTEHA,
    "sheddat_dard": SHEDDAT_DARD,
    "mahal_dard": MAHAL_DARD,
    "govaresh": ALAEM_GOVARESH,
    "poost": ALAEM_POOST,
    "moo": ALAEM_MOO,
    "sine": ALAEM_SINE,
    "tarashoh": TARASHAHAT,
    "moraghebat": MORAGHEBATHA,
}

GOROHHAYE_TAKI = {
    "jarayan", "lakebini", "rang_khoon", "rang_lakebini", "lakhte", "sheddat_dard",
}

BARCHASBHAYE_HICH = {
    "alaem": "هیچ علامتی",
    "govaresh": "هیچ علامتی",
    "poost": "هیچ علامتی",
    "moo": "هیچ علامتی",
    "sine": "هیچ علامتی",
    "tarashoh": "بدون ترشح",
}

ONVAN_GOROHHA = {
    "delkhah": "علامت های دیگر من",
    "ehsas": "امروز چه احساسی داشتی؟",
    "alaem": "چه علائم جسمی داشتی؟",
    "jarayan": "میزان خونریزی چقدر بود؟",
    "lakebini": "لکه بینی داشتی؟",
    "rang_khoon": "رنگ خون چطور بود؟",
    "rang_lakebini": "رنگ لکه بینی چطور بود؟",
    "lakhte": "لخته خون دیدی؟",
    "sheddat_dard": "چقدر درد داشتی؟",
    "mahal_dard": "کجای بدنت درد داشت؟",
    "dard_dore": "چه دردهایی داشتی؟",
    "dore_digar": "سایر ثبت های دوره",
    "govaresh": "وضعیت گوارشت چطور بود؟",
    "poost": "چه علائم پوستی داشتی؟",
    "moo": "وضعیت مو و پوست سرت چطور بود؟",
    "sine": "چه علائمی در سینه داشتی؟",
    "tarashoh": "وضعیت ترشحات چطور بود؟",
    "moraghebat": "چه مراقبتی از خودت کردی؟",
}


HAL_MATN = {
    1: "خیلی خسته", 2: "بی حال", 3: "کسل", 4: "معمولی", 5: "خوب",
    6: "سرحال", 7: "پرانرژی", 8: "عالی", 9: "فوق العاده", 10: "بی نظیر",
}


def estiker(nomre):
    if not nomre:
        return "❔"
    return HAL_ESTIKER.get(nomre, "❔")


def tasvir(nomre):
    if not nomre or nomre not in HAL_ESTIKER:
        return ""
    return f"estiker/h{nomre}.png"


def matn(nomre):
    if not nomre:
        return "ثبت نشده"
    return HAL_MATN.get(nomre, "")


def gereftan(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    radif = bekhoon(
        "SELECT * FROM hal_rooz WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, tarikh),
        yeki=True,
    )
    if radif:
        return radif
    benevis(
        "INSERT INTO hal_rooz (karbar_id, tarikh) VALUES (?, ?)",
        (karbar_id, tarikh),
    )
    return bekhoon(
        "SELECT * FROM hal_rooz WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, tarikh),
        yeki=True,
    )


def sabt_hal(karbar_id, nomre, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    gereftan(karbar_id, tarikh)
    nomre = max(1, min(10, int(nomre)))
    benevis(
        "UPDATE hal_rooz SET hal = ? WHERE karbar_id = ? AND tarikh = ?",
        (nomre, karbar_id, tarikh),
    )
    return nomre


def sabt_khab(karbar_id, saat, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    gereftan(karbar_id, tarikh)
    try:
        saat = float(saat)
    except (TypeError, ValueError):
        return None
    if saat < 0 or saat > 24:
        return None
    saat = round(saat, 1)
    benevis(
        "UPDATE hal_rooz SET khab = ? WHERE karbar_id = ? AND tarikh = ?",
        (saat, karbar_id, tarikh),
    )
    return saat


def saat_pak_sade(matn):
    matn = str(matn or "").strip()
    if not matn:
        return ""
    tabdil = str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")
    matn = matn.translate(tabdil).replace(".", ":").replace("/", ":").replace("،", ":")
    if ":" not in matn:
        matn = matn + ":00"
    tike = matn.split(":")
    if len(tike) != 2 or not tike[0].isdigit() or not tike[1].isdigit():
        return None
    saat, daghighe = int(tike[0]), int(tike[1])
    if saat > 23 or daghighe > 59:
        return None
    return f"{saat:02d}:{daghighe:02d}"


def sabt_khab_zohr(karbar_id, saat, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    gereftan(karbar_id, tarikh)
    if saat == "" or saat is None:
        benevis(
            "UPDATE hal_rooz SET khab_zohr = NULL WHERE karbar_id = ? AND tarikh = ?",
            (karbar_id, tarikh),
        )
        return 0
    try:
        saat = float(saat)
    except (TypeError, ValueError):
        return None
    if saat < 0 or saat > 12:
        return None
    saat = round(saat, 1)
    benevis(
        "UPDATE hal_rooz SET khab_zohr = ? WHERE karbar_id = ? AND tarikh = ?",
        (saat, karbar_id, tarikh),
    )
    return saat


def sabt_saat_khab(karbar_id, sotoon, meghdar, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    if sotoon not in ("khab_az", "khab_ta", "zohr_az", "zohr_ta"):
        return None
    pak = saat_pak_sade(meghdar)
    if pak is None:
        return None
    gereftan(karbar_id, tarikh)
    benevis(
        f"UPDATE hal_rooz SET {sotoon} = ? WHERE karbar_id = ? AND tarikh = ?",
        (pak, karbar_id, tarikh),
    )
    return pak


def sabt_khab_keyfiat(karbar_id, keyfiat, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    if keyfiat not in KEYFIATHAYE_KHAB and keyfiat != "":
        return False
    gereftan(karbar_id, tarikh)
    benevis(
        "UPDATE hal_rooz SET khab_keyfiat = ? WHERE karbar_id = ? AND tarikh = ?",
        (keyfiat, karbar_id, tarikh),
    )
    return True


def sabt_ab(karbar_id, meghdar, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    gereftan(karbar_id, tarikh)
    try:
        meghdar = int(meghdar)
    except (TypeError, ValueError):
        return None
    if meghdar < 0 or meghdar > 30:
        return None
    benevis(
        "UPDATE hal_rooz SET ab = ? WHERE karbar_id = ? AND tarikh = ?",
        (meghdar, karbar_id, tarikh),
    )
    return meghdar


def barchasb_tik(karbar_id, goroh, barchasb, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    if not barchasb_mojaz(karbar_id, goroh, barchasb):
        return None
    ghabli = bekhoon(
        "SELECT id FROM hal_barchasbha WHERE karbar_id = ? AND tarikh = ?"
        " AND goroh = ? AND barchasb = ?",
        (karbar_id, tarikh, goroh, barchasb), yeki=True,
    )
    if ghabli:
        benevis("DELETE FROM hal_barchasbha WHERE id = ?", (ghabli["id"],))
        return False
    if goroh in GOROHHAYE_TAKI:
        benevis(
            "DELETE FROM hal_barchasbha WHERE karbar_id = ? AND tarikh = ? AND goroh = ?",
            (karbar_id, tarikh, goroh),
        )
    hich = BARCHASBHAYE_HICH.get(goroh)
    if hich:
        if barchasb == hich:
            benevis(
                "DELETE FROM hal_barchasbha WHERE karbar_id = ? AND tarikh = ? AND goroh = ?",
                (karbar_id, tarikh, goroh),
            )
        else:
            benevis(
                "DELETE FROM hal_barchasbha WHERE karbar_id = ? AND tarikh = ? AND goroh = ? AND barchasb = ?",
                (karbar_id, tarikh, goroh, hich),
            )
    benevis(
        "INSERT INTO hal_barchasbha (karbar_id, tarikh, goroh, barchasb)"
        " VALUES (?, ?, ?, ?)",
        (karbar_id, tarikh, goroh, barchasb),
    )
    return True


def barchasbhaye_rooz(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    radifha = bekhoon(
        "SELECT goroh, barchasb FROM hal_barchasbha"
        " WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, tarikh),
    )
    natije = {g: set() for g in GOROHHAYE_MOJAZ}
    for r in radifha:
        if r["goroh"] in natije:
            natije[r["goroh"]].add(r["barchasb"])
    return natije


def sabt_matnha(karbar_id, che_adami="", zehn_dargir="", tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    gereftan(karbar_id, tarikh)
    benevis(
        "UPDATE hal_rooz SET che_adami = ?, zehn_dargir = ? "
        "WHERE karbar_id = ? AND tarikh = ?",
        (che_adami.strip(), zehn_dargir.strip(), karbar_id, tarikh),
    )


def tamam_kardan(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    gereftan(karbar_id, tarikh)
    benevis(
        "UPDATE hal_rooz SET tamam_shode = 1 - tamam_shode "
        "WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, tarikh),
    )
    radif = gereftan(karbar_id, tarikh)
    return bool(radif["tamam_shode"])


def hafte(karbar_id, roozha=None):
    roozha = roozha or taghvim.week_dates()
    natije = []
    for rooz_obj in roozha:
        tarikh = rooz_obj.strftime("%Y-%m-%d")
        radif = bekhoon(
            "SELECT * FROM hal_rooz WHERE karbar_id = ? AND tarikh = ?",
            (karbar_id, tarikh),
            yeki=True,
        )
        natije.append({
            "tarikh": tarikh,
            "barchasb": taghvim.WEEKDAY_SHORT[taghvim.weekday_index(rooz_obj)],
            "hal": radif["hal"] if radif else None,
            "khab": radif["khab"] if radif else None,
        })
    return natije


def miangin(karbar_id, roozha=None):
    roozha = roozha or taghvim.week_dates()
    tarikhha = [r.strftime("%Y-%m-%d") for r in roozha]
    jaha = ",".join("?" * len(tarikhha))
    radif = bekhoon(
        f"SELECT AVG(hal) AS hal, AVG(khab) AS khab FROM hal_rooz "
        f"WHERE karbar_id = ? AND tarikh IN ({jaha})",
        (karbar_id, *tarikhha),
        yeki=True,
    )
    return {
        "hal": round(radif["hal"], 1) if radif["hal"] else 0,
        "khab": round(radif["khab"], 1) if radif["khab"] else 0,
    }


def alaem_delkhah(karbar_id):
    return bekhoon(
        "SELECT id, esm FROM period_alaem_delkhah WHERE karbar_id = ? ORDER BY id",
        (karbar_id,),
    )


def sakhtan_alamat_delkhah(karbar_id, esm):
    if not isinstance(esm, str):
        return None
    esm = " ".join(esm.split())
    if not esm or len(esm) > 60:
        return None
    ghabli = bekhoon(
        "SELECT id FROM period_alaem_delkhah WHERE karbar_id = ? AND esm = ?",
        (karbar_id, esm), yeki=True,
    )
    if not ghabli and len(alaem_delkhah(karbar_id)) >= 100:
        return None
    benevis(
        "INSERT OR IGNORE INTO period_alaem_delkhah (karbar_id, esm) VALUES (?, ?)",
        (karbar_id, esm),
    )
    return esm


def barchasb_mojaz(karbar_id, goroh, barchasb):
    if not isinstance(goroh, str) or not isinstance(barchasb, str):
        return False
    if goroh == "delkhah":
        return bool(bekhoon(
            "SELECT id FROM period_alaem_delkhah WHERE karbar_id = ? AND esm = ?",
            (karbar_id, barchasb), yeki=True,
        ))
    return goroh in GOROHHAYE_MOJAZ and barchasb in GOROHHAYE_MOJAZ[goroh]


def yaddasht_period(karbar_id, tarikh=None):
    tarikh = tarikh or taghvim.today_string()
    r = bekhoon(
        "SELECT matn FROM period_yaddasht WHERE karbar_id = ? AND tarikh = ?",
        (karbar_id, tarikh), yeki=True,
    )
    return r["matn"] if r else ""


def sabt_yaddasht_period(karbar_id, matn, tarikh=None):
    if not isinstance(matn, str) or len(matn) > 2000:
        return False
    tarikh = tarikh or taghvim.today_string()
    benevis(
        "INSERT INTO period_yaddasht (karbar_id, tarikh, matn) VALUES (?, ?, ?) "
        "ON CONFLICT(karbar_id, tarikh) DO UPDATE SET matn = excluded.matn",
        (karbar_id, tarikh, matn),
    )
    return True
