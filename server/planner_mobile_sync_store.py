from __future__ import annotations

import hashlib
import json
import math
import re
import sqlite3
import time
from contextlib import contextmanager
from pathlib import Path


MAX_INTEGER = 9007199254740991
MAX_RECORD_BYTES = 4 * 1024 * 1024
MAX_BATCH_BYTES = 8 * 1024 * 1024
MAX_WRITES = 100

_KEY = re.compile(
    r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,159}",
    re.ASCII,
)


class MobileSyncError(Exception):
    def __init__(self, status, code):
        super().__init__(code)
        self.status = status
        self.code = code


def _key(value):
    if (
        not isinstance(value, str)
        or not _KEY.fullmatch(value)
    ):
        raise MobileSyncError(
            400,
            "invalid_identifier",
        )

    return value


def _integer(value):
    if (
        type(value) is not int
        or not 0 <= value <= MAX_INTEGER
    ):
        raise MobileSyncError(
            400,
            "invalid_revision",
        )

    return value


def _walk(value, depth=0):
    if depth > 50:
        raise MobileSyncError(
            400,
            "json_too_deep",
        )

    if value is None or type(value) in (str, bool):
        return

    if type(value) is int:
        if abs(value) > MAX_INTEGER:
            raise MobileSyncError(
                400,
                "unsafe_number",
            )
        return

    if type(value) is float:
        if (
            not math.isfinite(value)
            or abs(value) > MAX_INTEGER
        ):
            raise MobileSyncError(
                400,
                "unsafe_number",
            )
        return

    if type(value) is list:
        for item in value:
            _walk(item, depth + 1)
        return

    if (
        type(value) is dict
        and all(type(key) is str for key in value)
    ):
        for item in value.values():
            _walk(item, depth + 1)
        return

    raise MobileSyncError(
        400,
        "invalid_json_value",
    )


def _encoded(value):
    _walk(value)

    try:
        return json.dumps(
            value,
            ensure_ascii=False,
            sort_keys=True,
            separators=(",", ":"),
            allow_nan=False,
        ).encode("utf-8")
    except (
        ValueError,
        UnicodeError,
        RecursionError,
    ):
        raise MobileSyncError(
            400,
            "invalid_json_value",
        ) from None


def _record(row):
    try:
        data = json.loads(row["data_json"])
    except (ValueError, RecursionError):
        raise RuntimeError(
            "Stored sync record is invalid; "
            "do not reset it."
        ) from None

    if (
        type(data) is not dict
        or (row["deleted"] and data)
    ):
        raise RuntimeError(
            "Stored sync record is invalid; "
            "do not reset it."
        )

    return {
        "collection": row["collection"],
        "id": row["record_id"],
        "server_revision": row["revision"],
        "deleted": bool(row["deleted"]),
        "data": data,
    }


