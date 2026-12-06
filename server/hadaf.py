from datetime import datetime

import calendar_utils as taghvim
import database


def alan():
    return datetime.now().isoformat(timespec="seconds")


def rooz_mande(mohlat):
    if not mohlat:
        return None
    emrooz = taghvim.parse(taghvim.today_string())
    try:
        rooz = taghvim.parse(mohlat)
    except Exception:
        return None
    return (rooz - emrooz).days


def sakhtan(karbar_id, onvan, mohlat=""):
    return database.benevis(
        "INSERT INTO hadafha (karbar_id, onvan, mohlat, tarikh_sakht) VALUES (?, ?, ?, ?)",
        (karbar_id, onvan.strip(), mohlat, alan()),
    )


def ba_id(hadaf_id):
    return database.bekhoon("SELECT * FROM hadafha WHERE id = ?", (hadaf_id,), yeki=True)


def hazf(hadaf_id):
    database.benevis("DELETE FROM hadafha WHERE id = ?", (hadaf_id,))


def arshiv(hadaf_id):
    database.benevis("UPDATE hadafha SET arshiv = 1 - arshiv WHERE id = ?", (hadaf_id,))
    radif = ba_id(hadaf_id)
    return bool(radif["arshiv"]) if radif else False


def zir_sakhtan(hadaf_id, onvan, parent_id=None):
    onvan = (onvan or "").strip()
    if not onvan:
        return None
    # اعتبارسنجی والد: باید متعلق به همین هدف باشد
    if parent_id is not None:
        try:
            parent_id = int(parent_id)
        except Exception:
            parent_id = None
        if parent_id is not None:
            parent = zir_ba_id(parent_id)
            if not parent or int(parent["hadaf_id"]) != int(hadaf_id):
                parent_id = None
    return database.benevis(
        "INSERT INTO zirhadafha (hadaf_id, parent_id, onvan) VALUES (?, ?, ?)",
        (hadaf_id, parent_id, onvan),
    )


def zir_ba_id(zir_id):
    return database.bekhoon("SELECT * FROM zirhadafha WHERE id = ?", (zir_id,), yeki=True)


def zir_tik(zir_id):
    database.benevis(
        "UPDATE zirhadafha SET anjam_shode = 1 - anjam_shode WHERE id = ?", (zir_id,)
    )
    radif = zir_ba_id(zir_id)
    if not radif:
        return False
    zade = bool(radif["anjam_shode"])
    # --- auto-parent: وقتی همه فرزندان تیک خورد، والد خودکار تیک بخورد (مثل اسپاتیفای) ---
    try:
        current = radif
        seen = set()
        for _ in range(20):  # جلوگیری از حلقه بی‌نهایت
            pid = current.get("parent_id") if isinstance(current, dict) and "parent_id" in current else None
            # سازگار با Row قدیمی که parent_id ندارد
            if pid is None:
                # تلاش برای خواندن ستون اگر dict نبود
                try:
                    pid = current["parent_id"] if "parent_id" in current else None
                except Exception:
                    pid = None
            if pid is None or pid in seen:
                break
            seen.add(pid)
            children = database.bekhoon("SELECT anjam_shode FROM zirhadafha WHERE parent_id = ?", (pid,))
            if not children:
                break
            all_done = all(c["anjam_shode"] for c in children)
            parent = zir_ba_id(pid)
            if not parent:
                break
            parent_done = bool(parent["anjam_shode"])
            if all_done != parent_done:
                database.benevis("UPDATE zirhadafha SET anjam_shode = ? WHERE id = ?", (1 if all_done else 0, pid))
                current = zir_ba_id(pid)
            else:
                break
    except Exception:
        pass
    return zade

def zir_vaziat_bulk(zir_ids):
    """برای API: وضعیت چند zir را برگرداند (برای آپدیت والدها در فرانت)"""
    if not zir_ids:
        return {}
    placeholders = ",".join("?" for _ in zir_ids)
    rows = database.bekhoon(f"SELECT id, anjam_shode FROM zirhadafha WHERE id IN ({placeholders})", tuple(zir_ids))
    return {r["id"]: bool(r["anjam_shode"]) for r in rows}


def zir_hazf(zir_id):
    database.benevis("DELETE FROM zirhadafha WHERE id = ?", (zir_id,))


def amar_hadaf(hadaf_id):
    radif = database.bekhoon(
        "SELECT COUNT(*) AS hame, SUM(anjam_shode) AS shode FROM zirhadafha WHERE hadaf_id = ?",
        (hadaf_id,),
        yeki=True,
    )
    hame = radif["hame"] or 0
    shode = radif["shode"] or 0
    return {
        "hame": hame,
        "shode": shode,
        "darsad": round(shode / hame * 100) if hame else 0,
    }


def hame(karbar_id, arshiv_ham=False):
    if arshiv_ham:
        radifha = database.bekhoon(
            "SELECT * FROM hadafha WHERE karbar_id = ? AND arshiv = 1 "
            "ORDER BY tartib, id DESC",
            (karbar_id,),
        )
    else:
        radifha = database.bekhoon(
            "SELECT * FROM hadafha WHERE karbar_id = ? AND arshiv = 0 "
            "ORDER BY tartib, id DESC",
            (karbar_id,),
        )

    natije = []
    for h in radifha:
        flat = database.bekhoon(
            "SELECT * FROM zirhadafha WHERE hadaf_id = ? ORDER BY tartib, id",
            (h["id"],),
        )
        # ساخت درخت: هر گره children دارد
        by_id = {}
        for r in flat:
            # تبدیل Row به dict قابل تغییر
            d = dict(r) if not isinstance(r, dict) else dict(r)
            # اطمینان از وجود parent_id
            if "parent_id" not in d:
                d["parent_id"] = None
            d["children"] = []
            by_id[d["id"]] = d
        roots = []
        for r in flat:
            d = by_id[r["id"]]
            pid = d.get("parent_id")
            if pid is not None and pid in by_id:
                by_id[pid]["children"].append(d)
            else:
                roots.append(d)
        amar = amar_hadaf(h["id"])
        mande = rooz_mande(h["mohlat"])
        mohlat_matn = ""
        if h["mohlat"]:
            try:
                mohlat_matn = taghvim.format_short(taghvim.parse(h["mohlat"]))
            except Exception:
                mohlat_matn = ""
        natije.append({
            "radif": h,
            "zirha": roots,
            "zirha_flat": flat,
            "amar": amar,
            "mande": mande,
            "mohlat_matn": mohlat_matn,
            "kamel": amar["hame"] > 0 and amar["shode"] == amar["hame"],
        })
    return natije


def tedad_arshiv(karbar_id):
    radif = database.bekhoon(
        "SELECT COUNT(*) AS n FROM hadafha WHERE karbar_id = ? AND arshiv = 1",
        (karbar_id,),
        yeki=True,
    )
    return radif["n"]
