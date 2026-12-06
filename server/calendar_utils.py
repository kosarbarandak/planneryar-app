import jdatetime

WEEKDAY_NAMES = ["شنبه", "یک‌شنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنج‌شنبه", "جمعه"]
WEEKDAY_SHORT = ["ش", "ی", "د", "س", "چ", "پ", "ج"]

MONTH_NAMES = [
    "فروردین", "اردیبهشت", "خرداد", "تیر", "مرداد", "شهریور",
    "مهر", "آبان", "آذر", "دی", "بهمن", "اسفند",
]

PERSIAN_DIGITS = "۰۱۲۳۴۵۶۷۸۹"


def to_persian_digits(text):
    text = str(text)
    for index, digit in enumerate("0123456789"):
        text = text.replace(digit, PERSIAN_DIGITS[index])
    return text


def today():
    return jdatetime.date.today()


def today_string():
    return today().strftime("%Y-%m-%d")


def parse(date_string):
    year, month, day = (int(part) for part in date_string.split("-"))
    return jdatetime.date(year, month, day)


def weekday_index(date_obj=None):
    date_obj = date_obj or today()
    return date_obj.weekday()


def format_full(date_obj=None):
    date_obj = date_obj or today()
    weekday = WEEKDAY_NAMES[weekday_index(date_obj)]
    month = MONTH_NAMES[date_obj.month - 1]
    return f"{weekday} {to_persian_digits(date_obj.day)} {month} {to_persian_digits(date_obj.year)}"


def format_short(date_obj=None):
    date_obj = date_obj or today()
    return f"{to_persian_digits(date_obj.day)} {MONTH_NAMES[date_obj.month - 1]}"


def week_start(date_obj=None):
    date_obj = date_obj or today()
    return date_obj - jdatetime.timedelta(days=weekday_index(date_obj))


def week_dates(date_obj=None):
    start = week_start(date_obj)
    return [start + jdatetime.timedelta(days=offset) for offset in range(7)]


def week_range_label(date_obj=None):
    days = week_dates(date_obj)
    first, last = days[0], days[-1]
    if first.month == last.month:
        return (f"{to_persian_digits(first.day)} تا {to_persian_digits(last.day)} "
                f"{MONTH_NAMES[first.month - 1]}")
    return f"{format_short(first)} تا {format_short(last)}"


def days_in_month(year, month):
    if month <= 6:
        return 31
    if month <= 11:
        return 30
    return 30 if jdatetime.date(year, 1, 1).isleap() else 29


def month_grid(year=None, month=None):
    reference = today()
    year = year or reference.year
    month = month or reference.month

    first_day = jdatetime.date(year, month, 1)
    lead_blanks = first_day.weekday()
    total_days = days_in_month(year, month)

    cells = [None] * lead_blanks
    cells += [jdatetime.date(year, month, day) for day in range(1, total_days + 1)]
    while len(cells) % 7 != 0:
        cells.append(None)

    return [cells[i:i + 7] for i in range(0, len(cells), 7)]


def month_label(year=None, month=None):
    reference = today()
    year = year or reference.year
    month = month or reference.month
    return f"{MONTH_NAMES[month - 1]} {to_persian_digits(year)}"