class MobileSyncStore:
    """The HTTP layer must supply an authenticated user ID.

    Never accept user_id from an untrusted request body.

    This database is separate from the original planner DB.

    Tombstones and mutation receipts are retained.
    """

    def __init__(self, database_path):
        self._path = Path(database_path).resolve()

        self._path.parent.mkdir(
            parents=True,
            exist_ok=True,
        )

        with self._connection() as db:
            db.execute("PRAGMA journal_mode=WAL")

            with db:
                db.execute("BEGIN IMMEDIATE")

                version = db.execute(
                    "PRAGMA user_version"
                ).fetchone()[0]

                if version not in (0, 1):
                    raise RuntimeError(
                        "Unsupported sync database version."
                    )

                if version == 0:
                    tables = db.execute(
                        "SELECT name FROM sqlite_master "
                        "WHERE type='table' "
                        "AND name NOT LIKE 'sqlite_%'"
                    ).fetchall()

                    if tables:
                        raise RuntimeError(
                            "Refusing to reuse a nonempty "
                            "foreign database."
                        )

                    db.execute(
                        "CREATE TABLE sync_accounts ("
                        "user_id TEXT PRIMARY KEY, "
                        "revision INTEGER NOT NULL "
                        "CHECK(revision>=0 AND "
                        "revision<=9007199254740991))"
                    )

                    db.execute(
                        "CREATE TABLE sync_records ("
                        "user_id TEXT NOT NULL, "
                        "collection TEXT NOT NULL, "
                        "record_id TEXT NOT NULL, "
                        "revision INTEGER NOT NULL "
                        "CHECK(revision>=1 AND "
                        "revision<=9007199254740991), "
                        "deleted INTEGER NOT NULL "
                        "CHECK(deleted IN (0,1)), "
                        "data_json TEXT NOT NULL, "
                        "PRIMARY KEY("
                        "user_id,collection,record_id))"
                    )

                    db.execute(
                        "CREATE INDEX sync_record_revision "
                        "ON sync_records(user_id,revision)"
                    )

                    db.execute(
                        "CREATE TABLE sync_receipts ("
                        "user_id TEXT NOT NULL, "
                        "mutation_id TEXT NOT NULL, "
                        "request_hash TEXT NOT NULL, "
                        "status INTEGER NOT NULL, "
                        "response_json TEXT NOT NULL, "
                        "created INTEGER NOT NULL, "
                        "PRIMARY KEY(user_id,mutation_id))"
                    )

                    db.execute(
                        "PRAGMA user_version=1"
                    )

                db.execute(
                    "SELECT user_id,revision "
                    "FROM sync_accounts LIMIT 0"
                )

                db.execute(
                    "SELECT user_id,collection,record_id,"
                    "revision,deleted,data_json "
                    "FROM sync_records LIMIT 0"
                )

                db.execute(
                    "SELECT user_id,mutation_id,"
                    "request_hash,status,response_json,"
                    "created FROM sync_receipts LIMIT 0"
                )

    @contextmanager
    def _connection(self):
        db = sqlite3.connect(
            str(self._path),
            timeout=5,
            isolation_level=None,
        )

        db.row_factory = sqlite3.Row

        try:
            db.execute("PRAGMA busy_timeout=5000")
            db.execute("PRAGMA synchronous=FULL")
            yield db
        finally:
            db.close()

    def push(self, user_id, request):
        user_id = _key(user_id)

        if type(request) is not dict:
            raise MobileSyncError(
                400,
                "invalid_mutation",
            )

        canonical = _encoded(request)

        if len(canonical) > MAX_BATCH_BYTES:
            raise MobileSyncError(
                413,
                "batch_too_large",
            )

        # Freeze before validation and the DB transaction.
        request = json.loads(canonical)

        if set(request) != {
            "schema",
            "mutation_id",
            "writes",
        }:
            raise MobileSyncError(
                400,
                "invalid_mutation",
            )

        if (
            type(request["schema"]) is not int
            or request["schema"] != 1
        ):
            raise MobileSyncError(
                400,
                "invalid_schema",
            )

        mutation_id = _key(
            request["mutation_id"]
        )

        writes = request["writes"]

        if (
            type(writes) is not list
            or not 1 <= len(writes) <= MAX_WRITES
        ):
            raise MobileSyncError(
                400,
                "invalid_write_count",
            )

        fingerprint = hashlib.sha256(
            canonical
        ).hexdigest()

        seen = set()

        for write in writes:
            if (
                type(write) is not dict
                or set(write) != {
                    "collection",
                    "id",
                    "expected_revision",
                    "deleted",
                    "data",
                }
            ):
                raise MobileSyncError(
                    400,
                    "invalid_write",
                )

            identity = (
                _key(write["collection"]),
                _key(write["id"]),
            )

            if identity in seen:
                raise MobileSyncError(
                    400,
                    "duplicate_record",
                )

            seen.add(identity)

            _integer(
                write["expected_revision"]
            )

            if (
                type(write["deleted"]) is not bool
                or type(write["data"]) is not dict
            ):
                raise MobileSyncError(
                    400,
                    "invalid_record",
                )

            if write["deleted"] and write["data"]:
                raise MobileSyncError(
                    400,
                    "nonempty_tombstone",
                )

            if (
                len(_encoded(write["data"]))
                > MAX_RECORD_BYTES
            ):
                raise MobileSyncError(
                    413,
                    "record_too_large",
                )

        with self._connection() as db, db:
            db.execute("BEGIN IMMEDIATE")

            receipt = db.execute(
                "SELECT request_hash,status,response_json "
                "FROM sync_receipts "
                "WHERE user_id=? AND mutation_id=?",
                (user_id, mutation_id),
            ).fetchone()

            if receipt is not None:
                if (
                    receipt["request_hash"]
                    != fingerprint
                ):
                    raise MobileSyncError(
                        409,
                        "mutation_id_reused",
                    )

                return (
                    receipt["status"],
                    json.loads(
                        receipt["response_json"]
                    ),
                )

            db.execute(
                "INSERT INTO sync_accounts "
                "VALUES(?,0) "
                "ON CONFLICT(user_id) DO NOTHING",
                (user_id,),
            )

            revision = db.execute(
                "SELECT revision "
                "FROM sync_accounts WHERE user_id=?",
                (user_id,),
            ).fetchone()["revision"]

            conflicts = []

            for write in writes:
                row = db.execute(
                    "SELECT revision,deleted "
                    "FROM sync_records "
                    "WHERE user_id=? "
                    "AND collection=? "
                    "AND record_id=?",
                    (
                        user_id,
                        write["collection"],
                        write["id"],
                    ),
                ).fetchone()

                current = (
                    0 if row is None
                    else row["revision"]
                )

                if (
                    current
                    != write["expected_revision"]
                ):
                    conflicts.append({
                        "collection": write["collection"],
                        "id": write["id"],
                        "server_revision": current,
                        "deleted": (
                            None if row is None
                            else bool(row["deleted"])
                        ),
                    })

            if conflicts:
                status = 409

                response = {
                    "schema": 1,
                    "mutation_id": mutation_id,
                    "conflicts": conflicts,
                }
            else:
                if (
                    revision + len(writes)
                    > MAX_INTEGER
                ):
                    raise MobileSyncError(
                        507,
                        "revision_capacity",
                    )

                applied = []

                for write in writes:
                    revision += 1

                    db.execute(
                        "INSERT INTO sync_records "
                        "VALUES(?,?,?,?,?,?) "
                        "ON CONFLICT("
                        "user_id,collection,record_id"
                        ") DO UPDATE SET "
                        "revision=excluded.revision,"
                        "deleted=excluded.deleted,"
                        "data_json=excluded.data_json",
                        (
                            user_id,
                            write["collection"],
                            write["id"],
                            revision,
                            int(write["deleted"]),
                            _encoded(
                                write["data"]
                            ).decode("utf-8"),
                        ),
                    )

                    applied.append({
                        "collection": write["collection"],
                        "id": write["id"],
                        "server_revision": revision,
                    })

                db.execute(
                    "UPDATE sync_accounts "
                    "SET revision=? WHERE user_id=?",
                    (revision, user_id),
                )

                status = 200

                response = {
                    "schema": 1,
                    "mutation_id": mutation_id,
                    "applied": applied,
                }

            db.execute(
                "INSERT INTO sync_receipts "
                "VALUES(?,?,?,?,?,?)",
                (
                    user_id,
                    mutation_id,
                    fingerprint,
                    status,
                    _encoded(
                        response
                    ).decode("utf-8"),
                    int(time.time()),
                ),
            )

            return status, response

    def pull(
        self,
        user_id,
        cursor=0,
        limit=100,
    ):
        user_id = _key(user_id)
        cursor = _integer(cursor)

        if (
            type(limit) is not int
            or not 1 <= limit <= 100
        ):
            raise MobileSyncError(
                400,
                "invalid_page_limit",
            )

        with self._connection() as db, db:
            db.execute("BEGIN")

            head_row = db.execute(
                "SELECT revision "
                "FROM sync_accounts WHERE user_id=?",
                (user_id,),
            ).fetchone()

            head = (
                0 if head_row is None
                else head_row["revision"]
            )

            if cursor > head:
                raise MobileSyncError(
                    409,
                    "cursor_ahead",
                )

            rows = db.execute(
                "SELECT collection,record_id,revision,"
                "deleted,data_json FROM sync_records "
                "WHERE user_id=? AND revision>? "
                "ORDER BY revision LIMIT ?",
                (user_id, cursor, limit + 1),
            )

            records = []
            used = 2048
            next_cursor = cursor
            has_more = False

            for row in rows:
                record = _record(row)
                cost = len(_encoded(record)) + 1

                if (
                    len(records) >= limit
                    or used + cost > MAX_BATCH_BYTES
                ):
                    has_more = True
                    break

                records.append(record)
                used += cost
                next_cursor = row["revision"]

            return {
                "schema": 1,
                "cursor": next_cursor,
                "head": head,
                "has_more": has_more,
                "records": records,
            }