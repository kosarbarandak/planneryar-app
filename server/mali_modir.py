"""Financial account/category naming and reversible archival, preserving all ledgers."""
import database
import mali


def taghir(uid,data):
    kind=data.get('noe');action=data.get('amal')
    if kind not in ('hesab','daste') or action not in ('nam','arshiv','faal'):
        raise ValueError('عملیات معتبر نیست')
    rid=mali.shenase(data.get('rid'));version=mali.shenase(data.get('noskhe'))
    name=mali.matn(data.get('esm'),60,True) if action=='nam' else None
    table='mali_'+kind
    conn=database.ettesal()
    try:
        with conn:
            conn.execute('BEGIN IMMEDIATE')
            row=conn.execute('SELECT * FROM '+table+' WHERE id=? AND karbar_id=?',(rid,uid)).fetchone()
            if not row or row['noskhe']!=version:
                raise ValueError('اطلاعات تغییر کرده یا پیدا نشد؛ صفحه را تازه کن')
            if action=='nam':
                if name==row['esm']:raise ValueError('نام تغییری نکرده است')
                conn.execute('UPDATE '+table+' SET esm=?,noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(name,rid,uid))
            else:
                archived=int(action=='arshiv')
                if row['arshiv']==archived:raise ValueError('این وضعیت قبلا اعمال شده است')
                if archived:
                    if kind=='hesab':
                        if mali._mandeh_conn(conn,uid,rid)!=0:
                            raise ValueError('برای بایگانی حساب، موجودی واقعی ثبت شده آن باید صفر باشد؛ فقط جابه جایی واقعی پول را ثبت کن')
                        reserved=conn.execute('SELECT COALESCE(SUM(mablagh),0) AS n FROM mali_kenar WHERE karbar_id=? AND hesab_id=?',(uid,rid)).fetchone()['n']
                        if reserved:raise ValueError('ابتدا پول تخصیص داده شده از این حساب به هدف ها را آزاد کن')
                        if conn.execute("SELECT id FROM mali_sanad WHERE karbar_id=? AND hazf=0 AND vaziat='barname' AND (hesab_id=? OR maghsad_id=?)",(uid,rid,rid)).fetchone():
                            raise ValueError('این حساب تراکنش برنامه ریزی شده دارد؛ ابتدا آن را بررسی کن')
                        if conn.execute("SELECT b.id FROM mali_bedehi b WHERE b.karbar_id=? AND b.hesab_id=? AND b.laghv=0 AND b.mablagh>COALESCE((SELECT SUM(t.mablagh) FROM mali_tasvie t WHERE t.karbar_id=b.karbar_id AND t.bedehi_id=b.id AND t.hazf=0),0)",(uid,rid)).fetchone():
                            raise ValueError('این حساب به بدهی یا طلب جدید تسویه نشده وصل است؛ فعلا آن را فعال نگه دار')
                    else:
                        if conn.execute('SELECT id FROM mali_boodje WHERE karbar_id=? AND daste_id=? AND arshiv=0',(uid,rid)).fetchone():
                            raise ValueError('ابتدا بودجه فعال این دسته را بایگانی کن')
                        if conn.execute('SELECT id FROM mali_tekrar WHERE karbar_id=? AND daste_id=? AND tavaghof=0',(uid,rid)).fetchone():
                            raise ValueError('ابتدا پرداخت تکراری فعال این دسته را متوقف کن')
                        if conn.execute("SELECT id FROM mali_sanad WHERE karbar_id=? AND daste_id=? AND hazf=0 AND vaziat='barname'",(uid,rid)).fetchone():
                            raise ValueError('این دسته تراکنش برنامه ریزی شده دارد؛ ابتدا آن را بررسی کن')
                conn.execute('UPDATE '+table+' SET arshiv=?,noskhe=noskhe+1 WHERE id=? AND karbar_id=?',(archived,rid,uid))
            after=dict(conn.execute('SELECT * FROM '+table+' WHERE id=? AND karbar_id=?',(rid,uid)).fetchone())
            mali._event(conn,uid,kind,rid,action,dict(row),after)
    finally:conn.close()
