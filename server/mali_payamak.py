"""پیامک بانکی — پورت Python از planner_bank_sms_parser.dart + planner_sms_importer.dart
- هر پیام یک سند جدا (mali_payamak) با source_id UUID پایدار (sms.<uuid> in Flutter => source_id here)
- فقط برداشت/واریز واقعی وارد می‌شود؛ OTP و پیام‌های ناقص/ناموفق رد می‌شوند
- متن کامل پیامک هرگز به سرور خارجی نمی‌رود؛ فقط فیلدهای تراکنشی ذخیره می‌شوند
- دسته‌بندی دستی است؛ برنامه حدس نمی‌زند (category guess = هرگز)
- ویرایش همان رکورد را به‌روزرسانی می‌کند؛ رکورد جدید نمی‌سازد
- Windows/Web پیامک گوشی را مستقیم نمی‌خواند — فقط از طریق API/import دستی
"""
import re
import uuid
import database

# الگوهای Dart را عیناً نگه داشته‌ایم (فقط POSIX regex)
_OTP_RE = re.compile(r'رمز|گذرواژه|کد\s*(?:تایید|تأیید|ورود|فعال\s*سازی)|\botp\b|\bverification\b|\bpassword\b|\blogin\s+code\b', re.IGNORECASE)
_NOT_COMPLETED_RE = re.compile(r'ناموفق|نا\s+موفق|عدم|لغو|برگشت|سررسید|بدهی|مهلت|لطفا|لطفاً|پرداخت\s+کنید|واریز\s+کنید|خواهد\s+شد|در\s+انتظار')
_DEBIT_RE = re.compile(r'برداشت|خرید|پرداخت')
_CREDIT_RE = re.compile(r'واریز|واریزی')
_AMOUNT_RE = re.compile(r'(?:مبلغ|برداشت|واریزی|واریز|خرید|پرداخت)\s*[:：=\-]?\s*([0-9][0-9,٬، ]*)\s*(ریال|تومان)(?![آ-ی])')
_CARD_RE = re.compile(r'کارت\s*[:：]?\s*([0-9*Xx\- ]{4,30})')
_COMPLETED_RE = re.compile(r'برداشت|واریز|مانده|موجودی|انجام\s+شد|موفق')

_PERSIAN = '۰۱۲۳۴۵۶۷۸۹'
_ARABIC = '٠١٢٣٤٥٦٧٨٩'

def _normalize(text: str) -> str:
    buf = []
    for ch in text:
        if ch in _PERSIAN:
            buf.append(str(_PERSIAN.index(ch)))
        elif ch in _ARABIC:
            buf.append(str(_ARABIC.index(ch)))
        elif ord(ch) in (0x200c, 0x00a0):
            buf.append(' ')
        elif ord(ch) in (0x200e, 0x200f) or (0x202a <= ord(ch) <= 0x202e) or (0x2066 <= ord(ch) <= 0x2069):
            continue
        else:
            buf.append(ch)
    s = ''.join(buf)
    return s.replace('ي','ی').replace('ك','ک')

def _sender_key(s: str) -> str:
    return _normalize(s).strip().lower()

def _is_uuid(s: str) -> bool:
    try:
        u = uuid.UUID(s)
        return str(u).lower() == s.lower()
    except Exception:
        return False

def parse_bank_sms(*, source_id: str, sender: str, body: str, received_at_utc: str = "", allowed_senders=None):
    """هسته پارسر — خروجی: dict یا None اگر پشتیبانی نمی‌شود."""
    if not source_id or len(source_id) > 160 or '\x00' in source_id:
        return None
    if len(sender) > 200 or not body or len(body) > 16000:
        return None
    # allowed_senders: در Flutter اجباری است؛ در Python وب اگر ندهیم، هر فرستنده‌ای را می‌پذیریم ولی OTP/ناموفق باز رد می‌شود
    if allowed_senders is not None:
        keys = {_sender_key(str(s)) for s in allowed_senders if _sender_key(str(s))}
        if keys and _sender_key(sender) not in keys:
            return None
    norm = _normalize(body)
    if _OTP_RE.search(norm) or _NOT_COMPLETED_RE.search(norm):
        return None
    if not _COMPLETED_RE.search(norm):
        return None
    debit = bool(_DEBIT_RE.search(norm))
    credit = bool(_CREDIT_RE.search(norm))
    if debit == credit:
        return None
    amounts = set()
    for m in _AMOUNT_RE.finditer(norm):
        digits = re.sub(r'[,\u066c\u060c ]', '', m.group(1))
        if len(digits) > 16:
            return None
        try:
            raw = int(digits)
        except:
            return None
        mult = 10 if m.group(2) == 'تومان' else 1
        if raw <= 0 or raw > 1000000000000000 // mult:
            return None
        amounts.add(raw * mult)
    if len(amounts) != 1:
        return None
    card_last4 = None
    cards = set()
    for m in _CARD_RE.finditer(norm):
        card = re.sub(r'[\- ]', '', m.group(1))
        mm = re.search(r'[0-9]{4}$', card)
        suffix = mm.group(0) if mm else None
        if suffix and (len(card) == 4 or len(card) == 16):
            cards.add(suffix)
    if len(cards) == 1:
        card_last4 = next(iter(cards))
    direction = 'debit' if debit else 'credit'
    return dict(source_id=source_id.lower(), sender=sender.strip(), direction=direction, amount_rials=next(iter(amounts)), card_last4=card_last4)

# ---- عملیات پایگاه داده (atomic, idempotent) ----

