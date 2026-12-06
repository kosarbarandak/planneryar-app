from flask import Flask

import jdatetime

import adat
import angize
import calendar_utils as taghvim
import hal
import kar
import karbar
import moroor
from database import sakhtan_jadvalha

app = Flask(__name__)


def nemoone_besaz():
    ghabli = karbar.ba_nam("sara")
    if ghabli:
        return ghabli["id"]

    emrooz = taghvim.today()
    karbar_id = karbar.sakhtan(
        "سارا احمدی", "sara", "123456",
        tavallod=f"{emrooz.month:02d}-{emrooz.day:02d}",
    )

    kar.sakhtan(karbar_id, "تمرین ساختمان داده", mohem=1)
    kar.sakhtan(karbar_id, "پروژه پایگاه داده", mohem=1)
    kar.sakhtan(karbar_id, "مطالعه شبکه", mohem=1)
    kar.sakhtan(karbar_id, "چک کردن ایمیل")
    kar.sakhtan(karbar_id, "خرید کتاب")

    adat_id = adat.sakhtan(karbar_id, "یک ساعت کد زدن", "#7c5cff", 6)
    adat.sakhtan(karbar_id, "حل یک مسئله الگوریتم", "#2dd4a7", 5)
    adat.sakhtan(karbar_id, "مطالعه مستندات", "#fbbf24", 4)

    for fasele in range(0, 5):
        rooz = emrooz - jdatetime.timedelta(days=fasele)
        adat.tik(adat_id, rooz.strftime("%Y-%m-%d"))

    hal.sabt_hal(karbar_id, 8)
    hal.sabt_khab(karbar_id, 7)
    hal.sabt_matnha(karbar_id, "آدم منظم و آروم", "امتحان پایگاه داده")

    for fasele, (h, k) in enumerate([(4, 5), (6, 7), (9, 8), (3, 4)], start=1):
        rooz = (emrooz - jdatetime.timedelta(days=fasele)).strftime("%Y-%m-%d")
        hal.sabt_hal(karbar_id, h, rooz)
        hal.sabt_khab(karbar_id, k, rooz)
        for shomare in range(3):
            kar_id = kar.sakhtan(karbar_id, f"کار {shomare + 1}", tarikh=rooz)
            if shomare < 2:
                kar.tik(kar_id)

    return karbar_id


MENU = ('<p><a href="/">صفحه اصلی</a> | '
        '<a href="/moroor">مرور هفتگی</a> | '
        '<a href="/angize">انگیزه و استیکر</a></p>')


@app.route("/")
def safhe_asli():
    sakhtan_jadvalha()
    karbar_id = nemoone_besaz()
    u = karbar.ba_id(karbar_id)

    amar = kar.darsad_rooz(karbar_id)
    halat = angize.halat_pishraft(amar["darsad"])

    karha = ""
    for k in kar.karhaye_mohem(karbar_id):
        tik = "✅" if k["anjam_shode"] else "⬜"
        karha += f"<tr><td>{tik}</td><td>{k['onvan']}</td><td>مهم</td></tr>"
    for k in kar.karhaye_adi(karbar_id):
        tik = "✅" if k["anjam_shode"] else "⬜"
        karha += f"<tr><td>{tik}</td><td>{k['onvan']}</td><td>عادی</td></tr>"

    adatha = ""
    for a in adat.hame(karbar_id):
        roozha = "".join("🟩" if t else "⬜" for t in adat.tikhaye_hafte(a["id"]))
        adatha += (f"<tr><td>{a['esm']}</td><td>{roozha}</td>"
                   f"<td>{adat.streak(a['id'])} روز</td></tr>")

    halha = ""
    for h in hal.hafte(karbar_id):
        khab = f"{h['khab']} ساعت" if h["khab"] else "—"
        halha += (f"<tr><td>{h['barchasb']}</td><td>{hal.estiker(h['hal'])}</td>"
                  f"<td>{hal.matn(h['hal'])}</td><td>{khab}</td></tr>")

    nemoodar = ""
    for r in kar.darsad_hafte(karbar_id):
        nemoodar += (f"<tr><td>{r['barchasb']}</td><td>{r['darsad']}٪</td>"
                     f"<td>{r['shode']} از {r['hame']}</td></tr>")

    emrooz_hal = hal.gereftan(karbar_id)
    tabrik = "🎂 امروز تولدشه" if karbar.tavallod_emrooz(u) else "—"
    mian = hal.miangin(karbar_id)

    return f"""
<!DOCTYPE html>
<html lang="fa" dir="rtl">
<head>
  <meta charset="UTF-8">
  <title>بررسی بک‌اند</title>
</head>
<body>

  <h1>بررسی بک‌اند</h1>
  <p>{taghvim.format_full()}</p>
  {MENU}

  <h2>کاربر</h2>
  <table border="1" cellpadding="6">
    <tr><td>نام</td><td>{u['esm']}</td></tr>
    <tr><td>نام کاربری</td><td>{u['nam_karbari']}</td></tr>
    <tr><td>رمز ذخیره‌شده</td><td>{u['ramz_hash'][:40]}...</td></tr>
    <tr><td>تولد</td><td>{u['tavallod']} — {tabrik}</td></tr>
    <tr><td>تم</td><td>{u['tam']}</td></tr>
  </table>

  <h2>کارهای امروز — {amar['darsad']}٪ ({amar['shode']} از {amar['hame']})</h2>
  <p>استیکر خودکار: <span style="font-size:28px">{halat['estiker']}</span>
     {halat['matn']}</p>
  <p>جا برای کار مهم جدید:
     {"دارد" if kar.ja_darad(karbar_id) else "ندارد (۳ تا پر شده)"}</p>
  <table border="1" cellpadding="6">{karha}</table>

  <h2>عادت‌ها</h2>
  <p>امروز {adat.tedad_emrooz(karbar_id)} عادت تیک خورده — بهترین استریک:
     {adat.behtarin_streak(karbar_id)} روز</p>
  <table border="1" cellpadding="6">
    <tr><th>عادت</th><th>هفته (شنبه ← جمعه)</th><th>استریک</th></tr>
    {adatha}
  </table>

  <h2>حال و خواب</h2>
  <p>میانگین هفته: حال {mian['hal']} — خواب {mian['khab']} ساعت</p>
  <table border="1" cellpadding="6">
    <tr><th>روز</th><th>حال</th><th>وضعیت</th><th>خواب</th></tr>
    {halha}
  </table>

  <h2>دو باکس متنی امروز</h2>
  <table border="1" cellpadding="6">
    <tr><td>می‌خوام چه آدمی باشم</td><td>{emrooz_hal['che_adami']}</td></tr>
    <tr><td>چی ذهنمو درگیر کرده</td><td>{emrooz_hal['zehn_dargir']}</td></tr>
    <tr><td>روز تمام شده؟</td><td>{"بله" if emrooz_hal['tamam_shode'] else "نه"}</td></tr>
  </table>

  <h2>نمودار هفته</h2>
  <table border="1" cellpadding="6">
    <tr><th>روز</th><th>درصد</th><th>کار</th></tr>
    {nemoodar}
  </table>

  <h2>جمله امروز</h2>
  <p><b>{angize.jomle()}</b></p>

</body>
</html>
"""


