"""Manual recurring expenses; no scheduler, automatic posting or bank access."""
from datetime import timedelta
import jdatetime
import json
import database
import mali
import calendar_utils as taghvim

FASELE = {'hafte':'هفتگی','mah':'ماهانه','sal':'سالانه'}


def mohlat(row, n=None):
    n = row['nobat'] if n is None else n
    first = taghvim.parse(row['avalin'])
    try:
        if row['fasele']=='hafte':
            day = first + timedelta(days=7*n)
        else:
            offset = (12 if row['fasele']=='sal' else 1)*n + first.month-1
            year, month = first.year+offset//12, offset%12+1
            day = jdatetime.date(year,month,min(first.day,taghvim.days_in_month(year,month)))
        return day.strftime('%Y-%m-%d')
    except (ValueError, OverflowError):
        raise ValueError('تاریخ نوبت بعدی خارج از محدوده است')


def sakhtan(uid, data):
    fields = dict(esm=mali.matn(data.get('esm'),60,True),mablagh=mali.adad(data.get('mablagh')),
        avalin=mali.tarikh(data.get('avalin'),future=True),fasele=data.get('fasele'),
        daste_id=mali.shenase(data['daste_id']) if data.get('daste_id') else None,
        tozih=mali.matn(data.get('tozih',''),500))
    if fields['fasele'] not in FASELE:raise ValueError('فاصله تکرار معتبر نیست')
    # Verify that advancing is possible before storing an unusable schedule.
    mohlat(dict(fields,nobat=1))
    key=mali.matn(data.get('darkhast'),80,True)
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            old=conn.execute('SELECT * FROM mali_tekrar WHERE karbar_id=? AND darkhast=?',(uid,key)).fetchone()
            if old:
                if any(old[k]!=v for k,v in fields.items()):raise ValueError('این درخواست قبلا با اطلاعات دیگری ثبت شده است')
                return old['id']
            if fields['daste_id'] is not None:
                mali.faal(conn,uid,'daste',fields['daste_id'])
                cat=conn.execute("SELECT id FROM mali_daste WHERE karbar_id=? AND id=? AND noe='hazine'",(uid,fields['daste_id'])).fetchone()
                if not cat:raise ValueError('دسته هزینه متعلق به این کاربر نیست')
            rid=conn.execute('INSERT INTO mali_tekrar(karbar_id,darkhast,'+','.join(fields)+') VALUES('+','.join('?' for _ in range(len(fields)+2))+')',(uid,key,*fields.values())).lastrowid
            mali._event(conn,uid,'tekrar',rid,'sakhtan',None,fields)
            return rid
    finally:conn.close()


def taghir(uid,data):
    rid=mali.shenase(data.get('rid'));revision=mali.shenase(data.get('noskhe'));action=data.get('amal')
    if action not in ('pardakht','rad','tavaghof','edame'):raise ValueError('عملیات معتبر نیست')
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            r=conn.execute('SELECT * FROM mali_tekrar WHERE karbar_id=? AND id=?',(uid,rid)).fetchone()
            if not r or r['noskhe']!=revision:raise ValueError('اطلاعات تغییر کرده یا پیدا نشد؛ صفحه را تازه کن')
            before=dict(r)
            if action in ('tavaghof','edame'):
                stop=int(action=='tavaghof')
                if not stop and r['daste_id'] is not None:mali.faal(conn,uid,'daste',r['daste_id'])
                if stop==r['tavaghof']:raise ValueError('این وضعیت قبلا اعمال شده است')
                conn.execute('UPDATE mali_tekrar SET tavaghof=?,noskhe=noskhe+1 WHERE id=?',(stop,rid))
            else:
                if r['tavaghof']:raise ValueError('ابتدا تکرار را دوباره فعال کن')
                due=mohlat(r);mohlat(r,r['nobat']+1)
                sid=None
                if action=='pardakht':
                    fields=mali._validated(conn,uid,dict(noe='hazine',vaziat='anjam',mablagh=data.get('mablagh'),
                        hesab_id=data.get('hesab_id'),daste_id=str(r['daste_id']) if r['daste_id'] else '',
                        tarikh=data.get('tarikh'),tozih=f"پرداخت تکراری: {r['esm']} | سررسید {due}"))
                    # Insert actual expense and consume occurrence in the SAME transaction.
                    # Stable occurrence key plus revision rejects retries and simultaneous clicks.
                    key=f"tekrar:{rid}:{r['nobat']}"
                    sid=conn.execute('INSERT INTO mali_sanad(karbar_id,darkhast,'+','.join(fields)+') VALUES('+','.join('?' for _ in range(len(fields)+2))+')',(uid,key,*fields.values())).lastrowid
                    mali._event(conn,uid,'sanad',sid,'sakhtan',None,fields)
                conn.execute('INSERT INTO mali_tekrar_nobat(karbar_id,tekrar_id,nobat,mohlat,amal,sanad_id) VALUES(?,?,?,?,?,?)',(uid,rid,r['nobat'],due,action,sid))
                conn.execute('UPDATE mali_tekrar SET nobat=nobat+1,noskhe=noskhe+1 WHERE id=?',(rid,))
            after=dict(conn.execute('SELECT * FROM mali_tekrar WHERE id=?',(rid,)).fetchone())
            mali._event(conn,uid,'tekrar',rid,action,before,after)
    finally:conn.close()


