"""Loans/receivables and partial settlements. Cash movements are NOT income/expense."""
import database
import hashlib
import json
import re
import secrets
import mali
import calendar_utils as taghvim


def _account(conn,uid,aid,date):
    mali.faal(conn,uid,'hesab',aid)
    row=conn.execute('SELECT * FROM mali_hesab WHERE id=? AND karbar_id=?',(aid,uid)).fetchone()
    if not row or date<row['tarikh_aval']:
        raise ValueError('حساب معتبر نیست یا تاریخ پیش از موجودی اولیه حساب است')


def sakhtan(uid,data):
    person=mali.matn(data.get('shakhs'),60,True);kind=data.get('noe');origin=data.get('mabda')
    if kind not in ('bedehi','talab') or origin not in ('ghadimi','jadid'):
        raise ValueError('نوع بدهی یا نحوه ثبت اولیه معتبر نیست')
    amount=mali.adad(data.get('mablagh'));date=mali.tarikh(data.get('tarikh'))
    deadline=mali.tarikh(data['mohlat'],future=True) if data.get('mohlat','').strip() else ''
    if deadline and deadline<date:raise ValueError('سررسید نباید پیش از تاریخ شروع ثبت باشد')
    account=mali.shenase(data.get('hesab_id')) if origin=='jadid' else None
    note=mali.matn(data.get('tozih',''),500);key=mali.matn(data.get('darkhast'),80,True)
    n=mali.shenase(str(data.get('tedad') or '0').strip().translate(str.maketrans('۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩','01234567890123456789')))
    if n>120 or n>amount:raise ValueError('تعداد اقساط باید حداکثر ۱۲۰ و کمتر از مبلغ به تومان باشد')
    first=mali.tarikh(data.get('avalin'),future=True) if n else ''
    if first and first<date:raise ValueError('اولین قسط نباید پیش از تاریخ شروع ثبت باشد')
    if n and deadline:raise ValueError('برای اقساط، موعد اولین قسط را وارد کن و سررسید تکی را خالی بگذار')
    schedule=[]
    if n:
        import jdatetime
        f=taghvim.parse(first);base,extra=divmod(amount,n)
        for i in range(n):
            month=f.month-1+i;year=f.year+month//12;month=month%12+1
            try:d=jdatetime.date(year,month,min(f.day,taghvim.days_in_month(year,month)))
            except Exception:raise ValueError('بازه اقساط معتبر نیست')
            schedule.append((d.strftime('%Y-%m-%d'),base+(1 if i<extra else 0)))
    fingerprint=dict(shakhs=person,noe=kind,mablagh=amount,tarikh=date,mohlat=deadline,tozih=note,mabda=origin,hesab_id=account)
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            old=conn.execute('SELECT * FROM mali_bedehi WHERE karbar_id=? AND darkhast=?',(uid,key)).fetchone()
            if old:
                oldschedule=[tuple(r) for r in conn.execute('SELECT mohlat,mablagh FROM mali_ghest WHERE karbar_id=? AND bedehi_id=? ORDER BY mohlat,id',(uid,old['id']))]
                if any(old[k]!=v for k,v in fingerprint.items()) or oldschedule!=schedule:raise ValueError('این درخواست قبلا با اطلاعات دیگری ثبت شده است')
                return old['id']
            if account is not None:_account(conn,uid,account,date)
            cols=','.join(fingerprint)
            rid=conn.execute(f'INSERT INTO mali_bedehi(karbar_id,darkhast,{cols}) VALUES({",".join("?" for _ in range(len(fingerprint)+2))})',(uid,key,*fingerprint.values())).lastrowid
            for due,value in schedule:conn.execute('INSERT INTO mali_ghest(karbar_id,bedehi_id,mohlat,mablagh) VALUES(?,?,?,?)',(uid,rid,due,value))
            mali._event(conn,uid,'bedehi',rid,'sakhtan',None,dict(fingerprint,aghsat=schedule))
            return rid
    finally:conn.close()


def _remaining(conn,uid,lid):
    loan=conn.execute('SELECT * FROM mali_bedehi WHERE id=? AND karbar_id=?',(lid,uid)).fetchone()
    if not loan or loan['laghv']:raise ValueError('بدهی یا طلب فعال متعلق به این حساب کاربری نیست')
    paid=sum(r['mablagh'] for r in conn.execute('SELECT mablagh FROM mali_tasvie WHERE karbar_id=? AND bedehi_id=? AND hazf=0',(uid,lid)))
    return loan,loan['mablagh']-paid


