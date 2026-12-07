import calendar_utils as taghvim
import database


ROOZHAYE_TAHLIL = 30
HADEAGHAL_GOROOH = 3


def fa(adad):
    return taghvim.to_persian_digits(adad)


def tarikhhaye_akhir(tedad=ROOZHAYE_TAHLIL):
    emrooz = taghvim.today()
    natije = []
    for aghab in range(tedad):
        rooz = emrooz - taghvim.jdatetime.timedelta(days=aghab)
        natije.append(rooz.strftime("%Y-%m-%d"))
    return natije


def amar_karha(karbar_id, tarikhha):
    ja = ",".join("?" * len(tarikhha))
    radifha = database.bekhoon(
        f"SELECT tarikh, COUNT(*) AS hame, SUM(anjam_shode) AS shode"
        f" FROM karha WHERE karbar_id = ? AND tarikh IN ({ja}) GROUP BY tarikh",
        (karbar_id, *tarikhha),
    )
    natije = {}
    for r in radifha:
        natije[r["tarikh"]] = round(r["shode"] * 100 / r["hame"]) if r["hame"] else 0
    return natije


def amar_hal(karbar_id, tarikhha):
    ja = ",".join("?" * len(tarikhha))
    radifha = database.bekhoon(
        f"SELECT tarikh, hal, khab FROM hal_rooz"
        f" WHERE karbar_id = ? AND tarikh IN ({ja})",
        (karbar_id, *tarikhha),
    )
    return {r["tarikh"]: {"hal": r["hal"], "khab": r["khab"]} for r in radifha}


def miangin(adadha):
    return sum(adadha) / len(adadha) if adadha else 0


def binesh_khab_va_kar(darsadha, halha):
    kam, ziad = [], []
    for tarikh, darsad in darsadha.items():
        h = halha.get(tarikh)
        if not h or h["khab"] is None:
            continue
        (ziad if h["khab"] >= 7 else kam).append(darsad)
    if len(kam) < HADEAGHAL_GOROOH or len(ziad) < HADEAGHAL_GOROOH:
        return None
    fargh = round(miangin(ziad) - miangin(kam))
    if fargh >= 10:
        return ("😴", f"روزهایی که ۷ ساعت یا بیشتر می‌خوابی، به‌طور میانگین {fa(fargh)}٪ از کارهایت بیشتر پیش می‌روی. خواب، سوخت لیست توست.")
    if fargh <= -10:
        return ("🌙", f"جالب است: روزهای کم‌خواب‌تر تیک بیشتری زده‌ای — اما این معمولاً پایدار نمی‌ماند؛ حواست به سوختت باشد.")
    return None


def binesh_behtarin_rooz(darsadha):
    goroohha = {}
    for tarikh, darsad in darsadha.items():
        try:
            rooz = taghvim.weekday_index(taghvim.parse(tarikh))
        except Exception:
            continue
        goroohha.setdefault(rooz, []).append(darsad)
    goroohha = {r: d for r, d in goroohha.items() if len(d) >= 2}
    if len(goroohha) < 3:
        return None
    behtarin = max(goroohha, key=lambda r: miangin(goroohha[r]))
    mizan = round(miangin(goroohha[behtarin]))
    if mizan < 40:
        return None
    esm = taghvim.WEEKDAY_NAMES[behtarin]
    return ("📈", f"{esm}‌ها بهترین روزهای تو هستند — به‌طور میانگین {fa(mizan)}٪ از کارهایت را پیش می‌بری.")


def binesh_adat_va_hal(karbar_id, tarikhha, halha):
    adatha = database.bekhoon(
        "SELECT id, esm FROM adatha WHERE karbar_id = ? AND faal = 1", (karbar_id,)
    )
    roozhaye_hal = {t for t, h in halha.items() if h["hal"] is not None}
    behtarin = None
    for a in adatha:
        ja = ",".join("?" * len(tarikhha))
        tikha = database.bekhoon(
            f"SELECT tarikh FROM adat_tikha WHERE adat_id = ? AND tarikh IN ({ja})",
            (a["id"], *tarikhha),
        )
        tik_shode = {r["tarikh"] for r in tikha}
        ba_tik = [halha[t]["hal"] for t in roozhaye_hal if t in tik_shode]
        bi_tik = [halha[t]["hal"] for t in roozhaye_hal if t not in tik_shode]
        if len(ba_tik) < HADEAGHAL_GOROOH or len(bi_tik) < HADEAGHAL_GOROOH:
            continue
        fargh = miangin(ba_tik) - miangin(bi_tik)
        if fargh >= 1 and (behtarin is None or fargh > behtarin[1]):
            behtarin = (a["esm"], fargh)
    if not behtarin:
        return None
    return ("💚", f"روزهایی که «{behtarin[0]}» را تیک می‌زنی، حالِ ثبت‌شده‌ات به‌طور میانگین {fa(round(behtarin[1], 1))} نمره بالاتر است. این عادت روی روحیه‌ات اثر واقعی دارد.")


