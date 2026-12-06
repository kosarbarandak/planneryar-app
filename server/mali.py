"""Personal finance foundation. Integer toman; transfers never count as income/expense."""
import json
import re
from datetime import datetime
import database
import calendar_utils as taghvim

NOE = {'daramad': 'درآمد', 'hazine': 'هزینه', 'enteghal': 'انتقال'}
HESAB_NOE = {'bank': 'بانکی', 'naghd': 'نقدی', 'kif': 'کیف پول', 'pasandaz': 'پس انداز'}


def matn(value, limit, required=False):
    if not isinstance(value, str):
        raise ValueError('متن معتبر نیست')
    value = value.strip()
    if len(value) > limit or (required and not value):
        raise ValueError('طول متن معتبر نیست')
    return value


def adad(value, signed=False, zero=False):
    if isinstance(value, bool) or not isinstance(value, (str, int)):
        raise ValueError('مبلغ باید عدد صحیح تومان باشد')
    s = str(value).strip().translate(str.maketrans('۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩', '01234567890123456789'))
    if not re.fullmatch(r'-?(?:[0-9]+|[0-9]{1,3}(?:[,٬][0-9]{3})+)', s):
        raise ValueError('مبلغ باید عدد صحیح با جداکننده درست باشد')
    n = int(s.replace(',', '').replace('٬', ''))
    if abs(n) > 10**15 or (not signed and n < 0) or (not zero and n == 0):
        raise ValueError('مبلغ خارج از محدوده مجاز است')
    return n


def shenase(value):
    if isinstance(value, bool) or not re.fullmatch(r'[0-9]+', str(value)):
        raise ValueError('شناسه معتبر نیست')
    return int(value)


def tarikh(value, future=False):
    s = matn(value, 10, True).translate(str.maketrans('۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩', '01234567890123456789')).replace('/', '-')
    try:
        d = taghvim.parse(s)
    except Exception:
        raise ValueError('تاریخ شمسی معتبر نیست')
    if not future and d > taghvim.today():
        raise ValueError('ثبت انجام شده برای آینده ممکن نیست؛ حالت برنامه ریزی شده را انتخاب کن')
    return d.strftime('%Y-%m-%d')


def _event(conn, uid, kind, rid, action, before, after):
    conn.execute('INSERT INTO mali_roydad(karbar_id,noe,radif_id,amal,ghabl,baad,zaman) VALUES(?,?,?,?,?,?,?)',
                 (uid, kind, rid, action, json.dumps(before, ensure_ascii=False), json.dumps(after, ensure_ascii=False), datetime.now().astimezone().isoformat()))


def hesab_sakhtan(uid, data):
    name = matn(data.get('esm'), 60, True)
    kind = data.get('noe')
    if kind not in HESAB_NOE:
        raise ValueError('نوع حساب معتبر نیست')
    value = adad(data.get('aval', '0'), signed=True, zero=True)
    date = tarikh(data.get('tarikh_aval'))
    conn = database.ettesal()
    try:
        with conn:
            rid = conn.execute('INSERT INTO mali_hesab(karbar_id,esm,noe,aval,tarikh_aval) VALUES(?,?,?,?,?)', (uid,name,kind,value,date)).lastrowid
            _event(conn,uid,'hesab',rid,'sakhtan',None,dict(esm=name,noe=kind,aval=value,tarikh_aval=date))
        return rid
    finally:
        conn.close()


def daste_sakhtan(uid, data):
    name = matn(data.get('esm'),60,True)
    if data.get('noe') not in ('daramad','hazine'):
        raise ValueError('نوع دسته معتبر نیست')
    return database.benevis('INSERT INTO mali_daste(karbar_id,esm,noe) VALUES(?,?,?)',(uid,name,data['noe']))


def hesabha(uid):
    return [dict(r) for r in database.bekhoon('SELECT * FROM mali_hesab WHERE karbar_id=? ORDER BY id',(uid,))]


def dasteha(uid):
    return [dict(r) for r in database.bekhoon('SELECT * FROM mali_daste WHERE karbar_id=? ORDER BY noe,id',(uid,))]


def sanad(uid, sid):
    r = database.bekhoon('SELECT * FROM mali_sanad WHERE karbar_id=? AND id=?',(uid,sid),yeki=True)
    return dict(r) if r else None