@app.route("/moroor")
def safhe_moroor():
    sakhtan_jadvalha()
    karbar_id = nemoone_besaz()

    moroor.sabt(karbar_id, "هر روز کد زدم",
                "پروژه رو عقب انداختم", "شنبه صبح شروع می‌کنم")
    m = moroor.gereftan(karbar_id)

    radifha = ""
    for r in moroor.gozaresh_hafte(karbar_id):
        khab = f"{r['khab']} ساعت" if r["khab"] else "—"
        radifha += (f"<tr><td>{r['barchasb']}</td><td>{r['darsad']}٪</td>"
                    f"<td>{hal.estiker(r['hal'])} {r['hal'] or '—'}</td>"
                    f"<td>{khab}</td></tr>")

    return f"""
<!DOCTYPE html>
<html lang="fa" dir="rtl">
<head>
  <meta charset="UTF-8">
  <title>مرور هفته</title>
</head>
<body>

  <h1>مرور هفتگی</h1>
  <p>هفته از شنبه {moroor.shanbe_hafte()} — نمره {m['nomre']}٪</p>
  {MENU}

  <h2>سه جواب</h2>
  <table border="1" cellpadding="6">
    <tr><td>چی خوب بود</td><td>{m['khoob_bood']}</td></tr>
    <tr><td>کجا گیر کردم</td><td>{m['bad_bood']}</td></tr>
    <tr><td>هفته بعد چی عوض کنم</td><td>{m['taghir_badi']}</td></tr>
  </table>

  <h2>نمودار ترکیبی — کار و حال و خواب</h2>
  <table border="1" cellpadding="6">
    <tr><th>روز</th><th>کار</th><th>حال</th><th>خواب</th></tr>
    {radifha}
  </table>

</body>
</html>
"""


@app.route("/angize")
def safhe_angize():
    sakhtan_jadvalha()
    karbar_id = nemoone_besaz()
    amar = kar.darsad_rooz(karbar_id)
    halat = angize.halat_pishraft(amar["darsad"])

    radifha = ""
    for d in [0, 10, 25, 45, 65, 85, 100]:
        h = angize.halat_pishraft(d)
        radifha += (f"<tr><td>{d}٪</td><td style='font-size:26px'>{h['estiker']}</td>"
                    f"<td>{h['matn']}</td><td>{h['kelid']}</td></tr>")

    jomleha = ""
    for j in angize.JOMLEHA[:8]:
        jomleha += f"<li>{j}</li>"

    return f"""
<!DOCTYPE html>
<html lang="fa" dir="rtl">
<head>
  <meta charset="UTF-8">
  <title>انگیزه</title>
</head>
<body>

  <h1>استیکر خودکار و جمله انگیزشی</h1>
  {MENU}

  <h2>وضعیت امروز</h2>
  <p style="font-size:60px">{halat['estiker']}</p>
  <p>{amar['darsad']}٪ — {halat['matn']}
     ({amar['shode']} از {amar['hame']} کار)</p>

  <h2>جمله امروز</h2>
  <p><b>{angize.jomle()}</b></p>

  <h2>همه حالت‌ها</h2>
  <table border="1" cellpadding="6">
    <tr><th>درصد</th><th>استیکر</th><th>متن</th><th>نام فایل بعدی</th></tr>
    {radifha}
  </table>

  <h2>نمونه جمله‌ها (۸ تا از ۳۰ تا)</h2>
  <ul>{jomleha}</ul>

  <h2>پیام پایان روز</h2>
  <p>{angize.jomle_payan()}</p>

</body>
</html>
"""


if __name__ == "__main__":
    app.run(debug=True, port=5055)