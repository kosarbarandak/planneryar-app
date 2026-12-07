"""Local Windows reminder runner. No web server, passwords or administrator required.

Run --barresi first. Installation and a visible test are explicit actions.
The OS may suppress banners; a successful call is NOT proof of display.
Daily claims are durable and made BEFORE asking Windows, avoiding retries
that could duplicate an uncertain delivery. This can skip a day after a crash.
"""
from __future__ import annotations

import argparse
import base64
from datetime import datetime, timedelta
import hashlib
import json
import os
from pathlib import Path
import platform
import sqlite3
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent
STATE = ROOT / "period_alan_state.db"
ONVAN = "یادآوری پلنر"
MATN = "یک یادآوری شخصی برایت آماده است. هر وقت فرصت داشتی پلنر را باز کن."


def now_local():
    return datetime.now().astimezone()


def powershell_script(script):
    """Never shell=True; encoded script avoids quoting and Unicode problems."""
    if platform.system() != "Windows":
        raise RuntimeError("این دستور فقط روی ویندوز اجرا می شود")
    exe = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32/WindowsPowerShell/v1.0/powershell.exe"
    if not exe.is_file():
        raise RuntimeError("Windows PowerShell پیدا نشد")
    code = base64.b64encode(script.encode("utf-16-le")).decode("ascii")
    result = subprocess.run(
        [str(exe), "-NoLogo", "-NoProfile", "-NonInteractive", "-EncodedCommand", code],
        capture_output=True, timeout=50,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    if result.returncode:
        # Do not persist output that may contain account information or paths.
        raise RuntimeError("اجرای دستور ویندوز ناموفق بود؛ دسترسی زمان بند یا محدودیت PowerShell را بررسی کن")
    return result


def matn_base64(value):
    return base64.b64encode(value.encode("utf-8")).decode("ascii")


def windows_notice():
    """Windows tray balloon; Windows may route it to Notification Center.

    Requires an interactive, unlocked/active Windows session. No clinic data
    is put in the notification, clipboard, command line or a log file.
    Do not call this from tests; inject a fake notifier into ejra instead.
    """
    script = r'''
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$title = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('TITLE64'))
$body = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('BODY64'))
$icon = New-Object System.Windows.Forms.NotifyIcon
try {
  $icon.Icon = [System.Drawing.SystemIcons]::Information
  $icon.Text = 'Planner'
  $icon.BalloonTipTitle = $title
  $icon.BalloonTipText = $body
  $icon.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
  $icon.Visible = $true
  $icon.ShowBalloonTip(10000)
  $until = [DateTime]::UtcNow.AddSeconds(15)
  while ([DateTime]::UtcNow -lt $until) {
    [System.Windows.Forms.Application]::DoEvents()
    Start-Sleep -Milliseconds 100
  }
} finally {
  $icon.Visible = $false
  $icon.Dispose()
}
'''
    powershell_script(script.replace("TITLE64", matn_base64(ONVAN)).replace("BODY64", matn_base64(MATN)))


def karbaran():
    import database
    # Opening a missing SQLite file would silently create a second database.
    if not Path(database.DATABASE_PATH).is_file():
        raise RuntimeError("دیتابیس برنامه پیدا نشد؛ اسکریپت را کنار app.py قرار بده")
    return database.bekhoon("SELECT id, nam_karbari, faal FROM karbaran ORDER BY id")


def entekhab_karbar(uid):
    users = [u for u in karbaran() if u["faal"]]
    if uid is not None:
        if not any(u["id"] == uid for u in users):
            raise RuntimeError("کاربر فعال با این شناسه پیدا نشد")
        return uid
    if len(users) != 1:
        raise RuntimeError("چند کاربر وجود دارد؛ اول --karbaran را اجرا کن، سپس --karbar را مشخص کن")
    return users[0]["id"]


def settings(uid):
    import tanzimat
    # Runner never calls Flask, rah_andazi, seed, or database migrations.
    return tanzimat.gereftan(uid)


def category(uid, pref, now):
    """Only predicted date, not symptoms/notes. Date uses Windows local time."""
    import jdatetime
    import period
    today = jdatetime.date.fromgregorian(date=now.date())
    cycles = period.hame(uid)
    if not cycles:
        return "roozane"
    last = cycles[0]["radif"]
    # Any ongoing recorded period suppresses the next-period reminder.
    if any(not d["radif"]["payan"] for d in cycles):
        return "roozane"
    predicted = jdatetime.datetime.strptime(last["shoroo"], "%Y-%m-%d").date() + timedelta(days=period.miangin_charkhe(uid))
    remaining = (predicted - today).days
    return "yadavari" if 0 <= remaining <= pref["period_yadavari"] else "roozane"


def eligibility(uid, now):
    if not any(u["id"] == uid and u["faal"] for u in karbaran()):
        return "karbar_ghayrefaal", None
    pref = settings(uid)
    if not pref["period"]:
        return "tracker_khamoosh", pref
    if not pref["period_alan"]:
        return "alan_khamoosh", pref
    if now.hour * 60 + now.minute < pref["period_saat"]:
        return "ghabl_az_saat", pref
    return "amade", pref


def state_connect(path=STATE):
    conn = sqlite3.connect(str(path), timeout=20)
    conn.execute("PRAGMA busy_timeout=20000")
    conn.execute("""CREATE TABLE IF NOT EXISTS alan_rooz (
        karbar_id INTEGER NOT NULL,
        tarikh TEXT NOT NULL,
        daste TEXT NOT NULL,
        vaziat TEXT NOT NULL,
        PRIMARY KEY (karbar_id, tarikh)
    )""")
    conn.commit()
    return conn


def claim(uid, date, kind, path=STATE):
    conn = state_connect(path)
    try:
        conn.execute("BEGIN IMMEDIATE")
        cur = conn.execute(
            "INSERT OR IGNORE INTO alan_rooz (karbar_id, tarikh, daste, vaziat) VALUES (?, ?, ?, 'darkhast')",
            (uid, date, kind),
        )
        conn.commit()
        return cur.rowcount == 1
    finally:
        conn.close()


def finish(uid, date, status, path=STATE):
    conn = state_connect(path)
    try:
        conn.execute("UPDATE alan_rooz SET vaziat = ? WHERE karbar_id = ? AND tarikh = ?", (status, uid, date))
        conn.commit()
    finally:
        conn.close()


def ejra(uid, now=None, notifier=None, path=STATE):
    now = now or now_local()
    status, pref = eligibility(uid, now)
    if status != "amade":
        return status
    kind = category(uid, pref, now)
    date = now.date().isoformat()
    if not claim(uid, date, kind, path):
        return "emrooz_ghablan_darkhast_shode"
    # Settings may have changed between reading preferences and acquiring claim.
    status, _ = eligibility(uid, now_local() if now is None else now)
    if status != "amade":
        finish(uid, date, "laghv", path)
        return "laghv"
    try:
        (notifier or windows_notice)()
    except Exception:
        finish(uid, date, "namovafagh", path)
        # No automatic retry: Windows might have accepted an uncertain request.
        return "namovafagh"
    finish(uid, date, "tahvil_be_windows", path)
    return "tahvil_be_windows"


def task_name(uid):
    # Same app/user has one task; other app copies/Windows accounts don't collide.
    fingerprint = str(ROOT) + "|" + os.environ.get("USERDOMAIN", "") + "|" + os.environ.get("USERNAME", "")
    digest = hashlib.sha256(fingerprint.encode("utf-8")).hexdigest()[:12]
    return f"PlannerLocalPeriod-{digest}-{uid}"


def python_exe():
    exe = Path(sys.executable)
    quiet = exe.with_name("pythonw.exe")
    return quiet if quiet.is_file() else exe


def task_xml(uid, sid, now=None):
    """Interactive user, no password, no elevation, no wake/forced power change."""
    now = now or now_local()
    ns = "http://schemas.microsoft.com/windows/2004/02/mit/task"
    ET.register_namespace("", ns)
    def add(parent, tag, text=None, **attrs):
        node = ET.SubElement(parent, "{" + ns + "}" + tag, attrs)
        if text is not None:
            node.text = text
        return node
    root = ET.Element("{" + ns + "}Task", {"version": "1.2"})
    reg = add(root, "RegistrationInfo")
    add(reg, "Description", "Planner local reminder. One daily request; browser independent.")
    triggers = add(root, "Triggers")
    timer = add(triggers, "CalendarTrigger")
    repetition = add(timer, "Repetition")
    add(repetition, "Interval", "PT1M")
    add(repetition, "Duration", "P1D")
    add(repetition, "StopAtDurationEnd", "false")
    add(timer, "StartBoundary", now.strftime("%Y-%m-%dT00:00:00"))
    add(timer, "Enabled", "true")
    daily = add(timer, "ScheduleByDay")
    add(daily, "DaysInterval", "1")
    logon = add(triggers, "LogonTrigger")
    add(logon, "Enabled", "true")
    add(logon, "UserId", sid)
    principals = add(root, "Principals")
    principal = add(principals, "Principal", id="Author")
    add(principal, "UserId", sid)
    add(principal, "LogonType", "InteractiveToken")
    add(principal, "RunLevel", "LeastPrivilege")
    conf = add(root, "Settings")
    add(conf, "MultipleInstancesPolicy", "IgnoreNew")
    add(conf, "DisallowStartIfOnBatteries", "false")
    add(conf, "StopIfGoingOnBatteries", "false")
    add(conf, "StartWhenAvailable", "true")
    add(conf, "RunOnlyIfNetworkAvailable", "false")
    add(conf, "IdleSettings")
    add(conf, "AllowStartOnDemand", "true")
    add(conf, "Enabled", "true")
    add(conf, "Hidden", "false")
    add(conf, "RunOnlyIfIdle", "false")
    add(conf, "WakeToRun", "false")
    add(conf, "ExecutionTimeLimit", "PT1M")
    add(conf, "Priority", "7")
    actions = add(root, "Actions", Context="Author")
    execute = add(actions, "Exec")
    add(execute, "Command", str(python_exe()))
    add(execute, "Arguments", '"' + str(Path(__file__).resolve()) + '" --ejra --karbar ' + str(uid))
    add(execute, "WorkingDirectory", str(ROOT))
    return ET.tostring(root, encoding="unicode", xml_declaration=False)


def nasb(uid):
    sid_result = powershell_script("[Console]::Write([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)")
    sid = sid_result.stdout.decode("ascii").strip()
    if not sid.startswith("S-1-") or not all(c.isdigit() or c in "S-" for c in sid):
        raise RuntimeError("شناسه نشست ویندوز معتبر نیست")
    xml64 = matn_base64(task_xml(uid, sid))
    name = task_name(uid)
    powershell_script(
        "$ErrorActionPreference = 'Stop'\n"
        "$xml = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('" + xml64 + "'))\n"
        "Register-ScheduledTask -TaskName '" + name + "' -Xml $xml -Force -ErrorAction Stop | Out-Null\n"
        "$t = Get-ScheduledTask -TaskName '" + name + "' -ErrorAction Stop\n"
        "if ($t.State -eq 'Disabled') { throw 'Task disabled' }"
    )
    return name


def hazf(uid):
    name = task_name(uid)
    powershell_script(
        "$ErrorActionPreference = 'Stop'\n"
        "$task = Get-ScheduledTask -TaskName '" + name + "' -ErrorAction SilentlyContinue\n"
        "if ($task) { Unregister-ScheduledTask -TaskName '" + name + "' -Confirm:$false -ErrorAction Stop }"
    )
    return name


def barresi(uid):
    now = now_local()
    status, pref = eligibility(uid, now)
    output = {
        "karbar_id": uid, "windows": platform.system() == "Windows",
        "saat_system": now.strftime("%Y-%m-%d %H:%M %z"),
        "vaziat": status, "task_name": task_name(uid),
        "saat_alan": f"{pref['period_saat'] // 60:02}:{pref['period_saat'] % 60:02}" if pref else None,
        "alan_ferestade_shod": False,
    }
    if STATE.is_file():
        # Read-only check never creates or migrates a database.
        conn = sqlite3.connect(STATE.resolve().as_uri() + "?mode=ro", uri=True)
        try:
            r = conn.execute("SELECT vaziat FROM alan_rooz WHERE karbar_id=? AND tarikh=?", (uid, now.date().isoformat())).fetchone()
            output["darkhast_emrooz"] = r[0] if r else None
        finally:
            conn.close()
    return output


def main():
    parser = argparse.ArgumentParser(description="اعلان محلی پلنر برای ویندوز")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--karbaran", action="store_true")
    group.add_argument("--barresi", action="store_true")
    group.add_argument("--nasb", action="store_true")
    group.add_argument("--hazf", action="store_true")
    group.add_argument("--azmayesh", action="store_true")
    group.add_argument("--ejra", action="store_true")
    parser.add_argument("--karbar", type=int)
    args = parser.parse_args()
    try:
        if args.karbaran:
            for u in karbaran():
                print(u["id"], u["nam_karbari"], "فعال" if u["faal"] else "غیرفعال")
            return 0
        # Removal must remain possible after the app user has been deactivated.
        if args.hazf and args.karbar is not None:
            uid = args.karbar
        else:
            uid = entekhab_karbar(args.karbar)
        if args.nasb:
            print("Task installed:", nasb(uid))
        elif args.hazf:
            print("Task removed:", hazf(uid))
        elif args.azmayesh:
            if platform.system() != "Windows":
                raise RuntimeError("نمایش آزمایشی فقط روی ویندوز ممکن است")
            # Counts toward the DAILY CAP and respects the switches, but not time.
            now = now_local()
            pref = settings(uid)
            if not pref["period"] or not pref["period_alan"]:
                print("اول ترکر و اعلان را در تنظیمات روشن کن")
                return 1
            # Explicit test uses the same ledger; no free repeated test banners.
            date = now.date().isoformat()
            if not claim(uid, date, "azmayesh"):
                print("امروز قبلا درخواست اعلان ثبت شده؛ اعلان دیگری ارسال نشد")
                return 0
            try:
                windows_notice()
            except Exception:
                finish(uid, date, "namovafagh")
                raise
            finish(uid, date, "tahvil_be_windows")
            print("درخواست آزمایشی به ویندوز داده شد؛ این درخواست سهم اعلان امروز را مصرف کرد")
        elif args.ejra:
            if platform.system() != "Windows":
                raise RuntimeError("اجرای اعلان فقط روی ویندوز ممکن است")
            status = ejra(uid)
            return 1 if status == "namovafagh" else 0
        else:
            print(json.dumps(barresi(uid), ensure_ascii=False, indent=2))
        return 0
    except Exception as err:
        if args.ejra:
            return 1  # Scheduled runs do not expose error text on screen.
        print("خطا:", str(err))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
