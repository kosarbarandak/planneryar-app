import os
_DATABASE_URL = os.environ.get("DATABASE_URL", "").strip()
_IS_PG = _DATABASE_URL.startswith("postgres")
if _IS_PG:
    try:
        import psycopg2, psycopg2.extras
    except ImportError:
        psycopg2 = None

import sqlite3
from config import DATABASE_PATH


def ettesal():
    conn = sqlite3.connect(DATABASE_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


def bekhoon(sql, params=(), yeki=False):
    if _IS_PG:
        try:
            import psycopg2, psycopg2.extras
            c = psycopg2.connect(_DATABASE_URL)
            cur = c.cursor(cursor_factory=psycopg2.extras.RealDictCursor)
            cur.execute(sql.replace("?", "%s"), params)
            rows = cur.fetchall()
            cur.close(); c.close()
            if yeki:
                return rows[0] if rows else None
            return rows
        except Exception as e:
            pass
    conn = ettesal()
    rows = conn.execute(sql, params).fetchall()
    conn.close()
    if yeki:
        return rows[0] if rows else None
    return rows


def benevis(sql, params=()):
    if _IS_PG:
        try:
            import psycopg2
            c = psycopg2.connect(_DATABASE_URL)
            cur = c.cursor()
            if sql.strip().upper().startswith("INSERT"):
                sql2 = sql.replace("?", "%s") + " RETURNING id"
                cur.execute(sql2, params)
                try:
                    r = cur.fetchone()
                    nid = r[0] if r else 0
                except:
                    nid = 0
                c.commit()
                cur.close(); c.close()
                return nid
            else:
                cur.execute(sql.replace("?", "%s"), params)
                c.commit()
                cur.close(); c.close()
                return 0
        except Exception as e:
            print(f"benevis pg err: {e}")
            pass
    conn = ettesal()
    cursor = conn.execute(sql, params)
    conn.commit()
    id_jadid = cursor.lastrowid
    conn.close()
    return id_jadid


NAGHSHE = """

CREATE TABLE IF NOT EXISTS karbaran (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    esm          TEXT    NOT NULL,
    nam_karbari  TEXT    NOT NULL UNIQUE,
    ramz_hash    TEXT    NOT NULL,
    tavallod     TEXT    DEFAULT '',
    tam          TEXT    DEFAULT 'dark',
    modir        INTEGER NOT NULL DEFAULT 0,
    faal         INTEGER NOT NULL DEFAULT 1,
    tarikh_sakht TEXT    NOT NULL
);

CREATE TABLE IF NOT EXISTS karha (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id    INTEGER NOT NULL,
    onvan        TEXT    NOT NULL,
    tarikh       TEXT    NOT NULL,
    mohem        INTEGER NOT NULL DEFAULT 0,
    anjam_shode  INTEGER NOT NULL DEFAULT 0,
    tartib       INTEGER NOT NULL DEFAULT 0,
    tarikh_sakht TEXT    NOT NULL,
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS adatha (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id   INTEGER NOT NULL,
    esm         TEXT    NOT NULL,
    rang        TEXT    DEFAULT '#7c5cff',
    hadaf_hafte INTEGER NOT NULL DEFAULT 7,
    faal        INTEGER NOT NULL DEFAULT 1,
    tartib      INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS dasteha (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    esm       TEXT    NOT NULL,
    rang      TEXT    NOT NULL DEFAULT '#7c5cff',
    tartib    INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS adat_tikha (
    id      INTEGER PRIMARY KEY AUTOINCREMENT,
    adat_id INTEGER NOT NULL,
    tarikh  TEXT    NOT NULL,
    FOREIGN KEY (adat_id) REFERENCES adatha (id) ON DELETE CASCADE,
    UNIQUE (adat_id, tarikh)
);

CREATE TABLE IF NOT EXISTS hadafha (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id    INTEGER NOT NULL,
    onvan        TEXT    NOT NULL,
    mohlat       TEXT    DEFAULT '',
    arshiv       INTEGER NOT NULL DEFAULT 0,
    tartib       INTEGER NOT NULL DEFAULT 0,
    tarikh_sakht TEXT    NOT NULL,
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS zirhadafha (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    hadaf_id    INTEGER NOT NULL,
    onvan       TEXT    NOT NULL,
    anjam_shode INTEGER NOT NULL DEFAULT 0,
    tartib      INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (hadaf_id) REFERENCES hadafha (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS barname_haftegi (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    rooz      INTEGER NOT NULL DEFAULT 0,
    shoroo    TEXT    NOT NULL DEFAULT '',
    payan     TEXT    DEFAULT '',
    onvan     TEXT    NOT NULL,
    makan     TEXT    DEFAULT '',
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS emtehanha (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    onvan     TEXT    NOT NULL,
    tarikh    TEXT    NOT NULL,
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS gharardadha (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    hafte     TEXT    NOT NULL,
    matn      TEXT    NOT NULL,
    natije    TEXT,
    UNIQUE (karbar_id, hafte),
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS tamarkozha (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    tarikh    TEXT    NOT NULL,
    daghighe  INTEGER NOT NULL,
    barchasb  TEXT    NOT NULL DEFAULT '',
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS roozhaye_azad (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    tarikh    TEXT    NOT NULL,
    noe       TEXT    NOT NULL,
    UNIQUE (karbar_id, tarikh),
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS vizhegiha (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    kelid     TEXT    NOT NULL,
    meghdar   INTEGER NOT NULL DEFAULT 1,
    UNIQUE (karbar_id, kelid),
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS hal_barchasbha (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    tarikh    TEXT    NOT NULL,
    goroh     TEXT    NOT NULL,
    barchasb  TEXT    NOT NULL,
    UNIQUE (karbar_id, tarikh, goroh, barchasb),
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS doreha (
    id        INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    shoroo    TEXT    NOT NULL,
    payan     TEXT    NOT NULL DEFAULT '',
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS hal_rooz (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id    INTEGER NOT NULL,
    tarikh       TEXT    NOT NULL,
    hal          INTEGER,
    khab         INTEGER,
    che_adami    TEXT    DEFAULT '',
    zehn_dargir  TEXT    DEFAULT '',
    tamam_shode  INTEGER NOT NULL DEFAULT 0,
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE,
    UNIQUE (karbar_id, tarikh)
);

CREATE TABLE IF NOT EXISTS monasebat (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id INTEGER NOT NULL,
    onvan TEXT NOT NULL,
    rooz INTEGER NOT NULL,
    mah INTEGER NOT NULL,
    saat TEXT NOT NULL DEFAULT '',
    FOREIGN KEY (karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS moroor_hafte (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    karbar_id    INTEGER NOT NULL,
    shanbe       TEXT    NOT NULL,
    khoob_bood   TEXT    DEFAULT '',
    bad_bood     TEXT    DEFAULT '',
    taghir_badi  TEXT    DEFAULT '',
    nomre        INTEGER DEFAULT 0,
    tarikh_sakht TEXT    NOT NULL,
    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE,
    UNIQUE (karbar_id, shanbe)
);

CREATE INDEX IF NOT EXISTS idx_karha ON karha (karbar_id, tarikh);
CREATE INDEX IF NOT EXISTS idx_adatha ON adatha (karbar_id);
CREATE INDEX IF NOT EXISTS idx_tikha ON adat_tikha (adat_id, tarikh);
CREATE INDEX IF NOT EXISTS idx_hal_rooz ON hal_rooz (karbar_id, tarikh);
CREATE INDEX IF NOT EXISTS idx_hal_barchasb ON hal_barchasbha (karbar_id, tarikh);
CREATE INDEX IF NOT EXISTS idx_hadafha ON hadafha (karbar_id);
CREATE INDEX IF NOT EXISTS idx_zirhadafha ON zirhadafha (hadaf_id);
CREATE INDEX IF NOT EXISTS idx_barname ON barname_haftegi (karbar_id, rooz);
CREATE INDEX IF NOT EXISTS idx_emtehanha ON emtehanha (karbar_id, tarikh);
"""


NAGHSHE += "\nCREATE TABLE IF NOT EXISTS mali_hesab (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n esm TEXT NOT NULL, noe TEXT NOT NULL CHECK(noe IN ('bank','naghd','kif','pasandaz')),\n aval INTEGER NOT NULL, tarikh_aval TEXT NOT NULL,\n UNIQUE(id,karbar_id), UNIQUE(karbar_id,esm),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE\n);\nCREATE TABLE IF NOT EXISTS mali_daste (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n esm TEXT NOT NULL, noe TEXT NOT NULL CHECK(noe IN ('daramad','hazine')),\n UNIQUE(id,karbar_id), UNIQUE(karbar_id,noe,esm),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE\n);\nCREATE TABLE IF NOT EXISTS mali_sanad (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n noe TEXT NOT NULL CHECK(noe IN ('daramad','hazine','enteghal')),\n mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),\n hesab_id INTEGER NOT NULL, maghsad_id INTEGER, daste_id INTEGER,\n tarikh TEXT NOT NULL, tozih TEXT NOT NULL DEFAULT '',\n vaziat TEXT NOT NULL CHECK(vaziat IN ('anjam','barname')),\n hazf INTEGER NOT NULL DEFAULT 0 CHECK(hazf IN (0,1)),\n noskhe INTEGER NOT NULL DEFAULT 1, darkhast TEXT NOT NULL,\n UNIQUE(karbar_id,darkhast),\n CHECK((noe='enteghal' AND maghsad_id IS NOT NULL AND hesab_id!=maghsad_id AND daste_id IS NULL)\n OR (noe!='enteghal' AND maghsad_id IS NULL)),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(hesab_id,karbar_id) REFERENCES mali_hesab(id,karbar_id),\n FOREIGN KEY(maghsad_id,karbar_id) REFERENCES mali_hesab(id,karbar_id),\n FOREIGN KEY(daste_id,karbar_id) REFERENCES mali_daste(id,karbar_id)\n);\nCREATE TABLE IF NOT EXISTS mali_roydad (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n noe TEXT NOT NULL, radif_id INTEGER NOT NULL, amal TEXT NOT NULL,\n ghabl TEXT NOT NULL, baad TEXT NOT NULL, zaman TEXT NOT NULL,\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE\n);\nCREATE INDEX IF NOT EXISTS idx_mali_sanad ON mali_sanad(karbar_id,tarikh);\n"


NAGHSHE += "CREATE TABLE IF NOT EXISTS mali_boodje (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, daste_id INTEGER NOT NULL,\n mablagh INTEGER NOT NULL CHECK(mablagh>0), az TEXT NOT NULL, ta TEXT NOT NULL,\n arshiv INTEGER NOT NULL DEFAULT 0,\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(daste_id,karbar_id) REFERENCES mali_daste(id,karbar_id)\n);\nCREATE TABLE IF NOT EXISTS mali_hadaf (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n esm TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0), mohlat TEXT NOT NULL DEFAULT '',\n arshiv INTEGER NOT NULL DEFAULT 0,\n UNIQUE(id,karbar_id), FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE\n);\nCREATE TABLE IF NOT EXISTS mali_kenar (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, hadaf_id INTEGER NOT NULL,\n hesab_id INTEGER NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh!=0), darkhast TEXT NOT NULL,\n zaman TEXT NOT NULL, UNIQUE(karbar_id,darkhast),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(hadaf_id,karbar_id) REFERENCES mali_hadaf(id,karbar_id),\n FOREIGN KEY(hesab_id,karbar_id) REFERENCES mali_hesab(id,karbar_id)\n);\nCREATE INDEX IF NOT EXISTS idx_mali_kenar ON mali_kenar(karbar_id,hesab_id,hadaf_id);\n"

NAGHSHE += "CREATE TABLE IF NOT EXISTS mali_bedehi (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, shakhs TEXT NOT NULL,\n noe TEXT NOT NULL CHECK(noe IN ('bedehi','talab')), mablagh INTEGER NOT NULL CHECK(mablagh>0),\n tarikh TEXT NOT NULL, mohlat TEXT NOT NULL DEFAULT '', tozih TEXT NOT NULL DEFAULT '',\n laghv INTEGER NOT NULL DEFAULT 0 CHECK(laghv IN(0,1)), mabda TEXT NOT NULL CHECK(mabda IN ('ghadimi','jadid')), hesab_id INTEGER,\n darkhast TEXT NOT NULL, UNIQUE(id,karbar_id), UNIQUE(karbar_id,darkhast),\n CHECK((mabda='jadid' AND hesab_id IS NOT NULL) OR (mabda='ghadimi' AND hesab_id IS NULL)),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(hesab_id,karbar_id) REFERENCES mali_hesab(id,karbar_id)\n);\nCREATE TABLE IF NOT EXISTS mali_ghest (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, bedehi_id INTEGER NOT NULL,\n mohlat TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0),\n FOREIGN KEY(bedehi_id,karbar_id) REFERENCES mali_bedehi(id,karbar_id),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE\n);\nCREATE TABLE IF NOT EXISTS mali_tasvie (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, bedehi_id INTEGER NOT NULL,\n hesab_id INTEGER NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0), tarikh TEXT NOT NULL,\n tozih TEXT NOT NULL DEFAULT '', darkhast TEXT NOT NULL, hazf INTEGER NOT NULL DEFAULT 0 CHECK(hazf IN(0,1)),\n noskhe INTEGER NOT NULL DEFAULT 1, UNIQUE(karbar_id,darkhast),\n FOREIGN KEY(bedehi_id,karbar_id) REFERENCES mali_bedehi(id,karbar_id),\n FOREIGN KEY(hesab_id,karbar_id) REFERENCES mali_hesab(id,karbar_id),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE\n);\nCREATE INDEX IF NOT EXISTS idx_mali_tasvie ON mali_tasvie(karbar_id,bedehi_id);\n"

NAGHSHE += "CREATE TABLE IF NOT EXISTS mali_tekrar (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n esm TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),\n avalin TEXT NOT NULL, fasele TEXT NOT NULL CHECK(fasele IN ('hafte','mah','sal')),\n daste_id INTEGER, tozih TEXT NOT NULL DEFAULT '', nobat INTEGER NOT NULL DEFAULT 0 CHECK(nobat>=0),\n tavaghof INTEGER NOT NULL DEFAULT 0 CHECK(tavaghof IN (0,1)), noskhe INTEGER NOT NULL DEFAULT 1,\n darkhast TEXT NOT NULL, UNIQUE(id,karbar_id), UNIQUE(karbar_id,darkhast),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(daste_id,karbar_id) REFERENCES mali_daste(id,karbar_id)\n);\nCREATE UNIQUE INDEX IF NOT EXISTS idx_mali_sanad_owner ON mali_sanad(id,karbar_id);\nCREATE TABLE IF NOT EXISTS mali_tekrar_nobat (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, tekrar_id INTEGER NOT NULL,\n nobat INTEGER NOT NULL, mohlat TEXT NOT NULL, amal TEXT NOT NULL CHECK(amal IN ('pardakht','rad')),\n sanad_id INTEGER, UNIQUE(karbar_id,tekrar_id,nobat),\n CHECK((amal='pardakht' AND sanad_id IS NOT NULL) OR (amal='rad' AND sanad_id IS NULL)),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(tekrar_id,karbar_id) REFERENCES mali_tekrar(id,karbar_id),\n FOREIGN KEY(sanad_id,karbar_id) REFERENCES mali_sanad(id,karbar_id)\n);\n"

NAGHSHE += "\nCREATE TABLE IF NOT EXISTS mali_bargasht (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n sanad_id INTEGER NOT NULL, hesab_id INTEGER NOT NULL,\n mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),\n tarikh TEXT NOT NULL, tozih TEXT NOT NULL DEFAULT '', darkhast TEXT NOT NULL,\n hazf INTEGER NOT NULL DEFAULT 0 CHECK(hazf IN (0,1)), noskhe INTEGER NOT NULL DEFAULT 1,\n UNIQUE(karbar_id,darkhast),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(sanad_id,karbar_id) REFERENCES mali_sanad(id,karbar_id),\n FOREIGN KEY(hesab_id,karbar_id) REFERENCES mali_hesab(id,karbar_id)\n);\nCREATE INDEX IF NOT EXISTS idx_mali_bargasht ON mali_bargasht(karbar_id,sanad_id,hazf);\n"

NAGHSHE += '\nCREATE TABLE IF NOT EXISTS mali_sahm (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, sanad_id INTEGER NOT NULL,\n daste_id INTEGER NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),\n UNIQUE(karbar_id,sanad_id,daste_id),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(sanad_id,karbar_id) REFERENCES mali_sanad(id,karbar_id),\n FOREIGN KEY(daste_id,karbar_id) REFERENCES mali_daste(id,karbar_id)\n);\n'

NAGHSHE += "\nCREATE TABLE IF NOT EXISTS mali_moshtarak (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n noe TEXT NOT NULL CHECK(noe IN ('man','digari')), sanad_id INTEGER,\n esm TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),\n sahm_man INTEGER NOT NULL CHECK(sahm_man>=0 AND sahm_man<=mablagh),\n daste_id INTEGER, tarikh TEXT NOT NULL, tozih TEXT NOT NULL DEFAULT '',\n laghv INTEGER NOT NULL DEFAULT 0 CHECK(laghv IN(0,1)), noskhe INTEGER NOT NULL DEFAULT 1,\n darkhast TEXT NOT NULL, asar TEXT NOT NULL,\n UNIQUE(id,karbar_id), UNIQUE(karbar_id,darkhast),\n CHECK((noe='man' AND sanad_id IS NOT NULL AND sahm_man<mablagh) OR (noe='digari' AND sanad_id IS NULL AND sahm_man>0)),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(sanad_id,karbar_id) REFERENCES mali_sanad(id,karbar_id),\n FOREIGN KEY(daste_id,karbar_id) REFERENCES mali_daste(id,karbar_id)\n);\nCREATE UNIQUE INDEX IF NOT EXISTS idx_moshtarak_active_source ON mali_moshtarak(karbar_id,sanad_id) WHERE laghv=0 AND sanad_id IS NOT NULL;\nCREATE TABLE IF NOT EXISTS mali_moshtarak_shakhs (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL, moshtarak_id INTEGER NOT NULL,\n shakhs TEXT NOT NULL, mablagh INTEGER NOT NULL CHECK(mablagh>0 AND mablagh<=1000000000000000),\n bedehi_id INTEGER NOT NULL, UNIQUE(karbar_id,bedehi_id), UNIQUE(karbar_id,moshtarak_id,shakhs),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(moshtarak_id,karbar_id) REFERENCES mali_moshtarak(id,karbar_id),\n FOREIGN KEY(bedehi_id,karbar_id) REFERENCES mali_bedehi(id,karbar_id)\n);\n"

NAGHSHE += "\nCREATE UNIQUE INDEX IF NOT EXISTS idx_tamarkoz_owner ON tamarkozha(id,karbar_id);\nCREATE TABLE IF NOT EXISTS tamarkoz_neshast (\n id INTEGER PRIMARY KEY AUTOINCREMENT, karbar_id INTEGER NOT NULL,\n darkhast TEXT NOT NULL, tamarkoz_id INTEGER NOT NULL,\n halat TEXT NOT NULL CHECK(halat IN ('makous','kornometr')),\n hadaf_noe TEXT NOT NULL CHECK(hadaf_noe IN ('','kar','adat','azad')), hadaf_id INTEGER,\n asar TEXT NOT NULL, UNIQUE(karbar_id,darkhast), UNIQUE(karbar_id,tamarkoz_id),\n FOREIGN KEY(karbar_id) REFERENCES karbaran(id) ON DELETE CASCADE,\n FOREIGN KEY(tamarkoz_id,karbar_id) REFERENCES tamarkozha(id,karbar_id)\n);\n"

def sakhtan_jadvalha():
    if _IS_PG and psycopg2 is not None:
        try:
            c = psycopg2.connect(_DATABASE_URL)
            c.autocommit = False
            cur = c.cursor()
            # NAGHSHE is sqlite syntax, for PG we run a PG-compatible version (same but without AUTOINCREMENT quirks)
            # Use sqlite-compatible exec via psycopg2 - most DDL works, replace AUTOINCREMENT
            pg_naghshe = NAGHSHE.replace("INTEGER PRIMARY KEY AUTOINCREMENT", "SERIAL PRIMARY KEY").replace("AUTOINCREMENT","")
            cur.execute(pg_naghshe)
            c.commit()
            cur.close(); c.close()
            return
        except Exception as e:
            print(f"sakhtan_jadvalha pg err: {e}", flush=True)
            try: c.close()
            except: pass
    conn = ettesal()
    conn.executescript(NAGHSHE)
    # Additive financial management fields; retain existing records and identifiers.
    for jadval in ("mali_hesab", "mali_daste"):
        names = {r["name"] for r in conn.execute("PRAGMA table_info(" + jadval + ")")}
        if "arshiv" not in names:
            conn.execute("ALTER TABLE " + jadval + " ADD COLUMN arshiv INTEGER NOT NULL DEFAULT 0 CHECK(arshiv IN (0,1))")
        if "noskhe" not in names:
            conn.execute("ALTER TABLE " + jadval + " ADD COLUMN noskhe INTEGER NOT NULL DEFAULT 1")
    for jadval in ("mali_boodje", "mali_hadaf"):
        names = {r["name"] for r in conn.execute("PRAGMA table_info(" + jadval + ")")}
        if "noskhe" not in names:
            conn.execute("ALTER TABLE " + jadval + " ADD COLUMN noskhe INTEGER NOT NULL DEFAULT 1")
    conn.executescript("CREATE TABLE IF NOT EXISTS period_alaem_delkhah (\n    id INTEGER PRIMARY KEY AUTOINCREMENT,\n    karbar_id INTEGER NOT NULL,\n    esm TEXT NOT NULL,\n    UNIQUE (karbar_id, esm),\n    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE\n);\nCREATE TABLE IF NOT EXISTS period_yaddasht (\n    karbar_id INTEGER NOT NULL,\n    tarikh TEXT NOT NULL,\n    matn TEXT NOT NULL DEFAULT '',\n    PRIMARY KEY (karbar_id, tarikh),\n    FOREIGN KEY (karbar_id) REFERENCES karbaran (id) ON DELETE CASCADE\n);\n")
    sotoonha = [r["name"] for r in conn.execute("PRAGMA table_info(karha)")]
    if "daste_id" not in sotoonha:
        conn.execute("ALTER TABLE karha ADD COLUMN daste_id INTEGER")
    if "jozeiat" not in sotoonha:
        conn.execute("ALTER TABLE karha ADD COLUMN jozeiat TEXT NOT NULL DEFAULT ''")
    sotoonhaye_hal = [r["name"] for r in conn.execute("PRAGMA table_info(hal_rooz)")]
    if "ab" not in sotoonhaye_hal:
        conn.execute("ALTER TABLE hal_rooz ADD COLUMN ab INTEGER")
    if "khab_keyfiat" not in sotoonhaye_hal:
        conn.execute("ALTER TABLE hal_rooz ADD COLUMN khab_keyfiat TEXT NOT NULL DEFAULT ''")
    if "khab_zohr" not in sotoonhaye_hal:
        conn.execute("ALTER TABLE hal_rooz ADD COLUMN khab_zohr REAL")
    if "khab_az" not in sotoonhaye_hal:
        conn.execute("ALTER TABLE hal_rooz ADD COLUMN khab_az TEXT NOT NULL DEFAULT ''")
    if "khab_ta" not in sotoonhaye_hal:
        conn.execute("ALTER TABLE hal_rooz ADD COLUMN khab_ta TEXT NOT NULL DEFAULT ''")
    if "zohr_az" not in sotoonhaye_hal:
        conn.execute("ALTER TABLE hal_rooz ADD COLUMN zohr_az TEXT NOT NULL DEFAULT ''")
    if "zohr_ta" not in sotoonhaye_hal:
        conn.execute("ALTER TABLE hal_rooz ADD COLUMN zohr_ta TEXT NOT NULL DEFAULT ''")
    conn.commit()
    conn.close()
