import database

class VizhegiDict(dict):
    def __missing__(self, key):
        return 0

PISHFARZ = {
    "tamarkoz": 1,
    "barname": 1,
    "hadaf": 1,
    "gharardad": 1,
    "xp": 1,
    "period": 0,
    "khabsaat": 0,
    "mali": 1,
    "darayi": 0,
    "payamak": 0,
    "monasebat": 0,
    "timer_zaher": 1,
    "timer_kahesh": 0,
    "period_saat": 480,
    "period_yadavari": 2,
    "period_alan": 0,
    "period_delgarmi": 1,
    "period_dard": 1,
    "period_akhlaq": 1,
}

BARCHASBHA = {
    "tamarkoz": ("تایمر تمرکز", "تایمر معکوس با قفل تمرکز و ثبت دقیقه ها"),
    "barname": ("برنامه هفتگی و یادآوری", "برنامه تکرارشونده هفته + یادآوری با تاریخ"),
    "hadaf": ("اهداف", "هدف های بزرگ با زیرهدف و مهلت"),
    "gharardad": ("قرارداد با خودم", "قول هفتگی و مرور آن آخر هفته"),
    "xp": ("سطح و امتیاز", "امتیاز گرفتن از تیک ها و بالا رفتن سطح"),
    "khabsaat": ("ساعت دقیق خواب", "ثبت از ساعت تا ساعت برای خواب شب و ظهر"),
    "period": ("پریود ترکر", "تب جدا برای ثبت دوره، علائم، پیش بینی و گزارش پزشک"),
    "mali": ("مدیریت مالی", "حساب‌ها، بودجه و گزارش مالی"),
    "darayi": ("دارایی‌ها (طلا و دلار)", "تب خرید، فروش جزئی و ارزش‌گذاری طلا و دلار؛ خاموش کردن سوابق را پاک نمی‌کند"),
    "payamak": ("پیامک بانکی", "ورود برداشت/واریز از پیامک بانک؛ دسته‌بندی دستی، بدون OTP و بدون حدس دسته"),
    "monasebat": ("مناسبت‌ها", "مناسبت سالانه — هر سال تکرار می‌شود؛ دلیل + روز/ماه و ساعت یادآوری دلخواه"),
}

def gereftan(karbar_id):
    natije = VizhegiDict(PISHFARZ)
    for r in database.bekhoon(
        "SELECT kelid, meghdar FROM vizhegiha WHERE karbar_id = ?", (karbar_id,)
    ):
        natije[r["kelid"]] = r["meghdar"]
    return natije

def taghir(karbar_id, kelid, meghdar):
    # اجازه برای همه کلیدهای شناخته‌شده + هر کلید period_*
    if kelid not in PISHFARZ and not kelid.startswith("period_"):
        if kelid not in ("timer_zaher","timer_kahesh","period_saat","period_yadavari","period_alan","period_delgarmi","period_dard","period_akhlaq"):
            return False
    # اعتبارسنجی بر اساس نوع کلید
    if kelid == "timer_zaher":
        try:
            n = int(meghdar)
        except Exception:
            return False
        if n < 1 or n > 6:
            return False
        meghdar_db = n
    elif kelid == "period_saat":
        try:
            n = int(meghdar)
        except Exception:
            return False
        if n < 0 or n >= 24*60:
            return False
        meghdar_db = n
    elif kelid == "period_yadavari":
        try:
            n = int(meghdar)
        except Exception:
            return False
        if n < 1 or n > 7:
            return False
        meghdar_db = n
    elif kelid.startswith("period_"):
        if kelid in ("period_saat","period_yadavari","period_alan"):
            try:
                meghdar_db = int(meghdar)
            except Exception:
                meghdar_db = 0
        else:
            meghdar_db = 1 if meghdar else 0
    else:
        meghdar_db = 1 if meghdar else 0
    database.benevis(
        "INSERT INTO vizhegiha (karbar_id, kelid, meghdar) VALUES (?, ?, ?)"
        " ON CONFLICT (karbar_id, kelid) DO UPDATE SET meghdar = excluded.meghdar",
        (karbar_id, kelid, meghdar_db),
    )
    return True
