"""Read-only financial reporting, offline chart geometry and safe CSV export."""
import csv
import io
from datetime import timedelta
import database
import mali
import calendar_utils as taghvim

RANGHA=['#a88ae3','#62b9aa','#e39aab','#e3b77a','#7faad6','#ba9ac7','#a9bc86','#b49c87']


def _snapshot(uid):
    conn=database.ettesal()
    try:
        conn.execute('BEGIN')
        return {name:[dict(r) for r in conn.execute('SELECT * FROM mali_'+name+' WHERE karbar_id=? ORDER BY id',(uid,))]
                for name in ('hesab','daste','sanad','bedehi','tasvie','boodje','bargasht','sahm','moshtarak')}
    finally:conn.close()


def _months(az,ta):
    a=taghvim.parse(az);b=taghvim.parse(ta)
    count=(b.year-a.year)*12+b.month-a.month+1
    if count>60:raise ValueError('برای خوانایی گزارش، بازه را حداکثر ۶۰ ماه انتخاب کن')
    rows=[]
    for i in range(count):
        n=a.month-1+i;y=a.year+n//12;m=n%12+1
        rows.append(dict(key=f'{y:04d}-{m:02d}',label=f'{taghvim.MONTH_NAMES[m-1]} {y}',daramad=0,hazine=0,hazine_kol=0,bargasht=0))
    return rows


def _line(events,az,ta):
    start=taghvim.parse(az);end=taghvim.parse(ta);days=(end-start).days
    dates=[]
    if days<=62:
        dates=[(start+timedelta(days=i)).strftime('%Y-%m-%d') for i in range(days+1)]
    else:
        dates=[az]
        for r in _months(az,ta):
            y,m=map(int,r['key'].split('-'));last=f'{y:04d}-{m:02d}-{taghvim.days_in_month(y,m):02d}'
            if az<last<ta:dates.append(last)
        if ta!=az:dates.append(ta)
    events=sorted(events,key=lambda e:e['tarikh']);cursor=0;balance=0;points=[]
    for day in dates:
        while cursor<len(events) and events[cursor]['tarikh']<=day:
            balance+=events[cursor]['taghir'];cursor+=1
        points.append(dict(tarikh=day,mandeh=balance))
    low=min(p['mandeh'] for p in points);high=max(p['mandeh'] for p in points)
    # Ratios below are drawing coordinates ONLY; accounting and CSV remain integers.
    for i,p in enumerate(points):
        p['x']=round(50+(600*i/max(1,len(points)-1)),2)
        p['y']=round(130 if high==low else 220-180*(p['mandeh']-low)/(high-low),2)
    return dict(points=points,path=' '.join(f"{p['x']},{p['y']}" for p in points),low=low,high=high,
                noe='روزانه' if days<=62 else 'پایان ماه با ابتدا و انتهای بازه')