def pardakht(uid,data):
    lid=mali.shenase(data.get('bedehi_id'));aid=mali.shenase(data.get('hesab_id'))
    amount=mali.adad(data.get('mablagh'));date=mali.tarikh(data.get('tarikh'))
    note=mali.matn(data.get('tozih',''),500);key=mali.matn(data.get('darkhast'),80,True)
    fields=dict(bedehi_id=lid,hesab_id=aid,mablagh=amount,tarikh=date,tozih=note)
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            old=conn.execute('SELECT * FROM mali_tasvie WHERE karbar_id=? AND darkhast=?',(uid,key)).fetchone()
            if old:
                if any(old[k]!=v for k,v in fields.items()):raise ValueError('این درخواست قبلا استفاده شده است')
                return old['id']
            loan,left=_remaining(conn,uid,lid)
            if amount>left:raise ValueError('مبلغ تسویه از مانده بیشتر است')
            if date<loan['tarikh']:raise ValueError('تاریخ تسویه نباید قبل از شروع ثبت باشد')
            _account(conn,uid,aid,date)
            rid=conn.execute('INSERT INTO mali_tasvie(karbar_id,bedehi_id,hesab_id,mablagh,tarikh,tozih,darkhast) VALUES(?,?,?,?,?,?,?)',(uid,lid,aid,amount,date,note,key)).lastrowid
            mali._event(conn,uid,'tasvie',rid,'sakhtan',None,fields)
            return rid
    finally:conn.close()


