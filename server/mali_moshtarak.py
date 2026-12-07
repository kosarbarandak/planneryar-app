"""Shared expenses: one actual cash source, personal consumption, linked settlements.

man: an existing expense paid by the owner; other shares become cash-neutral
receivables. digari: somebody else paid; the owner's personal expense and debt
are recognized without inventing an account withdrawal. Settlement uses the
existing debt ledger and is never recognized as consumption a second time.
"""
import json
import database
import mali
import calendar_utils as taghvim


def radifha(uid,conn=None):
    own=conn is None;conn=conn or database.ettesal()
    try:return [dict(r) for r in conn.execute('SELECT * FROM mali_moshtarak WHERE karbar_id=? ORDER BY id',(uid,))]
    finally:
        if own:conn.close()


def peyda(conn,uid,sid):
    return conn.execute('SELECT * FROM mali_moshtarak WHERE karbar_id=? AND sanad_id=? AND laghv=0',(uid,sid)).fetchone()


def tasvir(sources,groups):
    """Pure consumption projection; NEVER use its amounts to calculate bank cash."""
    active=[g for g in groups if not g['laghv']]
    by_source={g['sanad_id']:g for g in active if g['noe']=='man'}
    rows=[dict(r,mablagh=by_source[r['id']]['sahm_man']) if r['id'] in by_source else dict(r) for r in sources]
    for g in active:
        if g['noe']=='digari':
            rows.append(dict(id=-g['id'],noe='hazine',mablagh=g['sahm_man'],daste_id=g['daste_id'],tarikh=g['tarikh'],
                hesab_id=None,maghsad_id=None,vaziat='anjam',hazf=0,tozih=g['esm'],noskhe=g['noskhe']))
    return rows


def _category(conn,uid,choice,name):
    if choice in ('','jadid'):
        name=mali.matn(name,60,True)
        row=conn.execute("SELECT * FROM mali_daste WHERE karbar_id=? AND noe='hazine' AND esm=?",(uid,name)).fetchone()
        if row:
            if row['arshiv']:raise ValueError('دسته با این نام بایگانی است؛ ابتدا آن را فعال کن')
            return row['id']
        rid=conn.execute("INSERT INTO mali_daste(karbar_id,esm,noe) VALUES(?,?,'hazine')",(uid,name)).lastrowid
        mali._event(conn,uid,'daste',rid,'sakhtan',None,dict(esm=name,noe='hazine'))
        return rid
    rid=mali.shenase(choice);mali.faal(conn,uid,'daste',rid)
    if not conn.execute("SELECT id FROM mali_daste WHERE karbar_id=? AND id=? AND noe='hazine'",(uid,rid)).fetchone():raise ValueError('دسته هزینه معتبر نیست')
    return rid


