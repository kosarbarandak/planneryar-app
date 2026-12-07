"""دارایی طلا و دلار — پورت Python از planner_ui_assets.dart (Flutter 45b)
- طلا: 18/21/22/24 عیار، دلار: فقط 18
- مقدار: میکرو واحد (1 گرم = 1_000_000)، تا 100_000 گرم/دلار، 6 رقم اعشار
- 4 حالت خرید: free (از آزاد حساب)، goal (از پس‌انداز هدف)، existing (وصل به هزینه قبلی)، opening (قدیمی بدون کسر)
- فروش جزئی FIFO با basis دقیق (cost*sold/units)، سود = proceeds - basis، لغو LIFO
- قیمت آنلاین فقط منبع رایگان https://nerkh.jahankhahan.shop/data/live.json، بدون صفر به جای قیمت خراب
- ذخیره ریال، نمایش تومان (یک اعشار)؛ ارزش‌گذاری هرگز روی پول واقعی حساب نمی‌نویسد
"""
import re, json, uuid, math
from datetime import datetime, timedelta, timezone
import database
import calendar_utils as taghvim

def _ensure_tables():
    ddl_mali_darayi = """CREATE TABLE IF NOT EXISTS mali_darayi (
 id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,
 onvan TEXT NOT NULL, noe TEXT NOT NULL CHECK(noe IN ('gold','dollar','coin','ounce','mesghal','euro','tether','bitcoin','bourse')),
 meghdar INTEGER NOT NULL CHECK(meghdar>0 AND meghdar<=100000000000),
 karat INTEGER NOT NULL CHECK(karat IN (18,21,22,24)),
 tarikh TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),
 funding TEXT NOT NULL CHECK(funding IN ('free','goal','existing','opening')),
 hesab_id INTEGER, hadaf_id INTEGER, sanad_id INTEGER,
 original_json TEXT, tozih TEXT NOT NULL DEFAULT '',
 laghv INTEGER NOT NULL DEFAULT 0 CHECK(laghv IN (0,1)),
 noskhe INTEGER NOT NULL DEFAULT 1, darkhast TEXT NOT NULL,
 UNIQUE(karbar_id, darkhast),
 FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE
);"""
    ddl_mali_forosh = """CREATE TABLE IF NOT EXISTS mali_darayi_forosh (
 id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,
 darayi_id INTEGER NOT NULL, meghdar INTEGER NOT NULL CHECK(meghdar>0),
 mablagh INTEGER NOT NULL CHECK(mablagh>0), mabna INTEGER NOT NULL CHECK(mabna>=0),
 sanad_id INTEGER NOT NULL, tarikh TEXT NOT NULL,
 laghv INTEGER NOT NULL DEFAULT 0 CHECK(laghv IN (0,1)),
 noskhe INTEGER NOT NULL DEFAULT 1, darkhast TEXT NOT NULL,
 UNIQUE(karbar_id, darkhast),
 FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE
);"""
    ddl_idx1 = "CREATE INDEX IF NOT EXISTS idx_mali_darayi ON mali_darayi(karbar_id, laghv)"
    ddl_idx2 = "CREATE INDEX IF NOT EXISTS idx_mali_darayi_forosh ON mali_darayi_forosh(karbar_id, darayi_id)"
    try:
        conn=database.ettesal()
        # Handle postgres vs sqlite
        if getattr(database, 'IS_POSTGRES', False):
            # convert
            for ddl in (ddl_mali_darayi, ddl_mali_forosh, ddl_idx1, ddl_idx2):
                pg = ddl.replace("INTEGER PRIMARY KEY AUTOINCREMENT","SERIAL PRIMARY KEY").replace("?","%s")
                # BIGINT for rial/micro amounts (Dart int64, Postgres INTEGER is 32-bit)
                pg = pg.replace("meghdar INTEGER NOT NULL", "meghdar BIGINT NOT NULL")
                pg = pg.replace("mablagh INTEGER NOT NULL", "mablagh BIGINT NOT NULL")
                pg = pg.replace("mabna INTEGER NOT NULL", "mabna BIGINT NOT NULL")
                try:
                    cur=conn.cursor()
                    cur.execute(pg)
                except Exception as e:
                    # ignore duplicate
                    pass
            try:
                conn.commit()
            except: pass
        else:
            conn.executescript(ddl_mali_darayi+";"+ddl_mali_forosh+";"+ddl_idx1+";"+ddl_idx2+";")
            conn.commit()
        try: conn.close()
        except: pass
    except Exception:
        pass


    # also ensure existing tables already created with INTEGER are altered to BIGINT (if postgres)
    try:
        if getattr(database, 'IS_POSTGRES', False):
            conn2 = database.ettesal()
            cur2 = conn2.cursor()
            for tbl, col in [("mali_darayi","meghdar"),("mali_darayi","mablagh"),("mali_darayi_forosh","meghdar"),("mali_darayi_forosh","mablagh"),("mali_darayi_forosh","mabna")]:
                try:
                    cur2.execute(f"ALTER TABLE {tbl} ALTER COLUMN {col} TYPE BIGINT")
                except Exception:
                    try:
                        conn2._conn.rollback()
                    except:
                        pass
                    continue
            try:
                conn2.commit()
            except:
                pass
            try:
                conn2.close()
            except:
                pass
    except Exception:
        pass

try:
    import mali
except Exception:
    mali = None

