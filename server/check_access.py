"""Read-only look at the access store. Nothing is created or changed.

    cd C:\\P_project
    python check_access.py

    python check_access.py --data-dir C:\\P_project\\server_state

It prints each entitlement row and the last few access log lines, so the
question "did the app ask for an access document?" is answered by data,
not by guessing from a console window.
"""

from __future__ import annotations

import argparse
import sqlite3
from datetime import datetime, timezone
from pathlib import Path

STORE_FILENAME = "planner_access_v1.sqlite3"
DEFAULT_DIR = Path(__file__).resolve().parent / "server_state"


def stamp(value):
    if value in (None, "", 0):
        return "-"
    return datetime.fromtimestamp(float(value), tz=timezone.utc).strftime(
        "%Y-%m-%d %H:%M UTC"
    )


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Inspect the access store (read only, no writes)."
    )
    parser.add_argument("--data-dir", default=None)
    parser.add_argument("--log-lines", type=int, default=15)
    args = parser.parse_args(argv)

    folder = Path(args.data_dir).expanduser() if args.data_dir else DEFAULT_DIR
    path = folder / STORE_FILENAME

    print("store:", path)

    if not path.is_file():
        print("MISSING - no access store at that path.")
        return 2

    # mode=ro: this script can never write, not even a WAL sidecar.
    conn = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row

    try:
        rows = conn.execute(
            "SELECT account_id, kind, starts_at, ends_at, activated_at,"
            " revision, updated_at, note FROM access ORDER BY account_id"
        ).fetchall()
    except sqlite3.DatabaseError as error:
        print("UNREADABLE -", error)
        conn.close()
        return 3

    print()
    if not rows:
        print("No entitlement rows at all: nobody can get a document yet.")
    else:
        print("ACCOUNTS")
        for row in rows:
            print("-" * 62)
            print("  account_id :", row["account_id"])
            print("  kind       :", row["kind"])
            print("  starts_at  :", stamp(row["starts_at"]))
            print("  ends_at    :", stamp(row["ends_at"]))
            print("  activated  :", stamp(row["activated_at"]))
            print("  revision   :", row["revision"])
            print("  updated_at :", stamp(row["updated_at"]))
            if row["note"]:
                print("  note       :", row["note"])

    print()
    print("SIGNING KEYS")
    keys = conn.execute(
        "SELECT kid, status FROM key_registry ORDER BY status, kid"
    ).fetchall()
    for key in keys:
        print("  ", key["kid"], "-", key["status"])
    if not keys:
        print("   none")

    print()
    print(f"LAST {args.log_lines} ACCESS LOG LINES")
    log = conn.execute(
        "SELECT at, account_id, event, detail FROM access_log"
        " ORDER BY id DESC LIMIT ?",
        (args.log_lines,),
    ).fetchall()
    for line in log:
        detail = f" | {line['detail']}" if line["detail"] else ""
        print(
            f"  {stamp(line['at'])}  {line['account_id']}"
            f"  {line['event']}{detail}"
        )
    if not log:
        print("   none - the app has not asked for a document yet.")

    conn.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