def faal(conn, uid, kind, rid):
    if kind not in ('hesab','daste'):raise ValueError('نوع مرجع معتبر نیست')
    row=conn.execute('SELECT arshiv FROM mali_'+kind+' WHERE id=? AND karbar_id=?',(rid,uid)).fetchone()
    if not row or row['arshiv']:raise ValueError('حساب یا دسته بایگانی شده یا معتبر نیست؛ ابتدا آن را فعال کن')


def _validated(conn,uid,data):
    kind=data.get('noe');status=data.get('vaziat')
    if kind not in NOE or status not in ('anjam','barname'):
        raise ValueError('نوع یا وضعیت تراکنش معتبر نیست')
    amount=adad(data.get('mablagh'))
    date=tarikh(data.get('tarikh'),future=status=='barname')
    src=shenase(data.get('hesab_id'))
    dst=shenase(data.get('maghsad_id')) if kind=='enteghal' else None
    cat=shenase(data['daste_id']) if kind!='enteghal' and data.get('daste_id') else None
    if src==dst:
        raise ValueError('مبدا و مقصد انتقال باید متفاوت باشند')
    for aid in [src]+([dst] if dst is not None else []):
        a=conn.execute('SELECT * FROM mali_hesab WHERE id=? AND karbar_id=?',(aid,uid)).fetchone()
        if not a:
            raise ValueError('حساب متعلق به این کاربر نیست')
        faal(conn,uid,'hesab',aid)
        if date<a['tarikh_aval']:
            raise ValueError('تاریخ تراکنش نباید قبل از تاریخ موجودی اولیه حساب باشد')
    if cat is not None:
        faal(conn,uid,'daste',cat)
        c=conn.execute('SELECT * FROM mali_daste WHERE id=? AND karbar_id=?',(cat,uid)).fetchone()
        if not c or c['noe']!=kind:
            raise ValueError('دسته با نوع تراکنش یا کاربر تطابق ندارد')
    return dict(noe=kind,mablagh=amount,hesab_id=src,maghsad_id=dst,daste_id=cat,tarikh=date,tozih=matn(data.get('tozih',''),500),vaziat=status)


