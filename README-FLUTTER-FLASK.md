# Planneryar — Flutter (Mobile) + Flask (Backend) — Synced

## معماری درست (همونی که خواستی)
**Flutter + Flask** — نه ظاهر ویندوزی برای موبایل

- **frontend-flutter/** → اپ فلاتر (یک کد، دو ظاهر جدا):
  - `lib/planner_ui_mobile.dart` → موبایل: عرض 760، 5 تب پایین (امروز/ماه/اهداف/پیشرفت/بیشتر)، جمله روز **داخل هدر**، بدون فوتر ثابت
  - `lib/planner_ui_desktop.dart` → ویندوز/دسکتاپ: عرض 1120، 8 تب بالا (همه تب‌ها باز، بدون «بیشتر»)، جمله روز **داخل فوتر ثابت**، هدر با تاریخ وسط
  - `lib/planner_ui.dart` → کانکتور: فقط عرض صفحه تصمیم می‌گیرد کدام شل رسم شود (`_desktop61 >=720px`)
  - بقیه 13 پارت (today/month/progress/goals/weekly/review/finance/period/challenge/settings...) بین هر دو مشترک

- **backend-flask/** → بک‌اند فلاتر نیست، **Flask (Python)** روی Render:
  - `app.py` + `database.py` + همه `mali*.py` `period*.py` ...
  - Postgres روی Render — **Single Source of Truth**
  - هر دو نسخه (موبایل و دسکتاپ) به یک API می‌زنند: `planner_api_client.dart` / `planner_sync_api.dart` / `planner_sync_coordinator.dart`

### ارتباط ویندوز ↔ موبایل
هر تغییری توی موبایل (تسک، عادت، مالی، پریود...) از طریق `planner_sync_coordinator` به Flask → Postgres می‌رود.
دسکتاپ هم همان DB را می‌خواند، پس **بلافاصله همان تغییر را می‌بیند** — بدون اینکه ظاهر موبایل شبیه ویندوز شود.

### چرا موبایل مثل ویندوز نیست؟
- موبایل: نویگیشن پایین، فشرده، جمله در هدر (مثل فایل 50 اصلی)
- دسکتاپ: نویگیشن بالا، عریض، جمله در فوتر ثابت (مثل 8 قالب Python با `.paeen`)
- هیچ کپی نیست — یک Library با دو `part` جدا

### دیپلوی
- Backend → GitHub `kosarbarandak/planneryar-app` → Render `planneryar-app.onrender.com` (Live)
- Frontend → `flutter build apk` / `flutter build windows` از `frontend-flutter/`

### چالش ۷۵ روزه
در این بیلد مطابق درخواست قبلی، «چالش» از منوی «بیشتر» موبایل حذف شده (مخفی). اگر حذف کامل بخواهی (حذف فایل + تب دسکتاپ) بگو تا v5 بسازم.