def _ensure_allowed(karbar_id, hesab_id):
    if hesab_id is None:
        return True
    rows = database.bekhoon("SELECT id FROM mali_hesab WHERE karbar_id=? AND id=?", (karbar_id, hesab_id))
    return bool(rows)

def import_sms(karbar_id, *, source_id: str, sender: str, body: str, received_at_utc: str = "", allowed_senders=None, hesab_id=None, daste_id=None):
    """ورود یک پیامک با source_id پایدار UUID. تکراری => alreadyPresent بدون بازنویسی."""
    if not _is_uuid(source_id):
        raise ValueError('source_id باید UUID پایدار باشد')
    sid = source_id.lower()
    existing = database.bekhoon("SELECT * FROM mali_payamak WHERE karbar_id=? AND source_id=?", (karbar_id, sid), yeki=True)
    parsed = parse_bank_sms(source_id=sid, sender=sender, body=body, received_at_utc=received_at_utc, allowed_senders=allowed_senders)
    if parsed is None:
        return dict(kind='unsupported')
    if existing:
        # اگر قبلاً حذف شده، دوباره ظاهر نشود مگر کاربر بخواهد
        if existing['hazf']:
            return dict(kind='alreadyPresent', deleted=True, id=existing['id'])
        # اگر محتوای کلیدی فرق کرده، بازنویسی نکن
        if existing['sender'] != parsed['sender'] or existing['direction'] != parsed['direction'] or existing['mablagh'] != parsed['amount_rials'] or (existing['card_last4'] or '') != (parsed['card_last4'] or ''):
            raise ValueError('شناسه پیامک با محتوای متفاوتی قبلاً ذخیره شده؛ بازنویسی مجاز نیست')
        return dict(kind='alreadyPresent', deleted=False, id=existing['id'])
    # ذخیره اولیه بدون دسته/حساب — کاربر بعداً دستی دسته‌بندی می‌کند
    darkhast = f"sms.{sid}"
    try:
        nid = database.benevis(
            "INSERT INTO mali_payamak (karbar_id, source_id, sender, direction, mablagh, card_last4, received_at, hesab_id, daste_id, tozih, hidden, hazf, noskhe, darkhast) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
            (karbar_id, sid, parsed['sender'], parsed['direction'], parsed['amount_rials'], parsed['card_last4'] or '', received_at_utc or '', hesab_id, daste_id, '', 0, 0, 1, darkhast)
        )
    except Exception as e:
        # Race: ممکن است هم‌زمان وارد شده باشد
        dup = database.bekhoon("SELECT * FROM mali_payamak WHERE karbar_id=? AND source_id=?", (karbar_id, sid), yeki=True)
        if dup:
            return dict(kind='alreadyPresent', deleted=bool(dup['hazf']), id=dup['id'])
        raise
    return dict(kind='imported', id=nid)

def list_payamak(karbar_id, *, include_hidden=False, include_deleted=False):
    where = "karbar_id=?"
    params = [karbar_id]
    if not include_hidden:
        where += " AND hidden=0"
    if not include_deleted:
        where += " AND hazf=0"
    rows = database.bekhoon(f"SELECT * FROM mali_payamak WHERE {where} ORDER BY id DESC", tuple(params))
    return rows

def classify_payamak(karbar_id, payamak_id, *, daste_id=None, hesab_id=None, tozih="", hidden=None):
    """دسته‌بندی دستی — همان رکورد را ویرایش می‌کند، رکورد جدید نمی‌سازد؛ دسته حدس زده نمی‌شود."""
    row = database.bekhoon("SELECT * FROM mali_payamak WHERE karbar_id=? AND id=?", (karbar_id, payamak_id), yeki=True)
    if not row or row['hazf']:
        raise ValueError('پیامک یافت نشد')
    if daste_id is not None and daste_id != "":
        dc = database.bekhoon("SELECT id FROM mali_daste WHERE karbar_id=? AND id=?", (karbar_id, int(daste_id)))
        if not dc:
            raise ValueError('دسته معتبر نیست')
        daste_id = int(daste_id)
    else:
        daste_id = None
    if hesab_id is not None and hesab_id != "":
        hc = database.bekhoon("SELECT id FROM mali_hesab WHERE karbar_id=? AND id=?", (karbar_id, int(hesab_id)))
        if not hc:
            raise ValueError('حساب معتبر نیست')
        hesab_id = int(hesab_id)
    else:
        hesab_id = None
    # به‌روزرسانی اتمی همان ردیف
    hidden_val = row['hidden'] if hidden is None else (1 if hidden else 0)
    tozih = (tozih or "")[:500]
    database.benevis(
        "UPDATE mali_payamak SET daste_id=?, hesab_id=?, tozih=?, hidden=?, noskhe=noskhe+1 WHERE karbar_id=? AND id=?",
        (daste_id, hesab_id, tozih, hidden_val, karbar_id, payamak_id)
    )
    return database.bekhoon("SELECT * FROM mali_payamak WHERE karbar_id=? AND id=?", (karbar_id, payamak_id), yeki=True)

def toggle_hidden(karbar_id, payamak_id, hidden: bool):
    return classify_payamak(karbar_id, payamak_id, hidden=hidden)

def delete_or_restore(karbar_id, payamak_id, hazf: bool):
    row = database.bekhoon("SELECT * FROM mali_payamak WHERE karbar_id=? AND id=?", (karbar_id, payamak_id), yeki=True)
    if not row:
        raise ValueError('پیامک یافت نشد')
    database.benevis("UPDATE mali_payamak SET hazf=?, noskhe=noskhe+1 WHERE karbar_id=? AND id=?", (1 if hazf else 0, karbar_id, payamak_id))
    return True
