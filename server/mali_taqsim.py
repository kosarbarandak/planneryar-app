"""Expense category splits; the parent cash movement remains a single expense."""
import database
import mali


def pakhsh(sources,parts,refunds):
    """Pure integer projection shared by budgets, reports and refunds.

    Refunds are apportioned chronologically against each category's remaining
    share. Largest integer remainders settle rounding; no share exceeds its cost.
    Cancelling a prior refund or editing a split recalculates later attribution.
    """
    by_source={}
    for p in parts:by_source.setdefault(p['sanad_id'],[]).append(dict(daste_id=p['daste_id'],mablagh=p['mablagh']))
    costs={s['id']:by_source.get(s['id'],[dict(daste_id=s['daste_id'],mablagh=s['mablagh'])]) for s in sources}
    remaining={sid:[dict(p) for p in shares] for sid,shares in costs.items()}
    projected=[]
    for r in sorted((r for r in refunds if not r['hazf']),key=lambda r:(r['tarikh'],r['id'])):
        shares=remaining[r['sanad_id']];total=sum(p['mablagh'] for p in shares);n=r['mablagh']
        if total<=0 or n>total:raise ValueError('مجموع برگشت از هزینه اصلی بیشتر است')
        values=[];fractions=[]
        for i,p in enumerate(shares):
            q,rem=divmod(n*p['mablagh'],total);values.append(q);fractions.append((rem,i))
        extra=n-sum(values)
        for _,i in sorted(fractions,key=lambda x:(-x[0],x[1]))[:extra]:values[i]+=1
        for i,value in enumerate(values):
            shares[i]['mablagh']-=value
            if value:projected.append(dict(r,daste_id=shares[i]['daste_id'],mablagh=value))
    return costs,projected


def radifha(uid,conn=None):
    own=conn is None;conn=conn or database.ettesal()
    try:return [dict(r) for r in conn.execute('SELECT * FROM mali_sahm WHERE karbar_id=? ORDER BY id',(uid,))]
    finally:
        if own:conn.close()


def taghir(uid,data,parts=None):
    sid=mali.shenase(data.get('sanad_id'));version=mali.shenase(data.get('noskhe'));action=data.get('amal')
    if action not in ('sabt','pak'):raise ValueError('عملیات معتبر نیست')
    fields=[]
    if action=='sabt':
        for row in parts or []:
            if not row.get('daste_id') and not row.get('mablagh') and not row.get('daste_jadid'):continue
            choice=str(row.get('daste_id') or '')
            name=mali.matn(row.get('daste_jadid',''),60,True) if choice in ('','jadid') else ''
            fields.append(dict(daste_id=mali.shenase(choice) if not name else None,mablagh=mali.adad(row.get('mablagh')),daste_jadid=name))
        if not 2<=len(fields)<=12:raise ValueError('حداقل دو و حداکثر دوازده سهم کامل وارد کن')
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            source=conn.execute("SELECT * FROM mali_sanad WHERE karbar_id=? AND id=? AND hazf=0 AND noe='hazine' AND vaziat='anjam'",(uid,sid)).fetchone()
            if not source or source['noskhe']!=version:raise ValueError('هزینه تغییر کرده یا پیدا نشد؛ صفحه را تازه کن')
            import mali_moshtarak
            if mali_moshtarak.peyda(conn,uid,sid):raise ValueError('این هزینه بین افراد مشترک است؛ ابتدا ثبت مشترک آن را لغو کن')
            mali.faal(conn,uid,'hesab',source['hesab_id'])
            old=radifha(uid,conn);old=[r for r in old if r['sanad_id']==sid]
            if action=='sabt':
                if sum(p['mablagh'] for p in fields)!=source['mablagh']:raise ValueError('جمع سهم ها باید دقیقا برابر مبلغ هزینه اصلی باشد')
                for p in fields:
                    name=p.pop('daste_jadid','')
                    if name:
                        found=conn.execute("SELECT * FROM mali_daste WHERE karbar_id=? AND noe='hazine' AND esm=?",(uid,name)).fetchone()
                        if found:
                            if found['arshiv']:raise ValueError('این نام دسته بایگانی شده است؛ آن را فعال کن یا نام دیگری بنویس')
                            p['daste_id']=found['id']
                        else:
                            p['daste_id']=conn.execute("INSERT INTO mali_daste(karbar_id,esm,noe) VALUES(?,?,'hazine')",(uid,name)).lastrowid
                            mali._event(conn,uid,'daste',p['daste_id'],'sakhtan',None,dict(esm=name,noe='hazine'))
                if len({p['daste_id'] for p in fields})!=len(fields):raise ValueError('هر دسته را فقط یک بار انتخاب کن')
                for p in fields:
                    mali.faal(conn,uid,'daste',p['daste_id'])
                    cat=conn.execute("SELECT id FROM mali_daste WHERE karbar_id=? AND id=? AND noe='hazine'",(uid,p['daste_id'])).fetchone()
                    if not cat:raise ValueError('فقط دسته هزینه متعلق به خودت را انتخاب کن')
            else:
                if not old:raise ValueError('این هزینه تقسیم نشده است')
                if source['daste_id'] is not None:mali.faal(conn,uid,'daste',source['daste_id'])
            conn.execute('DELETE FROM mali_sahm WHERE karbar_id=? AND sanad_id=?',(uid,sid))
            for p in fields:conn.execute('INSERT INTO mali_sahm(karbar_id,sanad_id,daste_id,mablagh) VALUES(?,?,?,?)',(uid,sid,p['daste_id'],p['mablagh']))
            conn.execute('UPDATE mali_sanad SET noskhe=noskhe+1 WHERE karbar_id=? AND id=?',(uid,sid))
            mali._event(conn,uid,'taqsim',sid,'sabt' if fields else 'pak',old,fields)
    finally:conn.close()


def gozaresh(uid):
    costs=[dict(r) for r in database.bekhoon("SELECT * FROM mali_sanad WHERE karbar_id=? AND hazf=0 AND noe='hazine' AND vaziat='anjam' ORDER BY tarikh DESC,id DESC",(uid,))]
    import mali_moshtarak
    blocked={g['sanad_id'] for g in mali_moshtarak.radifha(uid) if not g['laghv']}
    costs=[c for c in costs if c['id'] not in blocked]
    shares=radifha(uid)
    for c in costs:c['sahm_ha']=[s for s in shares if s['sanad_id']==c['id']]
    return costs
