import jdatetime

import calendar_utils as taghvim
import database


PISHFARZ_CHARKHE = 28
PISHFARZ_TOOL = 5


def dore_baz(karbar_id):
    return database.bekhoon(
        "SELECT * FROM doreha WHERE karbar_id = ? AND payan = '' ORDER BY shoroo DESC LIMIT 1",
        (karbar_id,), yeki=True,
    )


def shoroo(karbar_id):
    if dore_baz(karbar_id):
        return False
    database.benevis(
        "INSERT INTO doreha (karbar_id, shoroo) VALUES (?, ?)",
        (karbar_id, taghvim.today_string()),
    )
    return True


def payan(karbar_id):
    baz = dore_baz(karbar_id)
    if not baz:
        return False
    database.benevis(
        "UPDATE doreha SET payan = ? WHERE id = ?",
        (taghvim.today_string(), baz["id"]),
    )
    return True


def hazf(karbar_id, dore_id):
    database.benevis(
        "DELETE FROM doreha WHERE id = ? AND karbar_id = ?",
        (dore_id, karbar_id),
    )


def hame(karbar_id):
    radifha = database.bekhoon(
        "SELECT * FROM doreha WHERE karbar_id = ? ORDER BY shoroo DESC",
        (karbar_id,),
    )
    natije = []
    badi = None
    for r in radifha:
        shoroo_obj = taghvim.parse(r["shoroo"])
        tool_dore = None
        if r["payan"]:
            tool_dore = (taghvim.parse(r["payan"]) - shoroo_obj).days + 1
        tool_charkhe = None
        if badi is not None:
            tool_charkhe = (badi - shoroo_obj).days
        natije.append({
            "radif": r,
            "shoroo_matn": taghvim.format_short(shoroo_obj),
            "payan_matn": taghvim.format_short(taghvim.parse(r["payan"])) if r["payan"] else "",
            "tool_dore": tool_dore,
            "tool_charkhe": tool_charkhe,
        })
        badi = shoroo_obj
    return natije


def miangin_charkhe(karbar_id):
    toolha = [d["tool_charkhe"] for d in hame(karbar_id) if d["tool_charkhe"] and 15 <= d["tool_charkhe"] <= 60]
    if not toolha:
        return PISHFARZ_CHARKHE
    return round(sum(toolha[:6]) / len(toolha[:6]))


def miangin_tool(karbar_id):
    toolha = [d["tool_dore"] for d in hame(karbar_id) if d["tool_dore"] and 1 <= d["tool_dore"] <= 15]
    if not toolha:
        return PISHFARZ_TOOL
    return round(sum(toolha[:6]) / len(toolha[:6]))


def vaziat(karbar_id):
    doreha = hame(karbar_id)
    charkhe = miangin_charkhe(karbar_id)
    emrooz = taghvim.today()

    if not doreha:
        return {"halat": "hich", "charkhe": charkhe}

    baz = dore_baz(karbar_id)
    akharin_shoroo = taghvim.parse(doreha[0]["radif"]["shoroo"])
    rooz_charkhe = (emrooz - akharin_shoroo).days + 1
    pishbini_obj = akharin_shoroo + jdatetime.timedelta(days=charkhe)
    mande = (pishbini_obj - emrooz).days

    if baz:
        halat = "dore"
    elif mande <= 3:
        halat = "pish_dore"
    elif rooz_charkhe <= charkhe // 2:
        halat = "bad_dore"
    else:
        halat = "miane"

    return {
        "halat": halat,
        "rooz_charkhe": rooz_charkhe,
        "rooz_dore": rooz_charkhe if baz else None,
        "mande": mande,
        "pishbini_matn": taghvim.format_short(pishbini_obj),
        "pishbini": pishbini_obj.strftime("%Y-%m-%d"),
        "charkhe": charkhe,
        "tool": miangin_tool(karbar_id),
    }


def roozhaye_dore(karbar_id, az, ta):
    radifha = database.bekhoon(
        "SELECT shoroo, payan FROM doreha WHERE karbar_id = ?", (karbar_id,)
    )
    natije = set()
    for r in radifha:
        shoroo_obj = taghvim.parse(r["shoroo"])
        if r["payan"]:
            payan_obj = taghvim.parse(r["payan"])
        else:
            payan_obj = taghvim.today()
        rooz = shoroo_obj
        while rooz <= payan_obj:
            t = rooz.strftime("%Y-%m-%d")
            if az <= t <= ta:
                natije.add(t)
            rooz = rooz + jdatetime.timedelta(days=1)
    return natije


def roozhaye_pishbini(karbar_id, az, ta):
    v = vaziat(karbar_id)
    if v["halat"] == "hich":
        return set()
    natije = set()
    shoroo_obj = taghvim.parse(v["pishbini"])
    for i in range(v["tool"]):
        t = (shoroo_obj + jdatetime.timedelta(days=i)).strftime("%Y-%m-%d")
        if az <= t <= ta:
            natije.add(t)
    return natije


def hoshdar_emrooz(karbar_id):
    v = vaziat(karbar_id)
    if v["halat"] == "dore":
        return f"🌸 روز {taghvim.to_persian_digits(v['rooz_dore'])} دوره — هوای خودت را داشته باش"
    if v["halat"] == "pish_dore" and v["mande"] >= 0:
        if v["mande"] == 0:
            return "🌸 طبق پیش بینی، دوره ات همین روزهاست"
        return f"🌸 حدود {taghvim.to_persian_digits(v['mande'])} روز تا دوره — اگر حالت پایین تر بود طبیعی است"
    return ""
