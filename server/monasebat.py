import database
import calendar_utils as taghvim

def sakhtan(karbar_id, onvan, rooz, mah, saat=""):
    onvan = (onvan or "").strip()
    if not onvan:
        raise ValueError("دلیل مناسبت خالی است")
    rooz = int(rooz)
    mah = int(mah)
    if rooz < 1 or rooz > 31:
        raise ValueError("روز باید ۱ تا ۳۱ باشد")
    if mah < 1 or mah > 12:
        raise ValueError("ماه باید ۱ تا ۱۲ باشد")
    # validate day for month (simple, max 31 for 1-6, 30 for 7-11, 29/30 for 12)
    max_day = 31 if mah <= 6 else 30 if mah <= 11 else 30
    # for esfand allow 29/30, we allow up to 30, leap handled separately
    if rooz > max_day and not (mah == 12 and rooz == 30):
        # allow 30 for esfand, but check leap later
        pass
    saat = (saat or "").strip()
    if saat:
        # normalize Persian digits
        for i, c in enumerate("۰۱۲۳۴۵۶۷۸۹"):
            saat = saat.replace(c, str(i))
        for i, c in enumerate("٠١٢٣٤٥٦٧٨٩"):
            saat = saat.replace(c, str(i))
        saat = saat.replace("：", ":").replace(".", ":").replace("/", ":")
        parts = saat.split(":")
        try:
            h = int(parts[0]); m = int(parts[1]) if len(parts) > 1 else 0
        except:
            raise ValueError("ساعت باید مثل 14:30 باشد")
        if h < 0 or h > 23 or m < 0 or m > 59:
            raise ValueError("ساعت نامعتبر است")
        saat = f"{h:02d}:{m:02d}"
    else:
        saat = ""
    return database.benevis(
        "INSERT INTO monasebat (karbar_id, onvan, rooz, mah, saat) VALUES (?, ?, ?, ?, ?)",
        (karbar_id, onvan, rooz, mah, saat),
    )

def ba_id(mon_id):
    return database.bekhoon("SELECT * FROM monasebat WHERE id=?", (mon_id,), yeki=True)

def hazf(mon_id):
    database.benevis("DELETE FROM monasebat WHERE id=?", (mon_id,))

def virayesh(mon_id, onvan, rooz, mah, saat=""):
    onvan = (onvan or "").strip()
    if not onvan:
        raise ValueError("دلیل خالی است")
    rooz = int(rooz); mah = int(mah)
    if rooz < 1 or rooz > 31 or mah < 1 or mah > 12:
        raise ValueError("روز/ماه نامعتبر")
    saat = (saat or "").strip()
    if saat:
        for i, c in enumerate("۰۱۲۳۴۵۶۷۸۹"):
            saat = saat.replace(c, str(i))
        saat = saat.replace("：", ":")
        parts = saat.split(":")
        try:
            h = int(parts[0]); m = int(parts[1]) if len(parts) > 1 else 0
        except:
            raise ValueError("ساعت نامعتبر")
        if h < 0 or h > 23 or m < 0 or m > 59:
            raise ValueError("ساعت نامعتبر")
        saat = f"{h:02d}:{m:02d}"
    else:
        saat = ""
    database.benevis("UPDATE monasebat SET onvan=?, rooz=?, mah=?, saat=? WHERE id=?", (onvan, rooz, mah, saat, mon_id))

def hame(karbar_id):
    radifha = database.bekhoon("SELECT * FROM monasebat WHERE karbar_id=? ORDER BY mah, rooz, id", (karbar_id,))
    # enrich with next occurrence info
    out = []
    today_j = taghvim.today()
    # today_j is date object? taghvim.today() returns date
    try:
        today_str = taghvim.today_string()  # "1405-05-20"
        ty, tm, td = map(int, today_str.split("-"))
    except:
        ty, tm, td = 1404, 1, 1
    for r in radifha:
        # days until next anniversary (jalali)
        mande = None
        try:
            # if month/day >= today month/day, this year else next year
            if (r["mah"] > tm) or (r["mah"] == tm and r["rooz"] >= td):
                next_y = ty
            else:
                next_y = ty + 1
            # approximate days: use taghvim diff - create target date string
            target_str = f"{next_y:04d}-{int(r['mah']):02d}-{int(r['rooz']):02d}"
            # validate date exists (e.g., 12-30 in non-leap)
            try:
                target = taghvim.parse(target_str)
                today_d = taghvim.parse(today_str)
                delta = (target - today_d).days
                mande = delta
            except:
                # if 30 esfand in non-leap, treat as 29
                if r["mah"] == 12 and r["rooz"] == 30:
                    try:
                        target_str2 = f"{next_y:04d}-12-29"
                        target = taghvim.parse(target_str2)
                        delta = (target - taghvim.parse(today_str)).days
                        mande = delta
                    except:
                        mande = None
                else:
                    mande = None
        except:
            mande = None
        # format short
        tarikh_matn = f"{int(r['rooz']):02d}/{int(r['mah']):02d}"
        if r["saat"]:
            tarikh_matn += f" ساعت {r['saat']}"
        out.append({"radif": r, "mande": mande, "tarikh_matn": tarikh_matn, "next_y": next_y if 'next_y' in locals() else None})
    # sort by mande (nearest first)
    try:
        out.sort(key=lambda x: (x["mande"] if x["mande"] is not None else 9999))
    except:
        pass
    return out

def rooz_mande_for(radif):
    # helper for notification
    for e in hame(radif["karbar_id"]):
        if e["radif"]["id"] == radif["id"]:
            return e["mande"]
    return None