def sakhtan(uid,data,people=None):
    mode=data.get('noe')
    if mode not in ('man','digari'):raise ValueError('پرداخت کننده معتبر نیست')
    title=mali.matn(data.get('esm'),80,True);note=mali.matn(data.get('tozih',''),500)
    key=mali.matn(data.get('darkhast'),80,True)
    own=mali.adad(data.get('sahm_man'),zero=mode=='man')
    fields=dict(noe=mode,esm=title,tozih=note,sahm_man=own)
    persons=[]
    if mode=='man':
        sid=mali.shenase(data.get('sanad_id'));version=mali.shenase(data.get('noskhe'))
        for p in people or []:
            if not str(p.get('shakhs') or '').strip() and not str(p.get('mablagh') or '').strip():continue
            persons.append(dict(shakhs=mali.matn(p.get('shakhs'),60,True),mablagh=mali.adad(p.get('mablagh'))))
        if not 1<=len(persons)<=11:raise ValueError('حداقل یک و حداکثر یازده نفر دیگر وارد کن')
        if len({p['shakhs'].casefold() for p in persons})!=len(persons):raise ValueError('نام هر شخص را فقط یک بار وارد کن')
        fields.update(sanad_id=sid,noskhe=version,ashkhas=persons)
    else:
        total=mali.adad(data.get('mablagh'));date=mali.tarikh(data.get('tarikh'))
        if own>total:raise ValueError('سهم تو نباید از کل هزینه بیشتر باشد')
        payer=mali.matn(data.get('pardakhtkonande'),60,True)
        choice=str(data.get('daste_id') or '')
        name=mali.matn(data.get('daste_jadid'),60,True) if choice in ('','jadid') else ''
        fields.update(mablagh=total,tarikh=date,pardakhtkonande=payer,daste_id=choice,daste_jadid=name)
        persons=[dict(shakhs=payer,mablagh=own)]
    fingerprint=json.dumps(fields,ensure_ascii=False,sort_keys=True,separators=(',',':'))
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            old=conn.execute('SELECT * FROM mali_moshtarak WHERE karbar_id=? AND darkhast=?',(uid,key)).fetchone()
            if old:
                if old['asar']!=fingerprint:raise ValueError('این درخواست قبلا با اطلاعات دیگری ثبت شده است')
                if old['laghv']:raise ValueError('این ثبت لغو شده است؛ برای ثبت دوباره فرم تازه باز کن')
                return old['id']
            if mode=='man':
                source=conn.execute("SELECT * FROM mali_sanad WHERE karbar_id=? AND id=? AND hazf=0 AND noe='hazine' AND vaziat='anjam'",(uid,sid)).fetchone()
                if not source or source['noskhe']!=version:raise ValueError('هزینه تغییر کرده یا پیدا نشد؛ صفحه را تازه کن')
                mali.faal(conn,uid,'hesab',source['hesab_id']);mali.tarikh(source['tarikh'])
                if source['daste_id'] is not None:mali.faal(conn,uid,'daste',source['daste_id'])
                if peyda(conn,uid,sid):raise ValueError('این هزینه قبلا مشترک شده است')
                if conn.execute('SELECT id FROM mali_sahm WHERE karbar_id=? AND sanad_id=?',(uid,sid)).fetchone():raise ValueError('ابتدا تقسیم دسته های این هزینه را بردار؛ تقسیم بین افراد با تقسیم دسته ها متفاوت است')
                if conn.execute('SELECT id FROM mali_bargasht WHERE karbar_id=? AND sanad_id=? AND hazf=0',(uid,sid)).fetchone():raise ValueError('هزینه دارای پول برگشتی فعال را نمی توان مشترک کرد')
                total=source['mablagh'];date=source['tarikh'];cat=source['daste_id']
                if own+sum(p['mablagh'] for p in persons)!=total:raise ValueError('جمع سهم تو و دیگران باید دقیقا برابر مبلغ هزینه باشد')
            else:sid=None;cat=_category(conn,uid,choice,name)
            rid=conn.execute('INSERT INTO mali_moshtarak(karbar_id,noe,sanad_id,esm,mablagh,sahm_man,daste_id,tarikh,tozih,darkhast,asar) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
                (uid,mode,sid,title,total,own,cat,date,note,key,fingerprint)).lastrowid
            for i,p in enumerate(persons):
                loan=dict(shakhs=p['shakhs'],noe='talab' if mode=='man' else 'bedehi',mablagh=p['mablagh'],tarikh=date,tozih='هزینه مشترک: '+title,mabda='ghadimi',hesab_id=None,mohlat='')
                cols=','.join(loan)
                lid=conn.execute('INSERT INTO mali_bedehi(karbar_id,darkhast,'+cols+') VALUES('+','.join('?' for _ in range(len(loan)+2))+')',(uid,f'moshtarak:{rid}:{i}',*loan.values())).lastrowid
                conn.execute('INSERT INTO mali_moshtarak_shakhs(karbar_id,moshtarak_id,shakhs,mablagh,bedehi_id) VALUES(?,?,?,?,?)',(uid,rid,p['shakhs'],p['mablagh'],lid))
                mali._event(conn,uid,'bedehi',lid,'sakhtan',None,dict(loan,moshtarak_id=rid))
            if sid is not None:conn.execute('UPDATE mali_sanad SET noskhe=noskhe+1 WHERE karbar_id=? AND id=?',(uid,sid))
            mali._event(conn,uid,'moshtarak',rid,'sakhtan',None,dict(fields,mablagh=total,tarikh=date))
            return rid
    finally:conn.close()