def taghir_tasvie(uid,rid,revision,deleted):
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            row=conn.execute('SELECT * FROM mali_tasvie WHERE id=? AND karbar_id=?',(rid,uid)).fetchone()
            if not row or row['noskhe']!=mali.shenase(revision):raise ValueError('تسویه تغییر کرده یا پیدا نشد؛ صفحه را تازه کن')
            mali.faal(conn,uid,'hesab',row['hesab_id'])
            if bool(row['hazf'])==bool(deleted):raise ValueError('این عملیات قبلا انجام شده است')
            if not deleted:
                _,left=_remaining(conn,uid,row['bedehi_id'])
                if row['mablagh']>left:raise ValueError('بازگردانی باعث تسویه بیشتر از مانده می شود')
            conn.execute('UPDATE mali_tasvie SET hazf=?,noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(int(deleted),rid,uid))
            mali._event(conn,uid,'tasvie',rid,'hazf' if deleted else 'bazgardani',dict(row),dict(row,hazf=int(deleted),noskhe=row['noskhe']+1))
    finally:conn.close()


def asare_hesab(uid,conn=None):
    own=conn is None;conn=conn or database.ettesal();totals={};today=taghvim.today_string()
    try:
        for r in conn.execute("SELECT * FROM mali_bedehi WHERE karbar_id=? AND mabda='jadid' AND laghv=0 AND tarikh<=?",(uid,today)):
            totals[r['hesab_id']]=totals.get(r['hesab_id'],0)+(r['mablagh'] if r['noe']=='bedehi' else -r['mablagh'])
        for r in conn.execute('SELECT t.hesab_id,t.mablagh,b.noe FROM mali_tasvie t JOIN mali_bedehi b ON b.id=t.bedehi_id AND b.karbar_id=t.karbar_id WHERE t.karbar_id=? AND t.hazf=0 AND t.tarikh<=?',(uid,today)):
            totals[r['hesab_id']]=totals.get(r['hesab_id'],0)+(r['mablagh'] if r['noe']=='talab' else -r['mablagh'])
        return totals
    finally:
        if own:conn.close()


def _etag(row,audit_id=0):
    # Include the last edit audit ID to reject stale forms even after A->B->A.
    keys=('id','karbar_id','shakhs','noe','mablagh','tarikh','mohlat','tozih','laghv','mabda','hesab_id','darkhast')
    text=json.dumps([dict((k,row[k]) for k in keys),audit_id],ensure_ascii=False,sort_keys=True,separators=(',',':'))
    return hashlib.sha256(text.encode('utf-8')).hexdigest()


def virayesh(uid,data):
    rid=mali.shenase(data.get('rid'));token=str(data.get('noskhe') or '')
    if not re.fullmatch('[0-9a-f]{64}',token):raise ValueError('نسخه فرم معتبر نیست؛ صفحه را تازه کن')
    if any(k in data for k in ('mablagh','noe','mabda','hesab_id','tarikh','tedad','avalin')):
        raise ValueError('این فرم فقط برای ویرایش نام، توضیح و سررسید تکی است؛ مشخصات مالی قابل تغییر نیستند')
    name=mali.matn(data.get('shakhs'),60,True);note=mali.matn(data.get('tozih',''),500)
    deadline=mali.tarikh(data['mohlat'],future=True) if str(data.get('mohlat') or '').strip() else ''
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            row=conn.execute('SELECT * FROM mali_bedehi WHERE karbar_id=? AND id=?',(uid,rid)).fetchone()
            event=conn.execute("SELECT COALESCE(MAX(id),0) AS n FROM mali_roydad WHERE karbar_id=? AND noe='bedehi' AND radif_id=? AND amal='virayesh'",(uid,rid)).fetchone()['n']
            if not row or row['laghv'] or not secrets.compare_digest(_etag(row,event),token):
                raise ValueError('پرونده تغییر کرده، لغو شده یا پیدا نشد؛ صفحه را تازه کن')
            if deadline and deadline<row['tarikh']:raise ValueError('سررسید نباید پیش از تاریخ شروع پرونده باشد')
            installments=conn.execute('SELECT id FROM mali_ghest WHERE karbar_id=? AND bedehi_id=? LIMIT 1',(uid,rid)).fetchone()
            if installments and deadline!=row['mohlat']:raise ValueError('پرونده اقساطی سررسید تکی ندارد؛ برنامه اقساط از این فرم تغییر نمی کند')
            linked=conn.execute('SELECT id FROM mali_moshtarak_shakhs WHERE karbar_id=? AND bedehi_id=?',(uid,rid)).fetchone()
            if linked and name!=row['shakhs']:raise ValueError('نام شخص در پرونده هزینه مشترک از سهم افراد گرفته شده و از این فرم تغییر نمی کند')
            fields=dict(shakhs=name,mohlat=deadline,tozih=note)
            if all(row[k]==v for k,v in fields.items()):raise ValueError('تغییری در مشخصات پرونده نداده ای')
            conn.execute('UPDATE mali_bedehi SET shakhs=?,mohlat=?,tozih=? WHERE karbar_id=? AND id=?',(name,deadline,note,uid,rid))
            after=dict(conn.execute('SELECT * FROM mali_bedehi WHERE karbar_id=? AND id=?',(uid,rid)).fetchone())
            mali._event(conn,uid,'bedehi',rid,'virayesh',dict(row),after)
    finally:conn.close()


def gozaresh(uid):
    loans=[dict(r) for r in database.bekhoon('SELECT * FROM mali_bedehi WHERE karbar_id=? ORDER BY id DESC',(uid,))]
    payments=[dict(r) for r in database.bekhoon('SELECT * FROM mali_tasvie WHERE karbar_id=? ORDER BY tarikh DESC,id DESC',(uid,))]
    dues=[dict(r) for r in database.bekhoon('SELECT * FROM mali_ghest WHERE karbar_id=? ORDER BY mohlat,id',(uid,))]
    shared={r['bedehi_id']:r['moshtarak_id'] for r in database.bekhoon('SELECT bedehi_id,moshtarak_id FROM mali_moshtarak_shakhs WHERE karbar_id=?',(uid,))}
    edits=[dict(e) for e in database.bekhoon("SELECT * FROM mali_roydad WHERE karbar_id=? AND noe='bedehi' AND amal='virayesh' ORDER BY id DESC",(uid,))]
    for e in edits:
        e['ghabl']=json.loads(e['ghabl']);e['baad']=json.loads(e['baad'])
    today=taghvim.today_string();overdue=0
    for l in loans:
        l['virayeshha']=[e for e in edits if e['radif_id']==l['id']]
        l['edit_noskhe']=_etag(l,l['virayeshha'][0]['id'] if l['virayeshha'] else 0)
        l['moshtarak_id']=shared.get(l['id'])
        l['pardakhts']=[p for p in payments if p['bedehi_id']==l['id']]
        paid=sum(p['mablagh'] for p in l['pardakhts'] if not p['hazf']);l['baghi']=0 if l['laghv'] else l['mablagh']-paid;l['tasvie']=paid
        l['aghsat']=[dict(d) for d in dues if d['bedehi_id']==l['id']]
        left=paid
        for d in l['aghsat']:
            applied=min(d['mablagh'],left);left-=applied;d['baghi']=d['mablagh']-applied;d['dir']=d['mohlat']<today and d['baghi']>0
        l['dir']=not l['laghv'] and (any(d['dir'] for d in l['aghsat']) or (bool(l['mohlat']) and l['mohlat']<today and l['baghi']>0))
        if l['dir']:overdue+=1
    return dict(bedehiha=loans,jam_bedehi=sum(l['baghi'] for l in loans if l['noe']=='bedehi'),jam_talab=sum(l['baghi'] for l in loans if l['noe']=='talab'),tedad_dir=overdue)


def laghv(uid,lid):
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            if conn.execute('SELECT p.id FROM mali_moshtarak_shakhs p JOIN mali_moshtarak g ON g.id=p.moshtarak_id AND g.karbar_id=p.karbar_id WHERE p.karbar_id=? AND p.bedehi_id=? AND g.laghv=0',(uid,lid)).fetchone():raise ValueError('این پرونده به هزینه مشترک وصل است؛ آن را از بخش هزینه مشترک لغو کن')
            loan,left=_remaining(conn,uid,lid)
            if loan['hesab_id'] is not None:mali.faal(conn,uid,'hesab',loan['hesab_id'])
            if left!=loan['mablagh']:raise ValueError('ابتدا تسویه های ثبت شده را لغو کن؛ پرونده دارای تسویه فعال قابل لغو نیست')
            conn.execute('UPDATE mali_bedehi SET laghv=1 WHERE karbar_id=? AND id=?',(uid,lid))
            mali._event(conn,uid,'bedehi',lid,'laghv',dict(loan),dict(loan,laghv=1))
    finally:conn.close()