def binesh_khab_va_hal(halha):
    kam, ziad = [], []
    for h in halha.values():
        if h["hal"] is None or h["khab"] is None:
            continue
        (ziad if h["khab"] >= 7 else kam).append(h["hal"])
    if len(kam) < HADEAGHAL_GOROOH or len(ziad) < HADEAGHAL_GOROOH:
        return None
    fargh = miangin(ziad) - miangin(kam)
    if fargh < 1:
        return None
    return ("🛌", f"با خواب ۷ ساعت به بالا، حالِ روزت به‌طور میانگین {fa(round(fargh, 1))} نمره بهتر ثبت شده. بدنت دارد چیزی می‌گوید.")


def binesh_zanjire(karbar_id):
    import adat as adat_mod
    behtarin = None
    for a in adat_mod.hame(karbar_id):
        z = adat_mod.streak(a["id"])
        if z >= 3 and (behtarin is None or z > behtarin[1]):
            behtarin = (a["esm"], z)
    if not behtarin:
        return None
    return ("🔥", f"«{behtarin[0]}» پایدارترین عادت این روزهای توست — {fa(behtarin[1])} روز پشت‌سرهم. زنجیره را نگه دار.")


def binesh_hafte(karbar_id):
    emrooz = taghvim.today()
    shoroo_hafte = taghvim.week_start()
    gozashte = (emrooz - shoroo_hafte).days + 1

    in_hafte, hafte_ghabl = [], []
    for aghab in range(gozashte):
        rooz = emrooz - taghvim.jdatetime.timedelta(days=aghab)
        rooz_ghabl = rooz - taghvim.jdatetime.timedelta(days=7)
        in_hafte.append(rooz.strftime("%Y-%m-%d"))
        hafte_ghabl.append(rooz_ghabl.strftime("%Y-%m-%d"))

    def shomaresh(tarikhha):
        ja = ",".join("?" * len(tarikhha))
        radif = database.bekhoon(
            f"SELECT COUNT(*) AS n FROM karha WHERE karbar_id = ?"
            f" AND anjam_shode = 1 AND tarikh IN ({ja})",
            (karbar_id, *tarikhha), yeki=True,
        )
        return radif["n"]

    alan = shomaresh(in_hafte)
    ghabl = shomaresh(hafte_ghabl)
    if ghabl == 0 and alan == 0:
        return None
    if alan > ghabl:
        return ("🏁", f"تا همین‌جای هفته، {fa(alan - ghabl)} تیک از هفته پیشِ خودت جلوتری. رقیبت فقط خودتی — و داری می‌بری.")
    if alan == ghabl and alan > 0:
        return ("🏁", "دقیقاً پابه‌پای هفته پیشِ خودت پیش می‌روی. یک تیک دیگر بزنی، رکورد می‌شکند.")
    return None


def hame(karbar_id):
    import rooz_azad
    kenar = set(rooz_azad.hame(karbar_id))
    tarikhha = [t for t in tarikhhaye_akhir() if t not in kenar]
    darsadha = amar_karha(karbar_id, tarikhha)
    halha = amar_hal(karbar_id, tarikhha)

    nomzadha = [
        binesh_hafte(karbar_id),
        binesh_khab_va_kar(darsadha, halha),
        binesh_adat_va_hal(karbar_id, tarikhha, halha),
        binesh_behtarin_rooz(darsadha),
        binesh_khab_va_hal(halha),
        binesh_zanjire(karbar_id),
    ]
    natije = [n for n in nomzadha if n]

    if not natije:
        return [("🌱", "هنوز داده کافی جمع نشده. چند روز که کارها، حال و خوابت را ثبت کنی، اینجا تحلیل‌های شخصیِ خودت ظاهر می‌شوند — بدون قضاوت، فقط واقعیت.")]
    return natije[:4]