def sabt(uid,data,sid=None):
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            fields=_validated(conn,uid,data)
            if sid is None:
                key=matn(data.get('darkhast'),80,True)
                old=conn.execute('SELECT * FROM mali_sanad WHERE karbar_id=? AND darkhast=?',(uid,key)).fetchone()
                if old:
                    if any(old[k]!=v for k,v in fields.items()):
                        raise ValueError('این درخواست قبلا با اطلاعات دیگری ثبت شده است؛ فرم را دوباره باز کن')
                    return old['id']
                columns=','.join(fields)
                rid=conn.execute(f'INSERT INTO mali_sanad(karbar_id,darkhast,{columns}) VALUES({",".join("?" for _ in range(len(fields)+2))})',(uid,key,*fields.values())).lastrowid
                after=dict(conn.execute('SELECT * FROM mali_sanad WHERE id=?',(rid,)).fetchone())
                _event(conn,uid,'sanad',rid,'sakhtan',None,after)
                return rid
            before=conn.execute('SELECT * FROM mali_sanad WHERE id=? AND karbar_id=?',(sid,uid)).fetchone()
            if not before or before['hazf']:
                raise ValueError('تراکنش فعال پیدا نشد')
            faal(conn,uid,'hesab',before['hesab_id'])
            if before['maghsad_id'] is not None:faal(conn,uid,'hesab',before['maghsad_id'])
            revision=shenase(data.get('noskhe'))
            if before['noskhe']!=revision:
                raise ValueError('اطلاعات تغییر کرده؛ صفحه را تازه کن')
            import mali_moshtarak
            if mali_moshtarak.peyda(conn,uid,sid) and any(fields[k]!=before[k] for k in fields if k!='tozih'):
                raise ValueError('ابتدا هزینه مشترک را از بخش هزینه مشترک لغو کن؛ مشخصات مالی آن تا آن زمان ثابت است')
            split=conn.execute('SELECT id FROM mali_sahm WHERE karbar_id=? AND sanad_id=?',(uid,sid)).fetchone()
            if split and (fields['noe']!='hazine' or fields['vaziat']!='anjam' or fields['mablagh']!=before['mablagh'] or fields['daste_id']!=before['daste_id']):
                raise ValueError('برای تغییر مبلغ، نوع یا دسته اصلی هزینه تقسیم شده، ابتدا تقسیم را در بخش تقسیم هزینه بردار')
            refunds=list(conn.execute('SELECT mablagh,tarikh FROM mali_bargasht WHERE karbar_id=? AND sanad_id=? AND hazf=0',(uid,sid)))
            if refunds:
                if fields['noe']!='hazine' or fields['vaziat']!='anjam':raise ValueError('هزینه دارای برگشت فعال را نمی توان به درآمد، انتقال یا برنامه تغییر داد؛ ابتدا برگشت ها را لغو کن')
                if fields['mablagh']<sum(r['mablagh'] for r in refunds):raise ValueError('مبلغ هزینه نمی تواند کمتر از مجموع برگشت فعال باشد')
                if fields['tarikh']>min(r['tarikh'] for r in refunds):raise ValueError('تاریخ هزینه نباید بعد از اولین برگشت فعال باشد')
            conn.execute('UPDATE mali_sanad SET '+','.join(k+'=?' for k in fields)+',noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(*fields.values(),sid,uid))
            after=dict(conn.execute('SELECT * FROM mali_sanad WHERE id=?',(sid,)).fetchone())
            _event(conn,uid,'sanad',sid,'virayesh',dict(before),after)
            return sid
    finally:
        conn.close()


def hazf_bazgardani(uid,sid,revision,deleted):
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            before=conn.execute('SELECT * FROM mali_sanad WHERE id=? AND karbar_id=?',(sid,uid)).fetchone()
            if not before or before['noskhe']!=shenase(revision):
                raise ValueError('تراکنش پیدا نشد یا تغییر کرده؛ صفحه را تازه کن')
            if not deleted and before['daste_id'] is not None:faal(conn,uid,'daste',before['daste_id'])
            faal(conn,uid,'hesab',before['hesab_id'])
            if before['maghsad_id'] is not None:faal(conn,uid,'hesab',before['maghsad_id'])
            if bool(before['hazf'])==bool(deleted):
                raise ValueError('این عملیات قبلا انجام شده است')
            if not deleted:
                for part in conn.execute('SELECT daste_id FROM mali_sahm WHERE karbar_id=? AND sanad_id=?',(uid,sid)):
                    faal(conn,uid,'daste',part['daste_id'])
            import mali_moshtarak
            if mali_moshtarak.peyda(conn,uid,sid):raise ValueError('ابتدا ثبت هزینه مشترک را لغو کن؛ هزینه دارای سهم افراد را نمی توان حذف کرد')
            if deleted and conn.execute('SELECT id FROM mali_bargasht WHERE karbar_id=? AND sanad_id=? AND hazf=0',(uid,sid)).fetchone():
                raise ValueError('این هزینه برگشت فعال دارد؛ ابتدا برگشت های مربوط را لغو کن')
            conn.execute('UPDATE mali_sanad SET hazf=?,noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(int(deleted),sid,uid))
            after=dict(conn.execute('SELECT * FROM mali_sanad WHERE id=?',(sid,)).fetchone())
            _event(conn,uid,'sanad',sid,'hazf' if deleted else 'bazgardani',dict(before),after)
    finally:
        conn.close()


def gozaresh(uid,az,ta):
    az=tarikh(az,future=True);ta=tarikh(ta,future=True)
    if az>ta:raise ValueError('شروع بازه نباید بعد از پایان باشد')
    accounts=hesabha(uid);cats=dasteha(uid)
    allrows=[dict(r) for r in database.bekhoon('SELECT * FROM mali_sanad WHERE karbar_id=? ORDER BY tarikh DESC,id DESC',(uid,))]
    import mali_moshtarak
    shared=mali_moshtarak.radifha(uid)
    shared_map={g['sanad_id']:g for g in shared if not g['laghv'] and g['noe']=='man'}
    balances={a['id']:a['aval'] for a in accounts}
    income=expense=planned_in=planned_out=0
    today=taghvim.today_string()
    for r in allrows:
        if r['hazf']:continue
        n=r['mablagh']
        if r['vaziat']=='anjam' and r['tarikh']<=today:
            balances[r['hesab_id']]+=n if r['noe']=='daramad' else -n
            if r['noe']=='enteghal':balances[r['maghsad_id']]+=n
        if az<=r['tarikh']<=ta:
            if r['vaziat']=='anjam':
                if r['noe']=='daramad':income+=n
                if r['noe']=='hazine':expense+=shared_map[r['id']]['sahm_man'] if r['id'] in shared_map else n
            else:
                if r['noe']=='daramad':planned_in+=n
                if r['noe']=='hazine':planned_out+=n
    import mali_bedehi
    for aid,change in mali_bedehi.asare_hesab(uid).items():
        balances[aid]+=change
    import mali_bargasht
    refunds=mali_bargasht.radifha(uid)
    refunded=0
    for r in refunds:
        balances[r['hesab_id']]+=r['mablagh']
        if az<=r['tarikh']<=ta:refunded+=r['mablagh']
    expense+=sum(g['sahm_man'] for g in shared if not g['laghv'] and g['noe']=='digari' and az<=g['tarikh']<=ta)
    gross=expense;expense-=refunded
    by_source={}
    for r in refunds:by_source[r['sanad_id']]=by_source.get(r['sanad_id'],0)+r['mablagh']
    import mali_taqsim
    parts=mali_taqsim.radifha(uid)
    for row in allrows:
        row['moshtarak']=shared_map.get(row['id'])
        row['bargasht_total']=by_source.get(row['id'],0)
        row['sahm_ha']=[p for p in parts if p['sanad_id']==row['id']]
    for a in accounts:a['mandeh']=balances[a['id']]
    return dict(az=az,ta=ta,hesabha=accounts,dasteha=cats,hesab_map={a['id']:a['esm'] for a in accounts},daste_map={c['id']:c['esm'] for c in cats},sanadha=[r for r in allrows if az<=r['tarikh']<=ta],daramad=income,hazine=expense,hazine_kol=gross,bargasht_mablagh=refunded,ekhtelaf=income-expense,mandeh=sum(balances.values()),barname_daramad=planned_in,barname_hazine=planned_out)


def roydadha(uid,sid):
    return database.bekhoon("SELECT * FROM mali_roydad WHERE karbar_id=? AND noe IN ('sanad','taqsim') AND radif_id=? ORDER BY id DESC",(uid,sid))



def boodje_sakhtan(uid,data):
    selection=str(data.get('daste_id') or '').strip()
    new_name=matn(data.get('daste_jadid',''),60) if selection in ('','jadid') else ''
    if selection in ('','jadid') and not new_name:raise ValueError('دسته هزینه را انتخاب کن یا نام دسته جدید را بنویس')
    cat=shenase(selection) if not new_name else None
    amount=adad(data.get('mablagh'))
    start=tarikh(data.get('az'),future=True);end=tarikh(data.get('ta'),future=True)
    if start>end:raise ValueError('شروع بودجه نباید بعد از پایان باشد')
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            if new_name:
                existing=conn.execute("SELECT * FROM mali_daste WHERE karbar_id=? AND noe='hazine' AND esm=?",(uid,new_name)).fetchone()
                if existing:
                    if existing['arshiv']:raise ValueError('این دسته بایگانی شده است؛ از مدیریت حساب و دسته آن را فعال کن یا نام دیگری انتخاب کن')
                    cat=existing['id']
                else:
                    cat=conn.execute("INSERT INTO mali_daste(karbar_id,esm,noe) VALUES(?,?,'hazine')",(uid,new_name)).lastrowid
                    _event(conn,uid,'daste',cat,'sakhtan',None,dict(esm=new_name,noe='hazine'))
            c=conn.execute("SELECT id FROM mali_daste WHERE id=? AND karbar_id=? AND noe='hazine'",(cat,uid)).fetchone()
            if not c:raise ValueError('دسته هزینه معتبر نیست')
            faal(conn,uid,'daste',cat)
            if conn.execute('SELECT id FROM mali_boodje WHERE karbar_id=? AND daste_id=? AND arshiv=0 AND az<=? AND ta>=?',(uid,cat,end,start)).fetchone():
                raise ValueError('برای همین دسته بودجه با بازه همپوشان داری؛ ابتدا قبلی را بایگانی کن')
            rid=conn.execute('INSERT INTO mali_boodje(karbar_id,daste_id,mablagh,az,ta) VALUES(?,?,?,?,?)',(uid,cat,amount,start,end)).lastrowid
            _event(conn,uid,'boodje',rid,'sakhtan',None,dict(daste_id=cat,mablagh=amount,az=start,ta=end))
            return rid
    finally:conn.close()


def hadaf_sakhtan(uid,data):
    name=matn(data.get('esm'),60,True);amount=adad(data.get('mablagh'))
    deadline=tarikh(data['mohlat'],future=True) if data.get('mohlat','').strip() else ''
    conn=database.ettesal()
    try:
        with conn:
            rid=conn.execute('INSERT INTO mali_hadaf(karbar_id,esm,mablagh,mohlat) VALUES(?,?,?,?)',(uid,name,amount,deadline)).lastrowid
            _event(conn,uid,'hadaf',rid,'sakhtan',None,dict(esm=name,mablagh=amount,mohlat=deadline))
            return rid
    finally:conn.close()


def barname_gereftan(uid,kind,rid):
    if kind not in ('boodje','hadaf'):raise ValueError('نوع معتبر نیست')
    row=database.bekhoon('SELECT * FROM mali_'+kind+' WHERE karbar_id=? AND id=? AND arshiv=0',(uid,rid),yeki=True)
    return dict(row) if row else None


def barname_virayesh(uid,kind,data):
    if kind not in ('boodje','hadaf'):raise ValueError('نوع معتبر نیست')
    rid=shenase(data.get('rid'));revision=shenase(data.get('noskhe'))
    amount=adad(data.get('mablagh'))
    if kind=='boodje':
        fields=dict(mablagh=amount,az=tarikh(data.get('az'),future=True),ta=tarikh(data.get('ta'),future=True))
        if fields['az']>fields['ta']:raise ValueError('شروع بودجه نباید بعد از پایان باشد')
    else:
        fields=dict(esm=matn(data.get('esm'),60,True),mablagh=amount,
            mohlat=tarikh(data['mohlat'],future=True) if data.get('mohlat','').strip() else '')
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            row=conn.execute('SELECT * FROM mali_'+kind+' WHERE id=? AND karbar_id=? AND arshiv=0',(rid,uid)).fetchone()
            if not row or row['noskhe']!=revision:raise ValueError('اطلاعات تغییر کرده یا مورد فعال پیدا نشد؛ صفحه را تازه کن')
            if kind=='boodje':
                faal(conn,uid,'daste',row['daste_id'])
                if conn.execute('SELECT id FROM mali_boodje WHERE karbar_id=? AND daste_id=? AND id!=? AND arshiv=0 AND az<=? AND ta>=?',
                    (uid,row['daste_id'],rid,fields['ta'],fields['az'])).fetchone():
                    raise ValueError('بازه جدید با بودجه فعال دیگری از همین دسته همپوشانی دارد')
            else:
                reserved=conn.execute('SELECT COALESCE(SUM(mablagh),0) AS n FROM mali_kenar WHERE karbar_id=? AND hadaf_id=?',(uid,rid)).fetchone()['n']
                if amount<reserved:raise ValueError('مبلغ هدف نباید از پول تخصیص داده شده کمتر باشد؛ ابتدا بخشی از تخصیص را آزاد کن')
            if all(row[k]==v for k,v in fields.items()):raise ValueError('اطلاعات تغییری نکرده است')
            conn.execute('UPDATE mali_'+kind+' SET '+','.join(k+'=?' for k in fields)+',noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(*fields.values(),rid,uid))
            after=dict(conn.execute('SELECT * FROM mali_'+kind+' WHERE id=? AND karbar_id=?',(rid,uid)).fetchone())
            _event(conn,uid,kind,rid,'virayesh',dict(row),after)
    finally:conn.close()


def _mandeh_conn(conn,uid,aid):
    a=conn.execute('SELECT aval FROM mali_hesab WHERE id=? AND karbar_id=?',(aid,uid)).fetchone()
    if not a:raise ValueError('حساب معتبر نیست')
    balance=a['aval']
    for r in conn.execute("SELECT * FROM mali_sanad WHERE karbar_id=? AND hazf=0 AND vaziat='anjam' AND tarikh<=? AND (hesab_id=? OR maghsad_id=?)",(uid,taghvim.today_string(),aid,aid)):
        if r['hesab_id']==aid:balance+=r['mablagh'] if r['noe']=='daramad' else -r['mablagh']
        if r['maghsad_id']==aid:balance+=r['mablagh']
    import mali_bedehi
    refunded=conn.execute('SELECT COALESCE(SUM(mablagh),0) AS n FROM mali_bargasht WHERE karbar_id=? AND hesab_id=? AND hazf=0 AND tarikh<=?',(uid,aid,taghvim.today_string())).fetchone()['n']
    return balance + mali_bedehi.asare_hesab(uid,conn).get(aid,0) + refunded


def kenar_sabt(uid,data):
    goal=shenase(data.get('hadaf_id'));account=shenase(data.get('hesab_id'));n=adad(data.get('mablagh'))
    if data.get('jahat') not in ('afzoodan','azad'):raise ValueError('نوع تخصیص معتبر نیست')
    if data['jahat']=='azad':n=-n
    key=matn(data.get('darkhast'),80,True)
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            previous=conn.execute('SELECT * FROM mali_kenar WHERE karbar_id=? AND darkhast=?',(uid,key)).fetchone()
            if previous:
                if (previous['hadaf_id'],previous['hesab_id'],previous['mablagh'])!=(goal,account,n):raise ValueError('این درخواست قبلا استفاده شده؛ فرم را دوباره باز کن')
                return previous['id']
            g=conn.execute('SELECT * FROM mali_hadaf WHERE id=? AND karbar_id=? AND arshiv=0',(goal,uid)).fetchone()
            if not g:raise ValueError('هدف فعال معتبر نیست')
            faal(conn,uid,'hesab',account)
            balance=_mandeh_conn(conn,uid,account)
            rows=list(conn.execute('SELECT hadaf_id,hesab_id,mablagh FROM mali_kenar WHERE karbar_id=?',(uid,)))
            goal_sum=sum(r['mablagh'] for r in rows if r['hadaf_id']==goal)
            account_sum=sum(r['mablagh'] for r in rows if r['hesab_id']==account)
            pair_sum=sum(r['mablagh'] for r in rows if r['hesab_id']==account and r['hadaf_id']==goal)
            if n>0 and (n>balance-account_sum or n>g['mablagh']-goal_sum):
                raise ValueError('مبلغ از پول تخصیص نیافته حساب یا مانده هدف بیشتر است')
            if n<0 and -n>pair_sum:raise ValueError('مبلغ آزادسازی از سهم همین حساب در هدف بیشتر است')
            rid=conn.execute('INSERT INTO mali_kenar(karbar_id,hadaf_id,hesab_id,mablagh,darkhast,zaman) VALUES(?,?,?,?,?,?)',(uid,goal,account,n,key,datetime.now().astimezone().isoformat())).lastrowid
            conn.execute('UPDATE mali_hadaf SET noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(goal,uid))
            _event(conn,uid,'kenar',rid,'sakhtan',None,dict(hadaf_id=goal,hesab_id=account,mablagh=n))
            return rid
    finally:conn.close()


def mali_arshiv(uid,kind,rid,revision=None):
    if kind not in ('boodje','hadaf'):raise ValueError('نوع معتبر نیست')
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            row=conn.execute('SELECT * FROM mali_'+kind+' WHERE id=? AND karbar_id=? AND arshiv=0',(rid,uid)).fetchone()
            if not row:raise ValueError('مورد فعال پیدا نشد')
            if revision is not None and row['noskhe']!=shenase(revision):raise ValueError('اطلاعات تغییر کرده؛ صفحه را تازه کن')
            if kind=='hadaf':
                total=sum(r['mablagh'] for r in conn.execute('SELECT mablagh FROM mali_kenar WHERE karbar_id=? AND hadaf_id=?',(uid,rid)))
                if total:raise ValueError('ابتدا همه مبلغ کنار گذاشته شده هدف را آزاد کن')
            conn.execute('UPDATE mali_'+kind+' SET arshiv=1,noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(rid,uid))
            _event(conn,uid,kind,rid,'arshiv',dict(row),dict(row,arshiv=1,noskhe=row['noskhe']+1))
    finally:conn.close()


def barname_mali(uid):
    today=taghvim.today_string();accounts=hesabha(uid)
    budgets=[dict(r) for r in database.bekhoon('SELECT b.*,d.esm FROM mali_boodje b JOIN mali_daste d ON d.id=b.daste_id AND d.karbar_id=b.karbar_id WHERE b.karbar_id=? AND b.arshiv=0 ORDER BY b.az DESC,b.id DESC',(uid,))]
    sources=[dict(r) for r in database.bekhoon("SELECT * FROM mali_sanad WHERE karbar_id=? AND hazf=0 AND noe='hazine'",(uid,))]
    import mali_taqsim
    import mali_moshtarak
    sources=mali_moshtarak.tasvir(sources,mali_moshtarak.radifha(uid))
    split_map,_=mali_taqsim.pakhsh(sources,mali_taqsim.radifha(uid),[])
    expenses=[]
    for row in sources:
        for part in split_map[row['id']]:expenses.append(dict(row,daste_id=part['daste_id'],mablagh=part['mablagh']))
    import mali_bargasht
    refunds=mali_bargasht.radifha(uid)
    for b in budgets:
        rows=[r for r in expenses if r['daste_id']==b['daste_id'] and b['az']<=r['tarikh']<=b['ta']]
        b['kharj']=sum(r['mablagh'] for r in rows if r['vaziat']=='anjam')
        b['hazine_kol']=b['kharj'];b['bargasht']=sum(r['mablagh'] for r in refunds if r['daste_id']==b['daste_id'] and b['az']<=r['tarikh']<=b['ta'])
        b['kharj']-=b['bargasht']
        b['barname']=sum(r['mablagh'] for r in rows if r['vaziat']=='barname')
        b['baghi']=b['mablagh']-b['kharj'];b['darsad']=round(100*b['kharj']/b['mablagh'],1)
    goals=[dict(r) for r in database.bekhoon('SELECT * FROM mali_hadaf WHERE karbar_id=? AND arshiv=0 ORDER BY id DESC',(uid,))]
    rows=[dict(r) for r in database.bekhoon('SELECT * FROM mali_kenar WHERE karbar_id=? ORDER BY id DESC',(uid,))]
    conn=database.ettesal()
    try:
        reserved=sum(r['mablagh'] for r in rows);balance=sum(_mandeh_conn(conn,uid,a['id']) for a in accounts)
        for a in accounts:
            a['kenar']=sum(r['mablagh'] for r in rows if r['hesab_id']==a['id'])
            a['azad']=_mandeh_conn(conn,uid,a['id'])-a['kenar']
    finally:conn.close()
    history=[dict(r) for r in database.bekhoon("SELECT * FROM mali_roydad WHERE karbar_id=? AND noe IN ('boodje','hadaf') ORDER BY id DESC",(uid,))]
    for e in history:
        e['ghabl']=json.loads(e['ghabl']);e['baad']=json.loads(e['baad'])
    for b in budgets:b['tarikhche']=[e for e in history if e['noe']=='boodje' and e['radif_id']==b['id']]
    for g in goals:g['tarikhche']=[e for e in history if e['noe']=='hadaf' and e['radif_id']==g['id']]
    for g in goals:
        g['kenar']=sum(r['mablagh'] for r in rows if r['hadaf_id']==g['id'])
        g['baghi']=g['mablagh']-g['kenar'];g['darsad']=round(100*g['kenar']/g['mablagh'],1)
        g['sahm']=[dict(hesab_id=a['id'],esm=a['esm'],mablagh=sum(r['mablagh'] for r in rows if r['hadaf_id']==g['id'] and r['hesab_id']==a['id'])) for a in accounts]
    return dict(boodjeha=budgets, hadafhaye_mali=goals, hesab_takhsis=accounts, kenar_total=reserved,
                takhsis_nayafte=balance-reserved)