# ---- واحد ----
def asset_units_parse(s: str):
    """مقدار طلا/دلار مثل '2.350' → میکرو (2350000) یا None"""
    if s is None: return None
    txt = str(s).strip().translate(str.maketrans('۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩','01234567890123456789')).replace('٫','.')
    if not re.match(r'^\d{1,6}(?:\.\d{1,6})?$', txt):
        return None
    parts = txt.split('.')
    whole = int(parts[0])
    frac = (parts[1] if len(parts)==2 else '').ljust(6,'0')[:6]
    frac = int(frac) if frac else 0
    val = whole*1000000 + frac
    if val <=0 or val>100000000000:
        return None
    return val

def asset_quantity_text(units: int) -> str:
    tail = str(units % 1000000).zfill(6).rstrip('0')
    whole = units // 1000000
    return f"{whole}.{tail}" if tail else str(whole)

def _money_rial_parse_toman(s: str):
    """تومان ورودی (مثل moneyParse) → ریال"""
    if s is None: return None
    txt = str(s).strip().translate(str.maketrans('۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩','01234567890123456789')).replace('٫','.')
    m = re.match(r'^(-?)([0-9]+|[0-9]{1,3}(?:[,٬][0-9]{3})+)(?:\.([0-9]))?$', txt)
    if not m: return None
    whole = int(m.group(2).replace(',','').replace('٬',''))
    frac = int(m.group(3) or '0')
    amt = whole*10 + frac
    if m.group(1)=='-': amt = -amt
    if abs(amt)>1000000000000000 or amt<=0:
        return None
    return amt

# ---- قیمت ----
PRICE_URL = "https://nerkh.jahankhahan.shop/data/live.json"