def virayesh(uid,data):
    """Change future defaults atomically, never old occurrences or their costs."""
    rid=mali.shenase(data.get('rid'));revision=mali.shenase(data.get('noskhe'))
    fields=dict(esm=mali.matn(data.get('esm'),60,True),mablagh=mali.adad(data.get('mablagh')),
        avalin=mali.tarikh(data.get('avalin'),future=True),fasele=data.get('fasele'),
        daste_id=mali.shenase(data['daste_id']) if data.get('daste_id') else None,
        tozih=mali.matn(data.get('tozih',''),500))
    if fields['fasele'] not in FASELE:raise ValueError('فاصله تکرار معتبر نیست')
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            row=conn.execute('SELECT * FROM mali_tekrar WHERE karbar_id=? AND id=?',(uid,rid)).fetchone()
            if not row or row['noskhe']!=revision:raise ValueError('برنامه تغییر کرده یا پیدا نشد؛ صفحه را تازه کن')
            used=row['nobat']>0 or conn.execute('SELECT id FROM mali_tekrar_nobat WHERE karbar_id=? AND tekrar_id=? LIMIT 1',(uid,rid)).fetchone() is not None
            if used and (fields['avalin']!=row['avalin'] or fields['fasele']!=row['fasele']):
                raise ValueError('پس از ثبت یا رد اولین نوبت، تاریخ شروع و فاصله ثابت می مانند؛ برای برنامه زمانی متفاوت، این تکرار را متوقف و برنامه تازه بساز')
            # Both current and next occurrences must remain representable.
            mohlat(dict(fields,nobat=row['nobat']));mohlat(dict(fields,nobat=row['nobat']+1))
            cat=fields['daste_id']
            if cat is not None:
                if cat!=row['daste_id'] or not row['tavaghof']:mali.faal(conn,uid,'daste',cat)
                if not conn.execute("SELECT id FROM mali_daste WHERE karbar_id=? AND id=? AND noe='hazine'",(uid,cat)).fetchone():raise ValueError('دسته هزینه معتبر نیست')
            if all(row[k]==v for k,v in fields.items()):raise ValueError('تغییری در اطلاعات برنامه نداده ای')
            conn.execute('UPDATE mali_tekrar SET '+','.join(k+'=?' for k in fields)+',noskhe=noskhe+1 WHERE karbar_id=? AND id=?',(*fields.values(),uid,rid))
            after=dict(conn.execute('SELECT * FROM mali_tekrar WHERE karbar_id=? AND id=?',(uid,rid)).fetchone())
            mali._event(conn,uid,'tekrar',rid,'virayesh',dict(row),after)
    finally:conn.close()


def gozaresh(uid):
    rows=[dict(r) for r in database.bekhoon('SELECT * FROM mali_tekrar WHERE karbar_id=? ORDER BY id DESC',(uid,))]
    today=taghvim.today();near=late=0
    history=[dict(r) for r in database.bekhoon('SELECT n.*,s.mablagh,s.hazf,s.tarikh,s.vaziat FROM mali_tekrar_nobat n LEFT JOIN mali_sanad s ON s.id=n.sanad_id AND s.karbar_id=n.karbar_id WHERE n.karbar_id=? ORDER BY n.id DESC',(uid,))]
    edits=[dict(e) for e in database.bekhoon("SELECT * FROM mali_roydad WHERE karbar_id=? AND noe='tekrar' AND amal='virayesh' ORDER BY id DESC",(uid,))]
    for e in edits:
        e['ghabl']=json.loads(e['ghabl']);e['baad']=json.loads(e['baad'])
    for r in rows:
        r['virayeshha']=[e for e in edits if e['radif_id']==r['id']]
        r['mohlat']=mohlat(r);r['rooz']=(taghvim.parse(r['mohlat'])-today).days
        r['savabegh']=[h for h in history if h['tekrar_id']==r['id']]
        if not r['tavaghof']:
            late+=r['rooz']<0;near+=0<=r['rooz']<=7
    return dict(tekrarha=rows,dir=late,nazdik=near,faal=sum(not r['tavaghof'] for r in rows),faseleha=FASELE)
