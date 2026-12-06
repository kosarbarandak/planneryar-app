"""Manual expense refunds, never ordinary income; reversible and amount-capped."""
import database
import mali
import calendar_utils as taghvim


def _source(conn,uid,sid):
    row=conn.execute("SELECT * FROM mali_sanad WHERE karbar_id=? AND id=? AND hazf=0 AND noe='hazine' AND vaziat='anjam'",(uid,sid)).fetchone()
    if not row:raise ValueError('هزینه واقعی فعال پیدا نشد؛ دریافت برگشتی باید به یک هزینه ثبت شده وصل باشد')
    import mali_moshtarak
    if mali_moshtarak.peyda(conn,uid,sid):raise ValueError('این هزینه مشترک است؛ دریافت سهم افراد را از تسویه طلب ثبت کن، نه پول برگشتی')
    total=conn.execute('SELECT COALESCE(SUM(mablagh),0) AS n FROM mali_bargasht WHERE karbar_id=? AND sanad_id=? AND hazf=0',(uid,sid)).fetchone()['n']
    return row,row['mablagh']-total


def _validate(conn,uid,fields):
    mali.tarikh(fields['tarikh'])
    source,left=_source(conn,uid,fields['sanad_id'])
    if fields['mablagh']>left:raise ValueError('مبلغ برگشتی از بخش برنگشته هزینه اصلی بیشتر است')
    if fields['tarikh']<source['tarikh']:raise ValueError('تاریخ دریافت برگشتی نباید قبل از هزینه اصلی باشد')
    mali.faal(conn,uid,'hesab',fields['hesab_id'])
    account=conn.execute('SELECT tarikh_aval FROM mali_hesab WHERE karbar_id=? AND id=?',(uid,fields['hesab_id'])).fetchone()
    if fields['tarikh']<account['tarikh_aval']:raise ValueError('تاریخ برگشت نباید پیش از موجودی اولیه حساب دریافت باشد')


def sakhtan(uid,data):
    fields=dict(sanad_id=mali.shenase(data.get('sanad_id')),hesab_id=mali.shenase(data.get('hesab_id')),
        mablagh=mali.adad(data.get('mablagh')),tarikh=mali.tarikh(data.get('tarikh')),tozih=mali.matn(data.get('tozih',''),500))
    key=mali.matn(data.get('darkhast'),80,True)
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            old=conn.execute('SELECT * FROM mali_bargasht WHERE karbar_id=? AND darkhast=?',(uid,key)).fetchone()
            if old:
                if any(old[k]!=v for k,v in fields.items()):raise ValueError('این درخواست قبلا با اطلاعات دیگری ثبت شده است')
                return old['id']
            _validate(conn,uid,fields)
            rid=conn.execute('INSERT INTO mali_bargasht(karbar_id,darkhast,'+','.join(fields)+') VALUES('+','.join('?' for _ in range(len(fields)+2))+')',(uid,key,*fields.values())).lastrowid
            mali._event(conn,uid,'bargasht',rid,'sakhtan',None,fields)
            return rid
    finally:conn.close()


def taghir(uid,rid,revision,deleted):
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            row=conn.execute('SELECT * FROM mali_bargasht WHERE karbar_id=? AND id=?',(uid,rid)).fetchone()
            if not row or row['noskhe']!=mali.shenase(revision):raise ValueError('اطلاعات تغییر کرده یا پیدا نشد؛ صفحه را تازه کن')
            if bool(row['hazf'])==bool(deleted):raise ValueError('این عملیات قبلا انجام شده است')
            mali.faal(conn,uid,'hesab',row['hesab_id'])
            if not deleted:_validate(conn,uid,row)
            conn.execute('UPDATE mali_bargasht SET hazf=?,noskhe=noskhe+1 WHERE karbar_id=? AND id=?',(int(deleted),uid,rid))
            mali._event(conn,uid,'bargasht',rid,'hazf' if deleted else 'bazgardani',dict(row),dict(row,hazf=int(deleted),noskhe=row['noskhe']+1))
    finally:conn.close()


def radifha(uid,conn=None):
    own=conn is None;conn=conn or database.ettesal()
    try:
        sources=[dict(r) for r in conn.execute('SELECT * FROM mali_sanad WHERE karbar_id=?',(uid,))]
        refunds=[dict(r) for r in conn.execute('SELECT * FROM mali_bargasht WHERE karbar_id=? AND hazf=0 AND tarikh<=?',(uid,taghvim.today_string()))]
        import mali_taqsim
        _,projected=mali_taqsim.pakhsh(sources,mali_taqsim.radifha(uid,conn),refunds)
        return projected
    finally:
        if own:conn.close()


def gozaresh(uid):
    conn=database.ettesal()
    try:
        conn.execute('BEGIN')
        rows=[dict(r) for r in conn.execute('SELECT * FROM mali_bargasht WHERE karbar_id=? ORDER BY tarikh DESC,id DESC',(uid,))]
        costs=[dict(r) for r in conn.execute("SELECT * FROM mali_sanad WHERE karbar_id=? AND hazf=0 AND noe='hazine' AND vaziat='anjam' ORDER BY tarikh DESC,id DESC",(uid,))]
        import mali_moshtarak
        blocked={g['sanad_id'] for g in mali_moshtarak.radifha(uid,conn) if not g['laghv']}
        costs=[c for c in costs if c['id'] not in blocked]
        by_source={}
        for r in rows:
            if not r['hazf']:by_source[r['sanad_id']]=by_source.get(r['sanad_id'],0)+r['mablagh']
        for c in costs:
            c['bargasht']=by_source.get(c['id'],0)
            c['baghi']=c['mablagh']-c['bargasht']
        return dict(bargasht_ha=rows,hazineha=costs,jam=sum(r['mablagh'] for r in rows if not r['hazf']))
    finally:conn.close()