def gozaresh(uid,az,ta,hesab=''):
    az=mali.tarikh(az,future=True);ta=mali.tarikh(ta,future=True)
    if az>ta:raise ValueError('شروع بازه نباید بعد از پایان باشد')
    if ta>taghvim.today_string():raise ValueError('پایان گزارش واقعی نباید در آینده باشد')
    months=_months(az,ta);month_map={m['key']:m for m in months}
    data=_snapshot(uid);accounts=data['hesab'];cats={c['id']:c for c in data['daste']}
    account_id=mali.shenase(hesab) if str(hesab or '').strip() else None
    account_map={a['id']:a for a in accounts}
    if account_id is not None and account_id not in account_map:raise ValueError('حساب انتخاب شده معتبر نیست')
    selected={account_id} if account_id is not None else set(account_map)
    today=taghvim.today_string();events=[];costs={};income=expense=planned_in=planned_out=0
    import mali_taqsim
    import mali_moshtarak
    shared=[g for g in data['moshtarak'] if not g['laghv']]
    shared_map={g['sanad_id']:g for g in shared if g['noe']=='man'}
    consumption=mali_moshtarak.tasvir(data['sanad'],shared)
    split_map,projected_refunds=mali_taqsim.pakhsh(consumption,data['sahm'],[r for r in data['bargasht'] if r['tarikh']<=today])
    def add(day,aid,value,kind,note='',cat=''):
        if aid in selected and day<=today:
            events.append(dict(tarikh=day,hesab_id=aid,hesab=account_map[aid]['esm'],taghir=value,noe=kind,daste=cat,tozih=note))
    for a in accounts:add(a['tarikh_aval'],a['id'],a['aval'],'موجودی اولیه')
    for r in data['sanad']:
        if r['hazf']:continue
        in_range=az<=r['tarikh']<=ta
        if r['vaziat']=='barname':
            if in_range and r['hesab_id'] in selected:
                if r['noe']=='daramad':planned_in+=r['mablagh']
                elif r['noe']=='hazine':planned_out+=r['mablagh']
            continue
        if r['tarikh']>today:continue
        n=r['mablagh'];personal=shared_map[r['id']]['sahm_man'] if r['id'] in shared_map else n;category=cats[r['daste_id']]['esm'] if r['daste_id'] in cats else 'بدون دسته'
        if r['noe']=='enteghal':
            add(r['tarikh'],r['hesab_id'],-n,'انتقال خروجی',r['tozih'])
            add(r['tarikh'],r['maghsad_id'],n,'انتقال ورودی',r['tozih'])
        else:
            if r['noe']=='hazine':
                for part in split_map[r['id']]:
                    name=cats[part['daste_id']]['esm'] if part['daste_id'] in cats else 'بدون دسته'
                    if part['mablagh']:add(r['tarikh'],r['hesab_id'],-part['mablagh'],'هزینه',r['tozih'],name)
                if r['id'] in shared_map:add(r['tarikh'],r['hesab_id'],-(n-personal),'سهم پرداختی دیگران',shared_map[r['id']]['esm'])
            else:add(r['tarikh'],r['hesab_id'],n,'درآمد',r['tozih'],category)
            if in_range and r['hesab_id'] in selected:
                month_map[r['tarikh'][:7]][r['noe']]+=personal
                if r['noe']=='daramad':income+=n
                else:
                    month_map[r['tarikh'][:7]]['hazine_kol']+=personal
                    expense+=personal
                    for part in split_map[r['id']]:
                        if part['mablagh']:costs[part['daste_id']]=costs.get(part['daste_id'],0)+part['mablagh']
    # A cost paid by somebody else belongs only to the all-accounts consumption
    # view. Its zero-cash CSV row must not change the balance line or cash totals.
    noncash=0
    if account_id is None:
        for g in shared:
            if g['noe']!='digari' or g['tarikh']>today:continue
            category=cats[g['daste_id']]['esm'] if g['daste_id'] in cats else 'بدون دسته'
            events.append(dict(tarikh=g['tarikh'],hesab_id=0,hesab='بدون برداشت از حساب',taghir=0,noe='هزینه مشترک غیرنقدی',daste=category,tozih=g['esm']+' | سهم من: '+str(g['sahm_man'])+' تومان'))
            if az<=g['tarikh']<=ta:
                n=g['sahm_man'];expense+=n;noncash+=n
                month_map[g['tarikh'][:7]]['hazine']+=n;month_map[g['tarikh'][:7]]['hazine_kol']+=n
                costs[g['daste_id']]=costs.get(g['daste_id'],0)+n
    gross=expense;refunded=0;sources={r['id']:r for r in data['sanad']}
    active_refunds=projected_refunds
    for r in active_refunds:
        source=sources[r['sanad_id']];category=cats[r['daste_id']]['esm'] if r['daste_id'] in cats else 'بدون دسته'
        add(r['tarikh'],r['hesab_id'],r['mablagh'],'برگشت هزینه',f"هزینه شماره {r['sanad_id']}"+(' | '+r['tozih'] if r['tozih'] else ''),category)
        if az<=r['tarikh']<=ta and r['hesab_id'] in selected:
            refunded+=r['mablagh'];expense-=r['mablagh']
            month_map[r['tarikh'][:7]]['bargasht']+=r['mablagh'];month_map[r['tarikh'][:7]]['hazine']-=r['mablagh']
    loans={r['id']:r for r in data['bedehi']}
    for r in loans.values():
        if not r['laghv'] and r['mabda']=='jadid':
            add(r['tarikh'],r['hesab_id'],r['mablagh'] if r['noe']=='bedehi' else -r['mablagh'],
                'دریافت قرض' if r['noe']=='bedehi' else 'قرض دادن',r['shakhs'])
    for r in data['tasvie']:
        if not r['hazf']:
            kind=loans[r['bedehi_id']]['noe']
            add(r['tarikh'],r['hesab_id'],r['mablagh'] if kind=='talab' else -r['mablagh'],
                'وصول طلب' if kind=='talab' else 'پرداخت بدهی',loans[r['bedehi_id']]['shakhs']+(' | '+r['tozih'] if r['tozih'] else ''))
    ranged=sorted((e for e in events if az<=e['tarikh']<=ta),key=lambda e:(e['tarikh'],e['hesab_id']))
    before=sum(e['taghir'] for e in events if e['tarikh']<az)
    ending=before+sum(e['taghir'] for e in ranged)
    opening=sum(e['taghir'] for e in ranged if e['noe']=='موجودی اولیه')
    transfer=sum(e['taghir'] for e in ranged if e['noe'].startswith('انتقال'))
    loan_flow=sum(e['taghir'] for e in ranged if e['noe'] in ('دریافت قرض','قرض دادن','وصول طلب','پرداخت بدهی'))
    shared_flow=sum(e['taghir'] for e in ranged if e['noe']=='سهم پرداختی دیگران')+noncash
    # Donut shows top seven categories plus a precisely summed remainder.
    groups=[dict(esm=cats[k]['esm'] if k in cats else 'بدون دسته',mablagh=v) for k,v in costs.items()]
    groups.sort(key=lambda g:(-g['mablagh'],g['esm']))
    if len(groups)>8:groups=groups[:7]+[dict(esm='سایر دسته ها',mablagh=sum(g['mablagh'] for g in groups[7:]))]
    offset=0
    for i,g in enumerate(groups):
        share=100*g['mablagh']/gross
        g.update(rang=RANGHA[i],darsad=round(share,1),dash=round(share,5),offset=round(-offset,5));offset+=share
    # Budget caps are global per category, never account-specific. Each is calculated
    # over ITS OWN dates, not the report slice, and explicitly labelled in the UI.
    budgets=[]
    all_costs=[dict(r,daste_id=p['daste_id'],mablagh=p['mablagh']) for r in consumption if not r['hazf'] and r['vaziat']=='anjam' and r['noe']=='hazine' and r['tarikh']<=today for p in split_map[r['id']]]
    for b in data['boodje']:
        if b['az']>ta or b['ta']<az:continue
        spent=sum(r['mablagh'] for r in all_costs if r['daste_id']==b['daste_id'] and b['az']<=r['tarikh']<=b['ta'])
        gross_spent=spent
        credit=sum(r['mablagh'] for r in active_refunds if r['daste_id']==b['daste_id'] and b['az']<=r['tarikh']<=b['ta'])
        spent-=credit
        item=dict(b,esm=cats[b['daste_id']]['esm'],kharj=spent,hazine_kol=gross_spent,bargasht=credit,baghi=b['mablagh']-spent)
        scale=max(item['mablagh'],spent,1);item.update(cap_width=round(100*item['mablagh']/scale,3),spent_width=round(100*max(0,spent)/scale,3))
        budgets.append(item)
    max_flow=max([max(m['daramad'],m['hazine_kol'],m['bargasht']) for m in months]+[1])
    width=max(700,92*len(months)+80);step=(width-80)/len(months)
    for i,m in enumerate(months):
        m['x']=round(40+step*i+(step-84)/2,3)
        m.update(in_height=round(170*m['daramad']/max_flow,3),out_height=round(170*m['hazine_kol']/max_flow,3),refund_height=round(170*m['bargasht']/max_flow,3))
    return dict(az=az,ta=ta,hesab_id=account_id,hesabha=accounts,hesab_esm=account_map[account_id]['esm'] if account_id is not None else 'همه حساب ها',
        mahha=months,daramad=income,hazine=expense,hazine_kol=gross,bargasht_mablagh=refunded,ekhtelaf=income-expense,barname_daramad=planned_in,barname_hazine=planned_out,
        mandeh_aval=before,mandeh_payan=ending,aval_flow=opening,enteghal_flow=transfer,gharz_flow=loan_flow,moshtarak_flow=shared_flow,moshtarak_naghdi=noncash,
        daste_chart=groups,boodje_chart=budgets,line_chart=_line(events,az,ta),roydadha=ranged,
        tedad_roydad=len(ranged),chart_width=width,flow_max=max_flow)


def _safe(value):
    text=str(value)
    # Export only known numeric columns as numbers. User-controlled strings are
    # guarded against spreadsheet formulas, including leading whitespace/control chars.
    if text.lstrip().startswith(('=','+','-','@')) or text.startswith(('\t','\r','\n')):return "'"+text
    return text


def csv_matn(report):
    stream=io.StringIO(newline='');writer=csv.writer(stream)
    writer.writerow(['تاریخ شمسی','حساب','نوع حرکت','دسته','تغییر موجودی به تومان','توضیح'])
    for e in report['roydadha']:
        writer.writerow([e['tarikh'],_safe(e['hesab']),e['noe'],_safe(e['daste']),e['taghir'],_safe(e['tozih'])])
    return '\ufeff'+stream.getvalue()