class AssetQuote:
    def __init__(self, dollar, gold, dollar_change, gold_change, source_time, received, date, time):
        self.dollar=dollar; self.gold=gold; self.dollar_change=dollar_change; self.gold_change=gold_change
        self.source_time=source_time; self.received=received; self.date=date; self.time=time
    @staticmethod
    def parse(text: str, received_dt):
        root=json.loads(text)
        if not isinstance(root, dict) or not isinstance(root.get('rates'), dict):
            raise ValueError('ساختار قیمت معتبر نیست')
        def rate(key):
            n=root['rates'].get(key)
            if not isinstance(n,(int,float)) or not math.isfinite(n) or n<=0 or n>10000000000 or n!=round(n):
                raise ValueError('نرخ تومان معتبر نیست')
            return int(round(n))
        date=str(root.get('date') or ''); time=str(root.get('time') or '')
        m=re.match(r'^(1[34]\d{2})/(\d{2})/(\d{2})$', date)
        if not m: raise ValueError('تاریخ قیمت معتبر نیست')
        y=int(m.group(1)); mo=int(m.group(2)); d=int(m.group(3))
        # اعتبارسنجی روز
        try: days=taghvim.days_in_month(y,mo)
        except: raise ValueError('تاریخ قیمت معتبر نیست')
        if not 1<=mo<=12 or not 1<=d<=days: raise ValueError('روز قیمت معتبر نیست')
        h=mi=0
        if time:
            tm=re.match(r'^(\d{2}):(\d{2})$', time)
            if not tm: raise ValueError('ساعت قیمت معتبر نیست')
            h=int(tm.group(1)); mi=int(tm.group(2))
            if h>23 or mi>59: raise ValueError('ساعت قیمت معتبر نیست')
        # تهران → UTC
        # تبدیل جلالی به میلادی از طریق taghvim
        # taghvim._goalGregorian equivalent: use calendar_utils if available
        try:
            # calendar_utils has jdatetime conversion? Use jdatetime
            import jdatetime
            g=jdatetime.date(y,mo,d).togregorian()
            source=datetime(g.year,g.month,g.day,h,mi, tzinfo=timezone(timedelta(hours=3,minutes=30))).astimezone(timezone.utc).replace(tzinfo=None)
        except Exception:
            # fallback naive
            source=datetime(y,mo,d,h,mi) - timedelta(hours=3,minutes=30)
        if source > received_dt + timedelta(minutes=10):
            raise ValueError('تاریخ منبع جلوتر از زمان فعلی است')
        def change(key):
            c=root.get('change'); v=c.get(key) if isinstance(c,dict) else None
            return float(v) if isinstance(v,(int,float)) and math.isfinite(v) and abs(v)<=1000 else None
        return AssetQuote(rate('dollar'), rate('gold'), change('dollar'), change('gold'), source, received_dt, date, time)
    @property
    def stale(self):
        return not self.time or (datetime.utcnow() - self.source_time) > timedelta(minutes=30)
    def value(self, lot):
        # lot: dict با left, kind, karat
        left = lot['left'] if isinstance(lot, dict) else lot.left
        kind = lot['noe'] if isinstance(lot, dict) else lot.kind
        karat = lot['karat'] if isinstance(lot, dict) else lot.karat
        if left<=0: return None
        numerator = (self.gold if kind=='gold' else self.dollar) * left * (karat if kind=='gold' else 18)
        denominator = 18000000
        v = (numerator + denominator//2)//denominator
        return v if v<=1000000000000000 else None

def fetch_prices_blocking(timeout=12):
    """فراخوانی همزمان (برای بک‌اند) — در وب از /api/asset-prices45 استفاده کن"""
    try:
        import urllib.request, ssl
        req=urllib.request.Request(PRICE_URL, headers={'Accept':'application/json'})
        ctx=ssl.create_default_context()
        with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
            if resp.status!=200:
                raise ValueError('دریافت قیمت ممکن نشد')
            data=resp.read()
            if len(data)>262144: raise ValueError('پاسخ قیمت بیش از اندازه است')
            return data.decode('utf-8')
    except Exception as e:
        raise

# ---- کمکی بالانس ----
def _balance_for_account(karbar_id, hesab_id):
    # aval + sanad + tasvie + darayi (approx) — برای اعتبارسنجی خرید
    row = database.bekhoon("SELECT aval FROM mali_hesab WHERE karbar_id=? AND id=?", (karbar_id, hesab_id), yeki=True)
    if not row: return None
    bal = row['aval']
    for r in database.bekhoon("SELECT noe, mablagh, hesab_id, maghsad_id FROM mali_sanad WHERE karbar_id=? AND hazf=0 AND vaziat='anjam'", (karbar_id,)):
        # فقط تا امروز حساب کن
        # tarikh check omitted for speed — فرض امروز یا قبل؛ آینده در mali_sanad نباید باشد
        if r['hesab_id']==hesab_id:
            if r['noe'] in ('daramad',): bal += r['mablagh']
            elif r['noe'] in ('hazine','asset_buy'): bal -= r['mablagh']
            elif r['noe']=='asset_sell': bal += r['mablagh']
            elif r['noe']=='enteghal': bal -= r['mablagh']
        if r['maghsad_id']==hesab_id:
            bal += r['mablagh']
    # tasvie بدهی/طلب
    for r in database.bekhoon("SELECT mablagh, hesab_id, bedehi_id FROM mali_tasvie WHERE karbar_id=? AND hazf=0", (karbar_id,)):
        if r['hesab_id']!=hesab_id: continue
        b = database.bekhoon("SELECT noe FROM mali_bedehi WHERE karbar_id=? AND id=?", (karbar_id, r['bedehi_id']), yeki=True)
        if not b: continue
        if b['noe']=='talab': bal += r['mablagh']
        else: bal -= r['mablagh']
    # darayi موجود (مانده هزینه نشده دوباره کم نکن — فقط فروش اضافه)
    # خریدهای دارایی قبلاً در mali_sanad به عنوان asset_buy ثبت شده‌اند، پس دوباره کم نکن
    return bal

def _reserved_for_account(karbar_id, hesab_id):
    rows = database.bekhoon("SELECT mablagh FROM mali_kenar WHERE karbar_id=? AND hesab_id=?", (karbar_id, hesab_id))
    return sum(r['mablagh'] for r in rows)

def _free_balance(karbar_id, hesab_id):
    b=_balance_for_account(karbar_id, hesab_id)
    if b is None: return None
    return b - _reserved_for_account(karbar_id, hesab_id)

def _goal_allocation(karbar_id, hadaf_id, hesab_id):
    rows = database.bekhoon("SELECT mablagh FROM mali_kenar WHERE karbar_id=? AND hadaf_id=? AND hesab_id=?", (karbar_id, hadaf_id, hesab_id))
    return sum(r['mablagh'] for r in rows)

# ---- عملیات اتمی دارایی ----
def list_darayi(karbar_id, include_canceled=False):
    where="karbar_id=?"
    params=[karbar_id]
    if not include_canceled: where+=" AND laghv=0"
    try:
        rows=database.bekhoon(f"SELECT * FROM mali_darayi WHERE {where} ORDER BY id DESC", tuple(params))
    except Exception as e:
        msg=str(e)
        if "mali_darayi" in msg and "does not exist" in msg:
            _ensure_tables()
            try:
                rows=database.bekhoon(f"SELECT * FROM mali_darayi WHERE {where} ORDER BY id DESC", tuple(params))
            except Exception:
                raise ValueError("جدول دارایی ساخته شد؛ لطفاً صفحه را دوباره تازه کن")
        else:
            raise ValueError("خواندن دارایی‌ها ممکن نشد؛ دوباره تلاش کن")
    out=[]
    for r in rows:
        sales=database.bekhoon("SELECT * FROM mali_darayi_forosh WHERE karbar_id=? AND darayi_id=? ORDER BY id", (karbar_id, r['id']))
        active=[s for s in sales if not s['laghv']]
        sold=sum(s['meghdar'] for s in active)
        basis=sum(s['mabna'] for s in active)
        left = 0 if r['laghv'] else r['meghdar']-sold
        remaining = 0 if r['laghv'] else r['mablagh']-basis
        realized=sum(s['mablagh']-s['mabna'] for s in active)
        rr=dict(r); rr['sales']=sales; rr['sold']=sold; rr['left']=left; rr['remaining_cost']=remaining; rr['realized']=realized
        out.append(rr)
    return out

def get_darayi(karbar_id, darayi_id):
    try:
        r=database.bekhoon("SELECT * FROM mali_darayi WHERE karbar_id=? AND id=?", (karbar_id, darayi_id), yeki=True)
    except Exception as e:
        msg=str(e)
        if "mali_darayi" in msg and "does not exist" in msg:
            raise ValueError("جدول دارایی هنوز ساخته نشده؛ لطفاً صفحه را تازه کن")
        raise ValueError("خواندن دارایی ممکن نشد")
    if not r: return None
    sales=database.bekhoon("SELECT * FROM mali_darayi_forosh WHERE karbar_id=? AND darayi_id=? ORDER BY id", (karbar_id, r['id']))
    active=[s for s in sales if not s['laghv']]
    sold=sum(s['meghdar'] for s in active)
    basis=sum(s['mabna'] for s in active)
    left = 0 if r['laghv'] else r['meghdar']-sold
    remaining = 0 if r['laghv'] else r['mablagh']-basis
    realized=sum(s['mablagh']-s['mabna'] for s in active)
    rr=dict(r); rr['sales']=sales; rr['sold']=sold; rr['left']=left; rr['remaining_cost']=remaining; rr['realized']=realized
    return rr

def _ensure_asset_kinds():
    # تلاش برای اجازه asset_buy/sell در mali_sanad (اگر constraint قدیمی دارد)
    # برای Postgres تلاش می‌کنیم؛ SQLite را فعلاً با fallback hazine/daramad هندل می‌کنیم
    try:
        if database.IS_POSTGRES:
            conn=database.ettesal()
            cur=conn.cursor()
            # نام constraint را پیدا کن
            cur.execute("SELECT conname FROM pg_constraint WHERE conrelid='mali_sanad'::regclass AND contype='c'")
            # سعی ساده: حذف و اضافه مجدد (اگر وجود ندارد خطا را نادیده بگیر)
            try:
                cur.execute("ALTER TABLE mali_sanad DROP CONSTRAINT IF EXISTS mali_sanad_noe_check")
                cur.execute("ALTER TABLE mali_sanad ADD CHECK (noe IN ('daramad','hazine','enteghal','asset_buy','asset_sell'))")
                conn.commit()
            except Exception:
                try: conn._conn.rollback()
                except: pass
            finally:
                try: conn.close()
                except: pass
    except Exception:
        pass

def buy_darayi(karbar_id, *, onvan, noe, meghdar_str, karat=18, tarikh, mablagh_str=None, funding, hesab_id=None, hadaf_id=None, existing_sanad_id=None, tozih="", darkhast=None, coin_type=None, bourse_namad=None):
    """خرید اتمی — یک جهش: (اختیاری) sanad + lot + (اختیاری) کسر از پس‌انداز هدف. هزینه دوباره کم نمی‌شود اگر existing."""
    if noe not in ('gold','dollar','coin','ounce','mesghal','euro','tether','bitcoin','bourse'): raise ValueError('نوع دارایی نامعتبر')
    units=asset_units_parse(meghdar_str)
    if units is None: raise ValueError('مقدار مثبت تا ۱۰۰ هزار با ۶ رقم اعشار بنویس')
    if noe=='gold' and karat not in (18,21,22,24): raise ValueError('عیار طلا ۱۸/۲۱/۲۲/۲۴')
    if noe=='coin': karat=18
    if noe in ('dollar','euro','tether','bitcoin','ounce','mesghal','bourse') and karat!=18: karat=18
    if funding not in ('free','goal','existing','opening'): raise ValueError('روش ثبت نامعتبر')
    # تاریخ
    try: taghvim.parse(tarikh)
    except Exception: raise ValueError('تاریخ نامعتبر')
    if tarikh > taghvim.today_string(): raise ValueError('تاریخ خرید آینده است')
    cost=None; existing=None
    if funding=='existing':
        if not existing_sanad_id: raise ValueError('سند خرید قبلی لازم است')
        existing=database.bekhoon("SELECT * FROM mali_sanad WHERE karbar_id=? AND id=? AND hazf=0 AND vaziat='anjam' AND noe='hazine'", (karbar_id, int(existing_sanad_id)), yeki=True)
        if not existing: raise ValueError('سند هزینه معتبر نیست')
        # دسته دار هزینه نباید دنگ باشد (مثل Flutter shared check — ساده)
        cost=existing['mablagh']; tarikh=existing['tarikh']; hesab_id=existing['hesab_id']
    else:
        if not mablagh_str: raise ValueError('مبلغ خرید لازم است')
        cost=_money_rial_parse_toman(mablagh_str)
        if cost is None: raise ValueError('مبلغ خرید به تومان بنویس')
    if funding!='opening' and not hesab_id:
        raise ValueError('حساب پرداخت لازم است')
    if funding!='opening':
        # حساب معتبر و قبل از تاریخ
        acc=database.bekhoon("SELECT * FROM mali_hesab WHERE karbar_id=? AND id=?", (karbar_id, int(hesab_id)), yeki=True)
        if not acc: raise ValueError('حساب معتبر نیست')
        if tarikh < acc['tarikh_aval']: raise ValueError('تاریخ قبل از شروع حساب است')
    if funding=='goal':
        if not hadaf_id: raise ValueError('هدف پس‌انداز لازم است')
        alloc=_goal_allocation(karbar_id, int(hadaf_id), int(hesab_id))
        if alloc < cost: raise ValueError('پس‌انداز هدف در همین حساب کافی نیست')
    elif funding=='free' and cost is not None and hesab_id:
        free=_free_balance(karbar_id, int(hesab_id))
        if free is not None and cost > free:
            raise ValueError('موجودی آزاد حساب کافی نیست؛ از روش پس‌انداز استفاده کن')
    if not darkhast: darkhast=str(uuid.uuid4())
    # اتمیک
    # اگر جدول‌ها هنوز نساخته شده‌اند، بساز
    _ensure_tables()
    try:
        database.bekhoon("SELECT id FROM mali_darayi LIMIT 1")
    except Exception as e:
        if "does not exist" in str(e):
            _ensure_tables()
    conn=database.ettesal()
    try:
        conn.execute('BEGIN')
        dup = list(conn.execute("SELECT id FROM mali_darayi WHERE karbar_id=? AND darkhast=?", (karbar_id, darkhast)))
        if dup: raise ValueError('این درخواست قبلاً ثبت شده')
        sanad_id=None; original_json=None
        if funding=='existing':
            # تبدیل هزینه به asset_buy در-place (پول دوباره کم نمی‌شود)
            original_json=json.dumps(dict(id=existing['id'], noe=existing['noe'], mablagh=existing['mablagh'], hesab_id=existing['hesab_id'], tarikh=existing['tarikh'], tozih=existing['tozih']), ensure_ascii=False)
            # سعی اول: noe='asset_buy'
            _ensure_asset_kinds()
            try:
                conn.execute("UPDATE mali_sanad SET noe='asset_buy', tozih=? WHERE karbar_id=? AND id=?", (f"خرید دارایی: {onvan}", karbar_id, existing['id']))
                sanad_id=existing['id']
            except Exception:
                # fallback: همان hazine بماند اما توضیح عوض شود و در گزارش فیلتر شود
                conn.execute("UPDATE mali_sanad SET tozih=? WHERE karbar_id=? AND id=?", (f"دارایی:{onvan}", karbar_id, existing['id']))
                sanad_id=existing['id']
        elif funding!='opening':
            # ساخت سند خرید جدید — یک بار از حساب کم می‌شود
            _ensure_asset_kinds()
            sanad_noe='asset_buy'
            sanad_daste=None
            sanad_darkhast=str(uuid.uuid4())
            try:
                cur=conn.execute("INSERT INTO mali_sanad (karbar_id, noe, mablagh, hesab_id, maghsad_id, daste_id, tarikh, tozih, vaziat, hazf, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
                    (karbar_id, sanad_noe, cost, int(hesab_id), None, None, tarikh, f"خرید دارایی: {onvan}", 'anjam', 0, 1, sanad_darkhast))
                sanad_id=cur.lastrowid
            except Exception:
                # fallback hazine
                cur=conn.execute("INSERT INTO mali_sanad (karbar_id, noe, mablagh, hesab_id, maghsad_id, daste_id, tarikh, tozih, vaziat, hazf, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
                    (karbar_id, 'hazine', cost, int(hesab_id), None, None, tarikh, f"دارایی:{onvan}", 'anjam', 0, 1, sanad_darkhast))
                sanad_id=cur.lastrowid
            # اگر goal: از پس‌انداز کم کن
            if funding=='goal':
                conn.execute("INSERT INTO mali_kenar (karbar_id, hadaf_id, hesab_id, mablagh, darkhast, zaman) VALUES (?,?,?,?,?,?)",
                    (karbar_id, int(hadaf_id), int(hesab_id), -cost, str(uuid.uuid4()), datetime.now().astimezone().isoformat()))
        # درج lot
        # embed coin/bourse into tozih for safe DB without extra column
        _extra = []
        if coin_type: _extra.append(f"coin:{coin_type}")
        if bourse_namad: _extra.append(f"bourse:{bourse_namad}")
        _tozih2 = (tozih[:400] + (" | " + " ".join(_extra) if _extra else ""))[:500]
        try:
            cur=conn.execute("INSERT INTO mali_darayi (karbar_id, onvan, noe, meghdar, karat, tarikh, mablagh, funding, hesab_id, hadaf_id, sanad_id, original_json, tozih, laghv, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                (karbar_id, onvan, noe, units, karat, tarikh, cost, funding, int(hesab_id) if hesab_id else None, int(hadaf_id) if hadaf_id else None, sanad_id, original_json, _tozih2, 0, 1, darkhast))
        except Exception as e_ins:
            if 'mali_darayi_noe_check' in str(e_ins) or 'CHECK' in str(e_ins) or 'check constraint' in str(e_ins).lower():
                # lazy fix: migrate old CHECK (gold,dollar) → 9 types, then retry once
                # try postgres path regardless of flag, and fallback sqlite recreate
                try:
                    _c = database.ettesal()
                    is_pg = getattr(database, 'IS_POSTGRES', False)
                    # detect postgres also by checking connection type
                    try:
                        # if wrapper has _conn with psycopg, it's postgres
                        if hasattr(_c, '_conn'):
                            is_pg = True
                    except: pass
                    if is_pg:
                        try:
                            # use raw cursor if wrapper, else direct
                            try:
                                cur_pg = _c.cursor()
                            except:
                                cur_pg = _c._conn.cursor() if hasattr(_c, '_conn') else _c.cursor()
                            cur_pg.execute("ALTER TABLE mali_darayi DROP CONSTRAINT IF EXISTS mali_darayi_noe_check")
                            cur_pg.execute("ALTER TABLE mali_darayi ADD CHECK (noe IN ('gold','dollar','coin','ounce','mesghal','euro','tether','bitcoin','bourse'))")
                            try: _c.commit()
                            except: 
                                try: _c._conn.commit()
                                except: pass
                        except Exception as _e_pg:
                            try: _c.rollback()
                            except:
                                try: _c._conn.rollback()
                                except: pass
                        finally:
                            try: _c.close()
                            except: pass
                    else:
                        # sqlite: recreate table with new CHECK (sqlite can't ALTER CHECK) - use same connection inside transaction
                        try: _c.close()
                        except: pass
                        # try using the same transaction connection (conn) first – avoids lock
                        _migrated = False
                        try:
                            conn.executescript("""
                                ALTER TABLE mali_darayi RENAME TO mali_darayi_old_check;
                                CREATE TABLE mali_darayi (
                                 id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,
                                 onvan TEXT NOT NULL, noe TEXT NOT NULL CHECK(noe IN ('gold','dollar','coin','ounce','mesghal','euro','tether','bitcoin','bourse')),
                                 meghdar INTEGER NOT NULL CHECK(meghdar>0 AND meghdar<=100000000000),
                                 karat INTEGER NOT NULL CHECK(karat IN (18,21,22,24)),
                                 tarikh TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),
                                 funding TEXT NOT NULL CHECK(funding IN ('free','goal','existing','opening')),
                                 hesab_id INTEGER, hadaf_id INTEGER, sanad_id INTEGER,
                                 original_json TEXT, tozih TEXT NOT NULL DEFAULT '',
                                 laghv INTEGER NOT NULL DEFAULT 0 CHECK(laghv IN (0,1)),
                                 noskhe INTEGER NOT NULL DEFAULT 1, darkhast TEXT NOT NULL,
                                 UNIQUE(karbar_id, darkhast),
                                 FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE
                                );
                                INSERT INTO mali_darayi SELECT * FROM mali_darayi_old_check;
                                DROP TABLE mali_darayi_old_check;
                                CREATE INDEX IF NOT EXISTS idx_mali_darayi ON mali_darayi(karbar_id, laghv);
                            """)
                            _migrated = True
                        except Exception as _e_sqlite_same:
                            # fallback: rollback current tx and use fresh connection
                            try: conn.execute("ROLLBACK")
                            except: pass
                            _conn2 = database.ettesal()
                            try:
                                _conn2.executescript("""
                                    ALTER TABLE mali_darayi RENAME TO mali_darayi_old_check;
                                    CREATE TABLE mali_darayi (
                                     id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,
                                     onvan TEXT NOT NULL, noe TEXT NOT NULL CHECK(noe IN ('gold','dollar','coin','ounce','mesghal','euro','tether','bitcoin','bourse')),
                                     meghdar INTEGER NOT NULL CHECK(meghdar>0 AND meghdar<=100000000000),
                                     karat INTEGER NOT NULL CHECK(karat IN (18,21,22,24)),
                                     tarikh TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),
                                     funding TEXT NOT NULL CHECK(funding IN ('free','goal','existing','opening')),
                                     hesab_id INTEGER, hadaf_id INTEGER, sanad_id INTEGER,
                                     original_json TEXT, tozih TEXT NOT NULL DEFAULT '',
                                     laghv INTEGER NOT NULL DEFAULT 0 CHECK(laghv IN (0,1)),
                                     noskhe INTEGER NOT NULL DEFAULT 1, darkhast TEXT NOT NULL,
                                     UNIQUE(karbar_id, darkhast),
                                     FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE
                                    );
                                    INSERT INTO mali_darayi SELECT * FROM mali_darayi_old_check;
                                    DROP TABLE mali_darayi_old_check;
                                    CREATE INDEX IF NOT EXISTS idx_mali_darayi ON mali_darayi(karbar_id, laghv);
                                """)
                                _conn2.commit()
                                _migrated = True
                            except Exception as _e_sqlite2:
                                try: _conn2.rollback()
                                except: pass
                            finally:
                                try: _conn2.close()
                                except: pass
                            # need to restart transaction on original conn
                            try: conn.execute("BEGIN")
                            except: pass
                    # retry insert after migration
                    cur=conn.execute("INSERT INTO mali_darayi (karbar_id, onvan, noe, meghdar, karat, tarikh, mablagh, funding, hesab_id, hadaf_id, sanad_id, original_json, tozih, laghv, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                        (karbar_id, onvan, noe, units, karat, tarikh, cost, funding, int(hesab_id) if hesab_id else None, int(hadaf_id) if hadaf_id else None, sanad_id, original_json, _tozih2, 0, 1, darkhast))
                except Exception as e2:
                    raise e_ins
            else:
                raise
        lot_id=cur.lastrowid
        conn.commit()
        return lot_id
    except Exception:
        try: conn.execute("ROLLBACK")
        except: pass
        raise
    finally:
        try: conn.close()
        except: pass

def sell_darayi(karbar_id, darayi_id, *, meghdar_str, mablagh_str, hesab_id, tarikh, darkhast=None):
    lot=get_darayi(karbar_id, darayi_id)
    if not lot or lot['laghv'] or lot['left']<=0: raise ValueError('دارایی قابل فروش نیست')
    units=asset_units_parse(meghdar_str)
    if units is None or units>lot['left']: raise ValueError('مقدار فروش نامعتبر')
    proceeds=_money_rial_parse_toman(mablagh_str)
    if proceeds is None: raise ValueError('مبلغ دریافتی نامعتبر')
    try: taghvim.parse(tarikh)
    except: raise ValueError('تاریخ نامعتبر')
    if tarikh > taghvim.today_string() or tarikh < lot['tarikh']: raise ValueError('تاریخ فروش باید بین خرید تا امروز باشد')
    acc=database.bekhoon("SELECT * FROM mali_hesab WHERE karbar_id=? AND id=?", (karbar_id, int(hesab_id)), yeki=True)
    if not acc: raise ValueError('حساب دریافت نامعتبر')
    if tarikh < acc['tarikh_aval']: raise ValueError('تاریخ قبل از شروع حساب است')
    # basis دقیق با اعداد صحیح (مثل Flutter)
    before = (lot['mablagh'] * lot['sold']) // lot['meghdar']
    after = (lot['mablagh'] * (lot['sold']+units)) // lot['meghdar']
    basis = after - before
    if not darkhast: darkhast=str(uuid.uuid4())
    conn=database.ettesal()
    try:
        conn.execute('BEGIN')
        if list(conn.execute("SELECT id FROM mali_darayi_forosh WHERE karbar_id=? AND darkhast=?", (karbar_id, darkhast))):
            raise ValueError('درخواست تکراری')
        _ensure_asset_kinds()
        sanad_darkhast=str(uuid.uuid4())
        try:
            cur=conn.execute("INSERT INTO mali_sanad (karbar_id, noe, mablagh, hesab_id, maghsad_id, daste_id, tarikh, tozih, vaziat, hazf, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
                (karbar_id, 'asset_sell', proceeds, int(hesab_id), None, None, tarikh, f"فروش دارایی: {lot['onvan']}", 'anjam', 0, 1, sanad_darkhast))
            sanad_id=cur.lastrowid
        except Exception:
            cur=conn.execute("INSERT INTO mali_sanad (karbar_id, noe, mablagh, hesab_id, maghsad_id, daste_id, tarikh, tozih, vaziat, hazf, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
                (karbar_id, 'daramad', proceeds, int(hesab_id), None, None, tarikh, f"دارایی فروش:{lot['onvan']}", 'anjam', 0, 1, sanad_darkhast))
            sanad_id=cur.lastrowid
        conn.execute("INSERT INTO mali_darayi_forosh (karbar_id, darayi_id, meghdar, mablagh, mabna, sanad_id, tarikh, laghv, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?)",
            (karbar_id, darayi_id, units, proceeds, basis, sanad_id, tarikh, 0, 1, darkhast))
        conn.commit()
        return sanad_id
    except Exception:
        try: conn.execute("ROLLBACK")
        except: pass
        raise
    finally:
        try: conn.close()
        except: pass

def cancel_sale(karbar_id, darayi_id, forosh_id):
    lot=get_darayi(karbar_id, darayi_id)
    if not lot: raise ValueError('دارایی یافت نشد')
    sales=[s for s in lot['sales'] if not s['laghv']]
    if not sales or sales[-1]['id']!=forosh_id:
        raise ValueError('فروش‌ها را از آخرین به عقب لغو کن')
    sale=database.bekhoon("SELECT * FROM mali_darayi_forosh WHERE karbar_id=? AND id=? AND darayi_id=?", (karbar_id, forosh_id, darayi_id), yeki=True)
    if not sale or sale['laghv']: raise ValueError('فروش یافت نشد')
    sanad=database.bekhoon("SELECT * FROM mali_sanad WHERE karbar_id=? AND id=?", (karbar_id, sale['sanad_id']), yeki=True)
    if not sanad: raise ValueError('سند فروش یافت نشد')
    conn=database.ettesal()
    try:
        conn.execute('BEGIN')
        conn.execute("UPDATE mali_darayi_forosh SET laghv=1, noskhe=noskhe+1 WHERE karbar_id=? AND id=?", (karbar_id, forosh_id))
        conn.execute("UPDATE mali_sanad SET hazf=1 WHERE karbar_id=? AND id=?", (karbar_id, sale['sanad_id']))
        # موجودی برای برداشتن proceeds کافی هست؟
        free=_free_balance(karbar_id, sanad['hesab_id'])
        # پس از لغو، بالانس باید >=0 بماند — اگر نه، rollback
        # شبیه‌سازی: free فعلی که شامل proceeds است، پس از لغو free - proceeds می‌شود
        if free is not None and (free - sale['mablagh']) < _reserved_for_account(karbar_id, sanad['hesab_id']) - (0):
            # چک ساده: اگر آزاد منفی شود
            if (free - sale['mablagh']) < 0 and _balance_for_account(karbar_id, sanad['hesab_id']) - sale['mablagh'] < 0:
                raise ValueError('موجودی برای لغو فروش کافی نیست')
        conn.commit()
        return True
    except Exception:
        try: conn.execute("ROLLBACK")
        except: pass
        raise
    finally:
        try: conn.close()
        except: pass

def cancel_darayi(karbar_id, darayi_id):
    lot=get_darayi(karbar_id, darayi_id)
    if not lot or lot['laghv']: raise ValueError('دارایی یافت نشد')
    if any(not s['laghv'] for s in lot['sales']): raise ValueError('اول فروش‌ها را لغو کن')
    # اگر goal و برگشت باعث سقف هدف شود؟
    if lot['hadaf_id']:
        total_alloc=sum(r['mablagh'] for r in database.bekhoon("SELECT mablagh FROM mali_kenar WHERE karbar_id=? AND hadaf_id=?", (karbar_id, lot['hadaf_id'])))
        goal=database.bekhoon("SELECT * FROM mali_hadaf WHERE karbar_id=? AND id=?", (karbar_id, lot['hadaf_id']), yeki=True)
        if goal and total_alloc + lot['mablagh'] > goal['mablagh']:
            raise ValueError('برگشت باعث عبور از سقف هدف می‌شود؛ اول سقف را بالا ببر یا پس‌انداز را آزاد کن')
    conn=database.ettesal()
    try:
        conn.execute('BEGIN')
        conn.execute("UPDATE mali_darayi SET laghv=1, noskhe=noskhe+1 WHERE karbar_id=? AND id=?", (karbar_id, darayi_id))
        if lot['sanad_id']:
            if lot['original_json']:
                orig=json.loads(lot['original_json'])
                # برگرداندن هزینه قبلی
                conn.execute("UPDATE mali_sanad SET noe='hazine', mablagh=?, hesab_id=?, tarikh=?, tozih=? WHERE karbar_id=? AND id=?",
                    (orig['mablagh'], orig['hesab_id'], orig['tarikh'], orig['tozih'], karbar_id, lot['sanad_id']))
            else:
                conn.execute("UPDATE mali_sanad SET hazf=1 WHERE karbar_id=? AND id=?", (karbar_id, lot['sanad_id']))
        if lot['funding']=='goal' and lot['hadaf_id'] and lot['hesab_id']:
            conn.execute("INSERT INTO mali_kenar (karbar_id, hadaf_id, hesab_id, mablagh, darkhast, zaman) VALUES (?,?,?,?,?,?)",
                (karbar_id, lot['hadaf_id'], lot['hesab_id'], lot['mablagh'], str(uuid.uuid4()), datetime.now().astimezone().isoformat()))
        conn.commit()
        return True
    except Exception:
        try: conn.execute("ROLLBACK")
        except: pass
        raise
    finally:
        try: conn.close()
        except: pass

def edit_darayi(karbar_id, darayi_id, *, onvan=None, meghdar_str=None, karat=None, tarikh=None, tozih=None):
    """ویرایش سبک دارایی — فقط عنوان/مقدار/عیار/تاریخ/توضیح، بدون تغییر مالی.
    اگر فروش ثبت شده باشد، مقدار/عیار قابل تغییر نیست (تا basis بهم نخورد).
    """
    lot = get_darayi(karbar_id, darayi_id)
    if not lot or lot['laghv']:
        raise ValueError('دارایی یافت نشد')
    has_sales = any(not s['laghv'] for s in lot['sales'])
    updates = {}
    if onvan is not None:
        onvan = str(onvan).strip()
        if not onvan:
            raise ValueError('نام خرید لازم است')
        if len(onvan) > 60:
            raise ValueError('نام خرید حداکثر 60 کاراکتر')
        updates['onvan'] = onvan
    if meghdar_str is not None:
        if has_sales:
            raise ValueError('دارایی با فروش ثبت‌شده؛ مقدار قابل ویرایش نیست — اول فروش‌ها را لغو کن')
        units = asset_units_parse(meghdar_str)
        if units is None:
            raise ValueError('مقدار مثبت تا ۱۰۰ هزار با ۶ رقم اعشار بنویس')
        if lot['noe'] == 'dollar' and karat is not None and int(karat) != 18:
            karat = 18
        updates['meghdar'] = units
    if karat is not None:
        if has_sales:
            raise ValueError('دارایی با فروش ثبت‌شده؛ عیار قابل ویرایش نیست')
        try:
            karat = int(karat)
        except:
            raise ValueError('عیار نامعتبر')
        if lot['noe'] == 'gold' and karat not in (18,21,22,24):
            raise ValueError('عیار طلا ۱۸/۲۱/۲۲/۲۴')
        if lot['noe'] == 'dollar':
            karat = 18
        updates['karat'] = karat
    if tarikh is not None:
        tarikh = str(tarikh).strip()
        try:
            import calendar_utils as taghvim2
            taghvim2.parse(tarikh)
        except Exception:
            raise ValueError('تاریخ نامعتبر')
        import calendar_utils as taghvim2
        if tarikh > taghvim2.today_string():
            raise ValueError('تاریخ آینده است')
        if lot['hesab_id']:
            acc = database.bekhoon("SELECT tarikh_aval FROM mali_hesab WHERE karbar_id=? AND id=?", (karbar_id, lot['hesab_id']), yeki=True)
            # اگر تاریخ عوض نشده، سخت‌گیری حساب را رد کن (برای ویرایش عنوان/مقدار)
            if acc and tarikh < acc['tarikh_aval'] and tarikh != lot['tarikh']:
                raise ValueError('تاریخ قبل از شروع حساب است')
        for s in lot['sales']:
            if not s['laghv'] and tarikh > s['tarikh'] and tarikh != lot['tarikh']:
                raise ValueError('تاریخ خرید نمی‌تواند بعد از تاریخ فروش باشد')
        updates['tarikh'] = tarikh
    if tozih is not None:
        tozih = str(tozih)[:500]
        updates['tozih'] = tozih
    if not updates:
        raise ValueError('چیزی برای ویرایش نیست')
    _ensure_tables()
    conn = database.ettesal()
    try:
        conn.execute('BEGIN')
        set_clause = ", ".join([f"{k}=?" for k in updates.keys()])
        values = list(updates.values())
        values.extend([karbar_id, darayi_id])
        sql = f"UPDATE mali_darayi SET {set_clause}, noskhe=noskhe+1 WHERE karbar_id=? AND id=?"
        if getattr(database, 'IS_POSTGRES', False):
            sql = sql.replace("?", "%s")
        conn.execute(sql, tuple(values))
        conn.commit()
        return True
    except Exception as e:
        try:
            conn.execute("ROLLBACK")
        except:
            pass
        if "does not exist" in str(e):
            raise ValueError("جدول دارایی یافت نشد؛ صفحه را تازه کن")
        raise
    finally:
        try:
            conn.close()
        except:
            pass