def laghv(uid,rid,revision):
    rid=mali.shenase(rid);revision=mali.shenase(revision)
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            group=conn.execute('SELECT * FROM mali_moshtarak WHERE karbar_id=? AND id=?',(uid,rid)).fetchone()
            if not group or group['laghv'] or group['noskhe']!=revision:raise ValueError('ثبت مشترک تغییر کرده یا فعال نیست؛ صفحه را تازه کن')
            loans=[r['bedehi_id'] for r in conn.execute('SELECT bedehi_id FROM mali_moshtarak_shakhs WHERE karbar_id=? AND moshtarak_id=?',(uid,rid))]
            for lid in loans:
                if conn.execute('SELECT id FROM mali_tasvie WHERE karbar_id=? AND bedehi_id=? AND hazf=0',(uid,lid)).fetchone():raise ValueError('ابتدا تمام تسویه های فعال مربوط به این هزینه را لغو کن')
            if group['sanad_id'] is not None:
                source=conn.execute('SELECT * FROM mali_sanad WHERE karbar_id=? AND id=?',(uid,group['sanad_id'])).fetchone()
                mali.faal(conn,uid,'hesab',source['hesab_id'])
                if source['daste_id'] is not None:mali.faal(conn,uid,'daste',source['daste_id'])
                conn.execute('UPDATE mali_sanad SET noskhe=noskhe+1 WHERE karbar_id=? AND id=?',(uid,source['id']))
            for lid in loans:
                before=dict(conn.execute('SELECT * FROM mali_bedehi WHERE karbar_id=? AND id=?',(uid,lid)).fetchone())
                conn.execute('UPDATE mali_bedehi SET laghv=1 WHERE karbar_id=? AND id=?',(uid,lid))
                mali._event(conn,uid,'bedehi',lid,'laghv',before,dict(before,laghv=1))
            conn.execute('UPDATE mali_moshtarak SET laghv=1,noskhe=noskhe+1 WHERE karbar_id=? AND id=?',(uid,rid))
            mali._event(conn,uid,'moshtarak',rid,'laghv',dict(group),dict(group,laghv=1,noskhe=revision+1))
    finally:conn.close()


def gozaresh(uid):
    conn=database.ettesal()
    try:
        conn.execute('BEGIN');groups=radifha(uid,conn)
        people=[dict(r) for r in conn.execute('SELECT p.*,b.laghv AS loan_laghv FROM mali_moshtarak_shakhs p JOIN mali_bedehi b ON b.id=p.bedehi_id AND b.karbar_id=p.karbar_id WHERE p.karbar_id=? ORDER BY p.id',(uid,))]
        payments={}
        for r in conn.execute('SELECT bedehi_id,SUM(mablagh) AS n FROM mali_tasvie WHERE karbar_id=? AND hazf=0 GROUP BY bedehi_id',(uid,)):payments[r['bedehi_id']]=r['n']
        for g in groups:
            g['ashkhas']=[dict(p,tasvie=payments.get(p['bedehi_id'],0),baghi=0 if p['loan_laghv'] else p['mablagh']-payments.get(p['bedehi_id'],0)) for p in people if p['moshtarak_id']==g['id']]
            g['tasvie']=sum(p['tasvie'] for p in g['ashkhas']);g['baghi']=sum(p['baghi'] for p in g['ashkhas'])
        sources=[dict(r) for r in conn.execute("SELECT * FROM mali_sanad WHERE karbar_id=? AND hazf=0 AND noe='hazine' AND vaziat='anjam' AND tarikh<=? ORDER BY tarikh DESC,id DESC",(uid,taghvim.today_string()))]
        blocked={g['sanad_id'] for g in groups if not g['laghv']}
        blocked.update(r['sanad_id'] for r in conn.execute('SELECT sanad_id FROM mali_sahm WHERE karbar_id=? UNION SELECT sanad_id FROM mali_bargasht WHERE karbar_id=? AND hazf=0',(uid,uid)))
        return dict(moshtarakha=list(reversed(groups)),hazineha=[s for s in sources if s['id'] not in blocked])
    finally:conn.close()
