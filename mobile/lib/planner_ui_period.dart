part of 'planner_ui.dart';

// File 58 of 65. The period tracker: cycles, per-day symptom records, private
// notes, the estimate of the next cycle and the doctor report, attached to the
// real stored document of the account through file 48.
//
// What this file owns and what it does not:
//  * The record is ONE document, PlannerArea.period id 'state'. The document is
//    the only source of truth, so a second device sees the same cycles after
//    sync and nothing lives only in this run.
//  * The estimated date is an estimate, and the page says so in words. No
//    diagnosis, no fertile day and no medical advice is derived from it.
//  * An estimate never invents a cycle. Only the two explicit buttons change a
//    cycle, and a label such as spotting never starts or ends one.
//  * Turning the feature off only hides the page. Records are not deleted and
//    come back when it is turned on again.
//  * The period preferences are part of this same document, and
//    _periodSavePreferences58 below is the entry point the settings screen
//    (file 60) uses, so the two screens can never hold different numbers.
//
// The charts and the accepted look are unchanged: the ribbon, the colour
// legend, the compact option grid, the report and the private note.

// ---- option tables: the accepted labels, in their accepted order ----
//
// Every option belongs to exactly one group. The same text can appear in two
// groups (صورتی is both a blood colour and a spotting colour); the key of an
// option is therefore the pair (group, label), never the label alone. Nothing
// here merges, renames or reorders an accepted label.

const _periodGroupOrder58 = <String>[
  'jarayan', 'lakebini', 'rang_khoon', 'rang_lakebini', 'lakhte', 'sheddat_dard', 'mahal_dard',
  'ehsas', 'alaem', 'govaresh', 'poost', 'moo', 'sine', 'tarashoh', 'moraghebat', 'delkhah',
];

const _periodTitles58 = <String, String>{
  'jarayan': 'میزان خونریزی چقدر بود؟',
  'lakebini': 'لکه بینی داشتی؟',
  'rang_khoon': 'رنگ خون چطور بود؟',
  'rang_lakebini': 'رنگ لکه بینی چطور بود؟',
  'lakhte': 'لخته خون دیدی؟',
  'sheddat_dard': 'چقدر درد داشتی؟',
  'mahal_dard': 'کجای بدنت درد داشت؟',
  'ehsas': 'امروز چه احساسی داشتی؟',
  'alaem': 'چه علائم جسمی داشتی؟',
  'govaresh': 'وضعیت گوارشت چطور بود؟',
  'poost': 'چه علائم پوستی داشتی؟',
  'moo': 'وضعیت مو و پوست سرت چطور بود؟',
  'sine': 'چه علائمی در سینه داشتی؟',
  'tarashoh': 'وضعیت ترشحات چطور بود؟',
  'moraghebat': 'چه مراقبتی از خودت کردی؟',
  'delkhah': 'علامت های دیگر من',
};

const _periodOptions58 = <String, List<String>>{
  'jarayan': [
    'بدون خونریزی', 'کم', 'متوسط', 'زیاد',
  ],
  'lakebini': [
    'نداشتم', 'داشتم',
  ],
  'rang_khoon': [
    'صورتی', 'قرمز روشن', 'قرمز تیره', 'قهوه ای', 'نارنجی',
  ],
  'rang_lakebini': [
    'صورتی', 'قرمز روشن', 'قرمز تیره', 'قهوه ای', 'نارنجی',
  ],
  'lakhte': [
    'نداشتم', 'کوچک', 'بزرگ',
  ],
  'sheddat_dard': [
    'بدون درد', 'خفیف', 'متوسط', 'شدید',
  ],
  'mahal_dard': [
    'زیر شکم', 'کمر', 'سر', 'سینه', 'پاها',
  ],
  'ehsas': [
    'آرام', 'شاد', 'پرانرژی', 'قدردان', 'امیدوار', 'بی حوصله', 'مضطرب', 'عصبی', 'غمگین',
    'استرس', 'خسته ذهنی', 'تنها',
  ],
  'alaem': [
    'سردرد', 'بدن درد', 'خستگی', 'سرگیجه', 'تهوع', 'بی اشتهایی', 'پرخوری', 'نفخ', 'دل درد',
    'مشکل گوارش', 'بی خوابی', 'هیچ علامتی',
  ],
  'govaresh': [
    'هیچ علامتی', 'نفخ', 'تهوع', 'یبوست', 'اسهال', 'کم اشتهایی', 'پرخوری', 'میل به شیرینی',
  ],
  'poost': [
    'هیچ علامتی', 'جوش', 'خشکی پوست', 'چربی پوست', 'خارش', 'کهیر', 'لک', 'پوسته پوسته شدn',
  ],
  'moo': [
    'هیچ علامتی', 'ریزش مو', 'خشکی مو', 'چربی مو', 'خارش کف سر',
  ],
  'sine': [
    'هیچ علامتی', 'درد', 'حساسیت', 'ورم', 'خارش یا قرمزی', 'ترشح', 'توده', 'تغییر پوست یا شکل',
  ],
  'tarashoh': [
    'بدون ترشح', 'آبکی', 'چسبناک', 'کشدار', 'غلیظ', 'بوی غیرمعمول', 'خارش', 'خشکی',
  ],
  'moraghebat': [
    'استراحت', 'کیسه آب گرم', 'حرکت ملایم', 'مسکن خوردم',
  ],
  // The user's own labels live in the document, not in this table.
  'delkhah': [
  ],
};

// A single-choice group clears the rest when one label is picked.
const _periodSingle58 = <String>{
  'jarayan', 'lakebini', 'lakhte', 'rang_khoon', 'rang_lakebini', 'sheddat_dard',
};

// The label that means "nothing here"; keeping it means removing the rest.
const _periodAbsent58 = <String, String>{
  'alaem': 'هیچ علامتی',
  'govaresh': 'هیچ علامتی',
  'poost': 'هیچ علامتی',
  'moo': 'هیچ علامتی',
  'sine': 'هیچ علامتی',
  'tarashoh': 'بدون ترشح',
  'jarayan': 'بدون خونریزی',
  'lakebini': 'نداشتم',
  'lakhte': 'نداشتم',
  'sheddat_dard': 'بدون درد',
};

// Label to sticker name. A colour label has no sticker and is drawn as a
// swatch, exactly as accepted.
const _periodLabelSticker58 = <String, String>{
  'آرام': 'pd_chip_aram',
  'شاد': 'pd_chip_shad',
  'پرانرژی': 'pd_chip_porenerzhi',
  'قدردان': 'pd_chip_ghadrdan',
  'امیدوار': 'pd_chip_omidvar',
  'بی حوصله': 'pd_chip_bihosele',
  'مضطرب': 'pd_chip_mozlarab',
  'عصبی': 'pd_chip_asabi',
  'غمگین': 'pd_chip_ghamgin',
  'استرس': 'pd_chip_esteres',
  'خسته ذهنی': 'pd_chip_khastezehni',
  'تنها': 'pd_chip_tanha',
  'سردرد': 'pd_chip_sardard',
  'بدن درد': 'pd_chip_badandard',
  'خستگی': 'pd_chip_khastegi',
  'سرگیجه': 'pd_chip_sargije',
  'تهوع': 'pd_chip_tahavo',
  'بی اشتهایی': 'pd_chip_bieshtehai',
  'پرخوری': 'pd_chip_porkhori',
  'نفخ': 'pd_chip_nafkh',
  'دل درد': 'pd_chip_deldard',
  'مشکل گوارش': 'pd_chip_govaresh',
  'بی خوابی': 'pd_chip_bikhabi',
  'هیچ علامتی': 'pd_period_check',
  'راحت': 'pd_chip_khabrahat',
  'منقطع': 'pd_chip_khabmonghate',
  'کم': 'pd_period_blood_low',
  'متوسط': 'pd_period_blood_mid',
  'زیاد': 'pd_period_blood_high',
  'کرامپ': 'pd_dore_keramp',
  'کمردرد': 'pd_dore_kamardard',
  'میگرن': 'pd_chip_sardard',
  'حساسیت سینه': 'pd_dore_sine',
  'پف': 'pd_dore_pof',
  'جوش': 'pd_dore_joosh',
  'ریزش مو': 'pd_period_hair',
  'میل کم': 'pd_dore_meyl_kam',
  'میل زیاد': 'pd_dore_meyl_ziad',
  'مسکن خوردم': 'pd_dore_mosaken',
  'بدون خونریزی': 'pd_period_check',
  'نداشتم': 'pd_period_check',
  'داشتم': 'pd_period_spot',
  'بدون ترشح': 'pd_period_check',
  'بدون درد': 'pd_chip_aram',
  'خفیف': 'pd_h4',
  'شدید': 'pd_chip_deldard',
  'کوچک': 'pd_period_blood_low',
  'بزرگ': 'pd_period_blood_high',
  'زیر شکم': 'pd_chip_deldard',
  'کمر': 'pd_dore_kamardard',
  'سر': 'pd_chip_sardard',
  'سینه': 'pd_dore_sine',
  'پاها': 'pd_chip_badandard',
  'کم اشتهایی': 'pd_chip_bieshtehai',
  'میل به شیرینی': 'pd_period_sweet',
  'یبوست': 'pd_chip_govaresh',
  'اسهال': 'pd_period_tissue',
  'خشکی پوست': 'pd_period_skin',
  'چربی پوست': 'pd_period_bubbles',
  'خارش': 'pd_period_itch',
  'کهیر': 'pd_period_sneeze',
  'لک': 'pd_dore_joosh',
  'پوسته پوسته شدن': 'pd_period_skin',
  'خشکی مو': 'pd_period_hair',
  'چربی مو': 'pd_period_bubbles',
  'خارش کف سر': 'pd_period_itch',
  'درد': 'pd_chip_deldard',
  'حساسیت': 'pd_dore_sine',
  'ورم': 'pd_dore_pof',
  'خارش یا قرمزی': 'pd_period_itch',
  'ترشح': 'pd_period_bubbles',
  'توده': 'pd_dore_joosh',
  'تغییر پوست یا شکل': 'pd_period_skin',
  'آبکی': 'pd_dore_kam',
  'چسبناک': 'pd_period_bubbles',
  'کشدار': 'pd_period_bubbles',
  'غلیظ': 'pd_period_bubbles',
  'بوی غیرمعمول': 'pd_period_sneeze',
  'خشکی': 'pd_period_skin',
  'استراحت': 'pd_period_rest',
  'کیسه آب گرم': 'pd_period_hot',
  'حرکت ملایم': 'pd_period_walk',
};
// ---- the accepted message banks ----
//
// Each element is one literal on its own line: no two literals here are ever
// adjacent, so Dart never joins them silently. Composed sentences are
// byte-identical to the accepted sentences; nothing is added, shortened or
// reworded. In the workspace all 365 daily strings and all 1000 context
// strings were rebuilt from these tables and compared with the accepted bank
// character by character, and the counts 73 x 5 and 10 x 10 were checked.
//
// daily message of day n (0..364) = dailyStems[n % 73] + dailyEnds[n ~/ 73]
// context message i (0..99)       = contextStems[context][i % 10] + contextEnds[i ~/ 10]

const _periodDailyStems58 = <String>[
  'ارزش تو با تعداد کارهای انجام شده اندازه گیری نمی شود. ',
  'برای محترم بودن لازم نیست همیشه سرحال باشی. ',
  'آهسته پیش رفتن هم بخشی از زندگی است. ',
  'روزهای کم انرژی از ارزش تو کم نمی کنند. ',
  'لازم نیست هر احساست را برای دیگران توضیح بدهی. ',
  'حق داری برای خودت فضای آرام تری بخواهی. ',


  'مرزهای شخصی تو شایسته احترام هستند. ',
  'بدنت لازم نیست شبیه بدن دیگری باشد. ',
  'استراحت جایزه پایان کار نیست؛ بخشی از زندگی است. ',
  'می توانی هم قوی باشی و هم از کسی کمک بخواهی. ',
  'یک روز دشوار، تعریف کامل زندگی تو نیست. ',
  'ثبت نکردن یک روز به معنی شکست نیست. ',
  'لازم نیست برای مهربانی با خودت دلیل بیاوری. ',
  'تغییر حال و انرژی تو را کم ارزش نمی کند. ',
  'حق داری برنامه ات را متناسب با توان امروزت تغییر بدهی. ',
  'زندگی مسابقه تحمل خستگی نیست. ',
  'تو بیشتر از یک عدد، یک نمودار یا یک نمره هستی. ',
  'لازم نیست در هر روز شبیه روز قبلت باشی. ',
  'خواسته های کوچک تو هم شنیدنی هستند. ',
  'می توانی به چیزی که برایت زیاد است نه بگویی. ',
  'نیاز به خلوت، نشانه بی علاقگی به دیگران نیست. ',
  'احساسات تو برای واقعی بودن نیاز به تایید دیگران ندارند. ',
  'تو موظف نیستی همیشه حال دیگران را بهتر کنی. ',
  'زمانی که به خودت اختصاص می دهی بیهوده نیست. ',
  'بدنت قرار نیست هر روز عملکرد یکسانی داشته باشد. ',
  'می توانی بدون مقایسه با دیگران از خودت مراقبت کنی. ',
  'ارزش تو به ظاهر پوست و مو وابسته نیست. ',
  'روزی که فقط از پس ضروریات برآمده ای هم روز زندگی توست. ',
  'حق داری درباره آنچه تجربه می کنی حرف بزنی. ',
  'حریم خصوصی تو مهم است؛ لازم نیست همه چیز را به اشتراک بگذاری. ',
  'استراحت کردن نیاز به عذرخواهی ندارد. ',
  'همه تجربه ها لازم نیست به دستاورد تبدیل شوند. ',
  'امروز می تواند متفاوت باشد، بدون اینکه درست یا غلط نام بگیرد. ',
  'گوش دادن به خودت با خودخواه بودن یکی نیست. ',
  'برنامه خوب جایی برای تغییر و انعطاف هم دارد. ',
  'نیازهای تو در میان کارهای روزانه گم شدنی نیستند. ',
  'تو لازم نیست برای دوست داشتنی بودن بی نقص باشی. ',
  'کمک گرفتن چیزی از استقلال تو کم نمی کند. ',
  'حق داری کاری را به وقت مناسب تری موکول کنی. ',
  'مراقبت از خودت شکل یکسان و اجباری ندارد. ',
  'احساس خستگی، داوری درباره شخصیت تو نیست. ',
  'می توانی امروز به جای توضیح زیاد، فقط حد و مرزت را بیان کنی. ',
  'تجربه شخصی تو لازم نیست با تجربه دوستت یکسان باشد. ',
  'آرام بودن همیشگی، شرط خوب بودن نیست. ',
  'زندگی تو فقط روزهای پرانرژی اش نیست. ',
  'حق داری نظر و انتخابت را عوض کنی. ',
  'انجام کمتر همیشه به معنی اهمیت دادن کمتر نیست. ',
  'خودت هم یکی از آدم هایی هستی که شایسته توجه توست. ',
  'هیچ نموداری نمی تواند همه تجربه تو را توصیف کند. ',
  'جا گذاشتن یک کار، همه تلاش های قبلی را پاک نمی کند. ',
  'می توانی هم از چیزی ناراحت باشی و هم برای خودت احترام قائل بمانی. ',
  'برای شنیده شدن لازم نیست حال خودت را کوچک جلوه بدهی. ',
  'توان امروزت را می شود بدون سرزنش دید. ',
  'مقایسه نکردن، جا را برای شناخت بهتر خودت باز می کند. ',
  'حق داری درباره بدنت با واژه های محترمانه حرف بزنی. ',
  'قرار نیست هر روزت برای دیگران قابل توضیح باشد. ',
  'خوب بودن تو به همیشه در دسترس بودن وابسته نیست. ',
  'می توانی فرصت پاسخ دادن را برای خودت نگه داری. ',
  'خواستن حمایت، چیزی برای شرمندگی نیست. ',
  'این صفحه دفتر مشاهده است، نه کارنامه قضاوت تو. ',
  'تجربه امروزت می تواند ثبت شود، بدون اینکه برچسبی به تو بزند. ',
  'حالت هرچه باشد، احترام به خودت همچنان حق توست. ',
  'حق داری بین مسئولیت هایت جایی هم برای خودت داشته باشی. ',
  'مراقبت از خودت لازم نیست شبیه تصویرهای شبکه های اجتماعی باشد. ',
  'بدن تو موضوع مسابقه و رتبه بندی نیست. ',
  'می توانی از موفقیت دیگران خوشحال باشی، بدون کوچک کردن مسیر خودت. ',
  'حس نکردن انگیزه، ارزش و توانایی تو را تعریف نمی کند. ',
  'هیچ روزی مجبور نیست نمایش بی نقصی از زندگی تو باشد. ',
  'تو مجاز هستی در مورد اطلاعات شخصی ات تصمیم بگیری. ',
  'یک انتخاب کوچک و مهربانانه هم می تواند برای تو مهم باشد. ',
  'حق داری توقع های نامتناسب با توانت را دوباره بررسی کنی. ',
  'داشتن روزی معمولی، چیزی برای شرمندگی نیست. ',
  'تو لازم نیست برای پذیرفته شدن نیازهایت را نادیده بگیری. ',
];

const _periodDailyEnds58 = <String>[
  'این یادآوری برای همراهی است، نه افزودن یک وظیفه تازه.',
  'اینجا قرار نیست به خودت نمره بدهی.',
  'لازم نیست امروز چیزی را به کسی ثابت کنی.',
  'جای تو در زندگی خودت محفوظ است، حتی در روزهای سخت.',
  'نگاه مهربان به خودت می تواند کنار واقع بینی بماند.',
];

const _periodContextStems58 = <String, List<String>>{
  'pishdore': <String>[
    'زمان احتمالی دوره نزدیک است؛ اگر بیرون می روی، همراه داشتن وسایل دلخواه پریود می تواند خیال تو را راحت تر کند. ',
    'یادآوری نزدیک دوره فقط یک برآورد است؛ اگر دوست داری وسایل مورد نیازت را در کیف بگذار. ',
    'برای روزهای نزدیک زمان احتمالی، می توانی از قبل جای وسایل پریودت را مشخص کنی. ',
    'ممکن است زمان دوره با برآورد فرق کند؛ همراه داشتن وسایل شخصی انتخاب خودت است. ',
    'اگر در این روزها رفت و آمد داری، بد نیست وسایل پریود دلخواهت در دسترس باشد. ',
    'این یادآوری برای آمادگی نزدیک زمان احتمالی است، نه اعلام قطعی شروع دوره؛ وسایل مورد نیازت را اگر خواستی کنار بگذار. ',
    'نزدیک زمان احتمالی دوره، داشتن وسایل دلخواه در کیف می تواند یکی از دغدغه های روز را کمتر کند. ',
    'اگر آماده بودن برایت مهم است، می توانی پیش از بیرون رفتن وسایل پریودت را بررسی کنی. ',
    'تقویم فقط زمان احتمالی را نشان می دهد؛ وسایل شخصی را به شکلی که خودت راحتی آماده نگه دار. ',
    'روزهای پیش رو ممکن است با دوره همزمان شوند؛ همراه داشتن وسایل دلخواه پریود یک انتخاب برای آمادگی است. ',
  ],
  'dore': <String>[
    'برای این روزها دوره ثبت کرده ای؛ لازم نیست توانت را با روزهای دیگر یکسان بدانی. ',
    'در روزهای ثبت شده دوره، کم و زیاد شدن توانت چیزی برای سرزنش نیست. ',
    'اینکه دوره را ثبت کرده ای، تو را موظف به تحمل بی صدای تجربه ات نمی کند. ',
    'روز دوره هم بخشی از زندگی توست، نه آزمون قدرت تحمل. ',
    'اگر امروز همزمان با دوره است، حق داری نیازهایت را جدی بگیری. ',
    'ثبت دوره فقط بخشی از تجربه تو را نشان می دهد و همه حال تو را توضیح نمی دهد. ',
    'در روزهای دوره، لازم نیست برای هر تغییر برنامه از خودت دفاع کنی. ',
    'می توانی روز ثبت شده دوره را بدون مقایسه با تجربه دیگران بگذرانی. ',
    'دوره ثبت شده، شخصیت و ارزش تو را تعریف نمی کند. ',
    'در این روزهای ثبت شده هم اختیار گفتن یا نگفتن اطلاعات شخصی با توست. ',
  ],
  'dard': <String>[
    'دردی که ثبت کرده ای شایسته شنیده شدن است، نه کوچک شمردن. ',
    'لازم نیست میزان دردت را با درد دیگری مقایسه کنی. ',
    'برای بیان ناراحتی لازم نیست اول ثابت کنی که به اندازه کافی شدید است. ',
    'ثبت درد فقط شرح تجربه توست و به تنهایی علت آن را مشخص نمی کند. ',
    'حق داری درباره دردی که تجربه می کنی با واژه های خودت حرف بزنی. ',
    'درد ثبت شده چیزی از ارزش و توانمندی تو کم نمی کند. ',
    'لازم نیست برای خوشایند دیگران ناراحتی بدنت را پنهان کنی. ',
    'تحمل بیشتر درد، معیار قوی تر بودن نیست. ',
    'می توانی برای توصیف درد از زمان و شدت تجربه خودت کمک بگیری، بدون مقایسه با دیگران. ',
    'یک برچسب درد تمام داستان روز تو نیست، اما بخش مهمی از تجربه توست. ',
  ],
  'khastegi': <String>[
    'خستگی ثبت شده را لازم نیست با تنبلی یکی بدانی. ',
    'کم بودن انرژی، داوری درباره شخصیت تو نیست. ',
    'وقتی انرژی کمتر است، تغییر دادن انتظارها از خودت قابل احترام است. ',
    'خستگی تو برای واقعی بودن به تایید یک نمودار نیاز ندارد. ',
    'ثبت خستگی به معنی کم ارزش بودن تلاش امروزت نیست. ',
    'لازم نیست برای کم انرژی بودن از کسی عذرخواهی کنی. ',
    'روز کم انرژی هم می تواند بدون مقایسه با دیروز دیده شود. ',
    'خستگی بدنت را لازم نیست پشت ظاهر همیشه سرحال پنهان کنی. ',
    'توان کمتر امروز، همه توانایی های تو را پاک نمی کند. ',
    'این ثبت فقط می گوید امروز چه تجربه ای داشته ای، نه اینکه باید چه کسی باشی. ',
  ],
  'ehsas': <String>[
    'احساسی که ثبت کرده ای، برای شنیده شدن نیاز به توجیه کامل ندارد. ',
    'لازم نیست هر احساس دشوار را فوری به حس مثبت تبدیل کنی. ',
    'می توانی احساست را نام ببری، بدون اینکه خودت را با آن تعریف کنی. ',
    'احساس امروزت همه شخصیت تو نیست. ',
    'غم یا نگرانی ثبت شده را لازم نیست برای راحتی دیگران کوچک جلوه بدهی. ',
    'حق داری از گفتن جزئیات احساست صرف نظر کنی. ',
    'ثبت احساس، دعوت به شناخت خودت است و قرار نیست به قضاوت تبدیل شود. ',
    'لازم نیست از خودت انتظار آرامش همیشگی داشته باشی. ',
    'تو می توانی احساس دشواری داشته باشی و همچنان شایسته احترام باشی. ',
    'تجربه عاطفی تو قرار نیست با حال آدم های اطرافت یکسان باشد. ',
  ],
  'govaresh': <String>[
    'ناراحتی گوارشی ثبت شده بخشی از تجربه امروز توست، نه موضوع خجالت. ',
    'حق داری درباره ناراحتی بدنت محترمانه و روشن حرف بزنی. ',
    'ثبت گوارش به تنهایی علت ناراحتی را روشن نمی کند. ',
    'لازم نیست ناراحتی گوارشی را برای دیگران بی اهمیت جلوه بدهی. ',
    'یک علامت گوارشی تمام روزت را تعریف نمی کند، اما نادیده گرفتنی هم نیست. ',
    'تجربه گوارشی تو لازم نیست شبیه تجربه دیگران باشد. ',
    'این ثبت برای به خاطر سپردن تجربه توست، نه قضاوت درباره بدنت. ',
    'حق داری در توضیح ناراحتی گوارشی، حریم خصوصی خودت را نگه داری. ',


    'واژه های ساده خودت برای شرح احساس بدنت هم ارزشمند هستند. ',
    'احساس ناراحتی گوارشی چیزی برای سرزنش خودت نیست. ',
  ],
  'poost': <String>[
    'تغییر پوستی ثبت شده چیزی از ارزش تو کم نمی کند. ',
    'پوست تو لازم نیست همیشه شبیه عکس های ویرایش شده باشد. ',
    'ثبت علامت پوست به تنهایی درباره علت آن نتیجه نمی دهد. ',
    'لازم نیست بابت ظاهر امروز پوستت به کسی توضیح بدهی. ',
    'حق داری درباره ناراحتی پوستی ات بدون شرمندگی حرف بزنی. ',
    'یک تغییر در پوست، تعریف زیبایی یا ارزش تو نیست. ',
    'پوستت موضوع نمره دادن دیگران به تو نیست. ',
    'مقایسه پوست خودت با تصویرهای تبلیغاتی، شرط مراقبت از آن نیست. ',
    'تجربه پوستی امروزت می تواند ثبت شود، بدون قضاوت درباره خودت. ',
    'این علامت پوستی بخشی از تجربه بدنت است، نه خلاصه هویت تو. ',
  ],
  'moo': <String>[
    'تغییر مو یا پوست سر ثبت شده، ارزش و هویت تو را تعیین نمی کند. ',
    'لازم نیست ظاهر موهایت همیشه مطابق انتظار دیگران باشد. ',
    'ثبت وضعیت مو و پوست سر به تنهایی علت تغییر را مشخص نمی کند. ',
    'حق داری درباره ناراحتی پوست سرت با واژه های خودت صحبت کنی. ',
    'موهایت موضوع مسابقه با تصویرهای شبکه های اجتماعی نیستند. ',
    'تغییر ظاهر مو چیزی برای شرمندگی یا سرزنش خودت نیست. ',
    'تجربه امروز مو و پوست سرت می تواند بدون مقایسه ثبت شود. ',
    'این ثبت فقط بخشی از تجربه بدنت را نگه می دارد و تعریف کامل تو نیست. ',
    'نگرانی درباره تغییر مو را لازم نیست برای دیگران بی اهمیت جلوه بدهی. ',
    'حق داری در مورد تغییرات مو و پوست سرت حریم شخصی داشته باشی. ',
  ],
  'sine': <String>[
    'علامتی که در سینه ثبت کرده ای، برای توصیف شدن نیاز به شرمندگی ندارد. ',
    'حق داری اطلاعات مربوط به سینه ات را خصوصی نگه داری. ',
    'این ثبت سینه به تنهایی تشخیص یا توضیح علت نیست. ',
    'در بیان ناراحتی سینه، راحتی و حریم تو مهم هستند. ',
    'لازم نیست تجربه سینه خودت را با تجربه دیگران مقایسه کنی. ',
    'ثبت تغییر سینه قرار نیست به قضاوت درباره شکل بدنت تبدیل شود. ',
    'احساس ناراحتی در سینه را لازم نیست به خاطر خجالت کوچک جلوه بدهی. ',
    'واژه های ساده و محترمانه تو برای توضیح علامت سینه کافی هستند. ',
    'این برچسب درباره سینه، همه تجربه و حال تو را توصیف نمی کند. ',
    'در انتخاب اینکه علامت سینه را با چه کسی در میان بگذاری، اختیار با توست. ',
  ],
  'tarashoh': <String>[
    'اطلاعات ترشح ثبت شده شخصی است و اختیار اشتراک آن با توست. ',
    'شرح تجربه ترشح چیزی برای شرمندگی نیست. ',
    'ثبت وضعیت ترشح به تنهایی طبیعی بودن، علت یا تشخیص را مشخص نمی کند. ',
    'حق داری درباره این تجربه بدنت با احترام حرف بزنی. ',
    'لازم نیست برای خصوصی نگه داشتن اطلاعات ترشح توضیح اضافه بدهی. ',
    'تجربه امروز ترشح می تواند بدون قضاوت درباره بدنت ثبت شود. ',
    'این ثبت شخصی قرار نیست به برچسبی درباره پاکیزگی یا ارزش تو تبدیل شود. ',
    'واژه های روشن و ساده برای توصیف تجربه ترشح هم محترمانه اند. ',
    'مقایسه اطلاعات ترشح با تجربه دیگران جای شناخت شخصی تو را نمی گیرد. ',
    'این بخش برای نگه داشتن ثبت توست، نه نتیجه گیری پزشکی از یک علامت. ',
  ],
};

const _periodContextEnds58 = <String>[
  'لازم نیست با خودت تند حرف بزنی.',
  'حریم و راحتی تو در این تجربه مهم است.',
  'اینجا می توانی بدون نمره و مقایسه ثبت کنی.',
  'قرار نیست برای خوب بودن، همیشه حال خوبی داشته باشی.',
  'تجربه شخصی تو شایسته احترام است.',
  'این همراهی قرار نیست وظیفه تازه ای به روزت اضافه کند.',
  'در گفتن یا نگفتن جزئیات، انتخاب با توست.',
  'خودت را به خاطر تجربه امروزت سرزنش نکن.',
  'همه روزهای تو لازم نیست شبیه هم باشند.',
  'تو بیشتر از برچسب های این صفحه هستی.',
];

// ---- models ----
//
// A cycle is a start day and, once closed, an end day. A day record holds the
// chosen labels per group plus one private note. Nothing in these models knows
// about widgets, files or the network; the page maps them to one document.

class _PeriodCycle58 {
  final int id;
  final DateTime start;
  DateTime? end;

  _PeriodCycle58(this.id, this.start, {this.end});

  int? get length => end == null ? null : end!.difference(start).inDays + 1;
}

class _PeriodDay58 {
  final groups = <String, Set<String>>{};
  String note = '';

  bool get recorded =>
      note.trim().isNotEmpty || groups.values.any((value) => value.isNotEmpty);

  _PeriodDay58 copy() {
    final result = _PeriodDay58()..note = note;
    for (final entry in groups.entries) {
      result.groups[entry.key] = Set<String>.of(entry.value);
    }
    return result;
  }
}

class _PeriodPreferences58 {
  bool support = true;
  bool reminder = false;
  int minute = 540;
  int before = 3;

  _PeriodPreferences58 copy() => _PeriodPreferences58()
    ..support = support
    ..reminder = reminder
    ..minute = minute
    ..before = before;
}

// A whole read of the period document, used for undo and for the re-read that
// proves a write landed.
class _PeriodSnapshot58 {
  final Map<String, _PeriodDay58> days;
  final List<_PeriodCycle58> cycles;
  final List<String> custom;
  final _PeriodPreferences58 preferences;
  final int cycleNextId;

  const _PeriodSnapshot58(
    this.days,
    this.cycles,
    this.custom,
    this.preferences,
    this.cycleNextId,
  );
}

// A document that contradicts its own rules. Refused, never half applied.
class _PeriodRefusal58 implements Exception {
  final String reason;
  const _PeriodRefusal58(this.reason);

  @override
  String toString() => reason;
}

// The day key of a calendar day: yyyy-mm-dd, the same text used by every other
// stored page, so a day cannot be confused with a moment.
String _periodKey58(DateTime day) => _moneyDate(_progressDate(day));

bool _periodValidDay58(String key) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key);
  if (match == null) return false;
  final year = int.parse(match[1]!);
  final month = int.parse(match[2]!);
  final day = int.parse(match[3]!);
  if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31) {
    return false;
  }
  final value = DateTime.utc(year, month, day);
  return value.month == month && value.day == day;
}

// ---- prediction, kept apart from the page ----
//
// These functions only read; they never write, never save and never round a
// count into money. The answer is an estimate from the user's own records and
// the page says so in words.

int _periodRound58(double value) {
  final whole = value.floor();
  return value - whole == .5 ? (whole.isEven ? whole : whole + 1) : value.round();
}

List<int> _periodCycleLengths58(List<_PeriodCycle58> history) => [
  for (var i = 1; i < history.length; i++)
    history[i - 1].start.difference(history[i].start).inDays,
];

int _periodMeanCycle58(List<_PeriodCycle58> history) {
  final values = _periodCycleLengths58(history)
    ..removeWhere((value) => value < 15 || value > 60);
  final kept = values.take(6).toList();
  if (kept.isEmpty) return 28;
  return _periodRound58(kept.reduce((a, b) => a + b) / kept.length);
}

int _periodMeanDuration58(List<_PeriodCycle58> history) {
  final values = [
    for (final cycle in history)
      if (cycle.end != null) cycle.end!.difference(cycle.start).inDays + 1,
  ]..removeWhere((value) => value < 1 || value > 15);
  final kept = values.take(6).toList();
  if (kept.isEmpty) return 5;
  return _periodRound58(kept.reduce((a, b) => a + b) / kept.length);
}

DateTime? _periodPredicted58(List<_PeriodCycle58> history, List<_PeriodCycle58> cycles) {
  if (cycles.isEmpty || history.isEmpty) return null;
  return history.first.start.add(Duration(days: _periodMeanCycle58(history)));
}

bool _periodActual58(List<_PeriodCycle58> cycles, DateTime day, DateTime today) => cycles.any(
      (cycle) => !day.isBefore(cycle.start) && !day.isAfter(cycle.end ?? today),
    );

bool _periodProbable58(DateTime? predicted, int duration, DateTime day) {
  if (predicted == null) return false;
  return !day.isBefore(predicted) && day.isBefore(predicted.add(Duration(days: duration)));
}

// Which support context the message of today uses. The order is the accepted
// order; the first match wins and one message per day is enough.
String? _periodContextOf58({
  required Map<String, Set<String>> groups,
  required DateTime? predicted,
  required bool ongoing,
  required DateTime today,
  required int before,
  required String? sleepQuality,
}) {
  bool has(String group, [Set<String> absent = const <String>{}]) =>
      (groups[group] ?? <String>{}).difference(absent).isNotEmpty;
  if (predicted != null && !ongoing) {
    final remaining = predicted.difference(today).inDays;


    if (remaining >= 0 && remaining <= before) return 'pishdore';
  }
  if (has('sheddat_dard', {'بدون درد'}) ||
      has('mahal_dard') ||
      (groups['alaem'] ?? <String>{}).intersection({'سردرد', 'بدن درد', 'دل درد'}).isNotEmpty) {
    return 'dard';
  }
  if ((groups['alaem'] ?? <String>{}).intersection({'خستگی', 'بی خوابی'}).isNotEmpty ||
      sleepQuality == 'بی خوابی') {
    return 'khastegi';
  }
  if ((groups['ehsas'] ?? <String>{}).intersection({
        'بی حوصله', 'مضطرب', 'عصبی', 'غمگین', 'استرس', 'خسته ذهنی', 'تنها',
      }).isNotEmpty) {
    return 'ehsas';
  }
  for (final group in const ['govaresh', 'poost', 'moo', 'sine', 'tarashoh']) {
    if (has(group, {_periodAbsent58[group]!})) return group;
  }
  return ongoing ? 'dore' : null;
}

// ---- storage ----
//
// One document for the account: PlannerArea.period, id 'state'. The document is
// the only source of period data, so a second device sees the same records after
// sync and nothing lives only in this run.

Map<String, Object?> _periodEncode58({
  required Map<String, _PeriodDay58> days,
  required List<_PeriodCycle58> cycles,
  required List<String> custom,
  required _PeriodPreferences58 preferences,
  required int nextId,
}) {
  final dayMap = <String, Object?>{};
  final keys = days.keys.toList()..sort();
  for (final key in keys) {
    final day = days[key]!;
    if (!day.recorded) continue;
    final groups = <String, Object?>{};
    for (final group in _periodGroupOrder58) {
      final labels = (day.groups[group] ?? <String>{}).toList()..sort();
      if (labels.isNotEmpty) groups[group] = labels;
    }
    dayMap[key] = <String, Object?>{'note': day.note, 'groups': groups};
  }
  return <String, Object?>{
    'schema': 1,
    'nextId': nextId,
    'days': dayMap,
    'cycles': [
      for (final cycle in cycles)
        <String, Object?>{
          'id': cycle.id,
          'start': _periodKey58(cycle.start),
          'end': cycle.end == null ? null : _periodKey58(cycle.end!),
        },
    ],
    'custom': custom,
    'prefs': <String, Object?>{
      'support': preferences.support,
      'reminder': preferences.reminder,
      'minute': preferences.minute,
      'before': preferences.before,
    },
  };
}

_PeriodSnapshot58 _periodDecode58(Map<String, Object?> data) {
  _uiSchema(data);
  final nextId = _uiInt(data['nextId'], min: 1);
  final custom = <String>[];
  for (final item in _uiList(data['custom'])) {
    final label = _uiString(item, max: 60);
    if (custom.contains(label)) throw const FormatException('Duplicate custom label.');
    if (custom.length >= 60) throw const FormatException('Too many custom labels.');
    custom.add(label);
  }
  final days = <String, _PeriodDay58>{};
  final dayMap = _uiMap(data['days']);
  for (final entry in dayMap.entries) {
    final key = entry.key;
    if (!_periodValidDay58(key)) throw const FormatException('Invalid stored day.');
    final value = _uiMap(entry.value);
    final day = _PeriodDay58()..note = _uiString(value['note'], max: 2000, empty: true);
    final groups = _uiMap(value['groups']);
    for (final group in groups.entries) {
      final name = group.key;
      if (!_periodOptions58.containsKey(name)) throw const FormatException('Unknown group.');
      if (day.groups.containsKey(name)) throw const FormatException('Duplicate group.');
      final labels = <String>{};
      for (final item in _uiList(group.value)) {
        final label = _uiString(item, max: 60);
        if (!labels.add(label)) throw const FormatException('Duplicate label.');
        final allowed = name == 'delkhah'
            ? custom.contains(label)
            : (_periodOptions58[name] ?? const <String>[]).contains(label);
        if (!allowed) throw const FormatException('Label does not belong to this group.');
        if (labels.length > 12) throw const FormatException('Too many labels on one day.');
      }
      // The rules the page itself enforces; a stored file must not contradict them.
      if (_periodSingle58.contains(name) && labels.length > 1) {
        throw const FormatException('Single-choice group holds more than one label.');
      }
      final absent = _periodAbsent58[name];
      if (absent != null && labels.contains(absent) && labels.length > 1) {
        throw const FormatException('The "nothing here" label excludes the others.');
      }
      day.groups[name] = labels;
    }
    if (day.recorded) days[key] = day;
  }
  final cycles = <_PeriodCycle58>[];
  final ids = <int>{};
  final seenStarts = <String>{};
  for (final item in _uiList(data['cycles'])) {
    final value = _uiMap(item);
    final id = _uiInt(value['id'], min: 1);
    if (!ids.add(id)) throw const FormatException('Duplicate cycle ID.');
    final start = _progressDate(_uiDate(value['start']));
    final endValue = value['end'];
    final end = endValue == null ? null : _progressDate(_uiDate(endValue));
    if (end != null && end.isBefore(start)) throw const FormatException('Cycle ends before it starts.');
    if (!seenStarts.add(_periodKey58(start))) throw const FormatException('Two cycles start on one day.');
    if (end != null && end.difference(start).inDays > 20) {
      throw const FormatException('Cycle longer than twenty days is not accepted.');
    }
    cycles.add(_PeriodCycle58(id, start, end: end));
  }
  var highest = nextId;
  for (final id in ids) {
    if (id >= highest) highest = id + 1;
  }
  final prefsMap = _uiMap(data['prefs']);
  final preferences = _PeriodPreferences58()
    ..support = _uiBool(prefsMap['support'])
    ..reminder = _uiBool(prefsMap['reminder'])
    ..minute = _uiInt(prefsMap['minute'], max: 1439)
    ..before = _uiInt(prefsMap['before'], min: 1, max: 7);
  return _PeriodSnapshot58(days, cycles, custom, preferences, highest);
}

// Writes the preferences of the period tab without needing the tab to be open.
// The settings screen (file 60) calls this; the page reads the same document,
// so the two can never disagree.
Future<String?> _periodSavePreferences58(
  _UiSession session,
  _PeriodPreferences58 preferences,
) async {
  try {
    final document = await session.controller.readState(PlannerArea.period);
    _PeriodSnapshot58 snapshot;
    if (document == null) {
      snapshot = _PeriodSnapshot58({}, const [], const [], preferences.copy(), 1);
    } else {
      snapshot = _periodDecode58(document.data);
      snapshot = _PeriodSnapshot58(
        snapshot.days,
        snapshot.cycles,
        snapshot.custom,
        preferences.copy(),
        snapshot.cycleNextId,
      );
    }
    await session.controller.saveState(
      area: PlannerArea.period,
      expectedLocalRevision: document?.localRevision ?? 0,
      data: _periodEncode58(
        days: snapshot.days,
        cycles: snapshot.cycles,
        custom: snapshot.custom,
        preferences: snapshot.preferences,
        nextId: snapshot.cycleNextId,
      ),
    );
    return null;
  } on PlannerConcurrentWrite {
    return 'نسخه ذخیره شده عوض شد؛ تنظیمات پریود ثبت نشد. صفحه را دوباره باز کن.';
  } on PlannerStorageFailure {
    return 'ثبت تنظیمات پریود در حافظه دستگاه انجام نشد.';
  } on FormatException {
    return 'اطلاعات پریود خوانده نشد؛ تنظیمات ثبت نشد.';
  }
}

String _periodFailure58(Object error) {
  if (error is _PeriodRefusal58) return error.reason;
  if (error is PlannerConcurrentWrite) {
    return 'نسخه ذخیره شده عوض شد. اطلاعات دوباره خوانده می شود؛ اگر تغییرت را می بینی دوباره ثبت نکن.';
  }
  return 'ثبت در حافظه دستگاه انجام نشد. تغییر قبلی حفظ شده و بعدا دوباره تلاش می شود.';
}

// ---- the page ----

class _PeriodPage58 extends StatefulWidget {
  final VoidCallback onBack;
  final bool enabled;
  final _PeriodPreferences58 preferences;
  final VoidCallback onSettings;
  final String? sleepQuality;
  final VoidCallback onEnable;

  const _PeriodPage58({
    super.key,
    required this.onBack,
    required this.enabled,
    required this.onEnable,
    this.sleepQuality,
    required this.preferences,
    required this.onSettings,
  });

  @override
  State<_PeriodPage58> createState() => _PeriodPage58State();
}

class _PeriodPage58State extends State<_PeriodPage58> with _StoredPage<_PeriodPage58> {
  final _scroll = ScrollController();
  final _ribbon = ScrollController();
  final _note = TextEditingController();


  final _customName = TextEditingController();

  // The data being edited. It is replaced only by a whole snapshot, never
  // edited in place by a failed operation.
  var _days = <String, _PeriodDay58>{};
  var _cycles = <_PeriodCycle58>[];
  var _custom = <String>[];
  final _prefs = _PeriodPreferences58();
  var _nextId = 1;

  final _open = <String>{};
  final _contextText = <String, String>{};
  final _reportGroups = <String>{
    for (final group in _periodGroupOrder58)
      if (group != 'sine' && group != 'tarashoh' && group != 'delkhah') group,
  };
  final _reportNotes = <String>{};

  bool _reportSexual = false;
  bool _reportCycles = true;
  bool _busy = false;
  String? _busyLabel;
  bool _disposed = false;

  int _tab = 0;
  DateTime _selected = DateTime.now();
  DateTime _center = DateTime.now();
  DateTime _from = DateTime.now().subtract(const Duration(days: 89));
  DateTime _to = DateTime.now();
  bool _ribbonCentered = false;

  DateTime get _today => _progressDate(DateTime.now());
  String _key(DateTime day) => _periodKey58(day);
  String _label(DateTime day) => _goalDateLabel(_progressDate(day));

  _PeriodDay58 get _day => _days.putIfAbsent(_key(_selected), _PeriodDay58.new);
  _PeriodCycle58? get _ongoing => _cycles.where((cycle) => cycle.end == null).firstOrNull;
  List<_PeriodCycle58> get _history => List<_PeriodCycle58>.of(_cycles)
    ..sort((a, b) => b.start.compareTo(a.start));

  @override
  void initState() {
    super.initState();
    _selected = _today;
    _center = _today;
  }

  @override
  void dispose() {
    _disposed = true;
    _scroll.dispose();
    _ribbon.dispose();
    _note.dispose();
    _customName.dispose();
    super.dispose();
  }

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // -------------------------------------------------------------------------
  // Storage: one document through the ordinary path of file 48
  // -------------------------------------------------------------------------

  @override
  List<_UiBinding> createStoredBindings(_UiSession session) => [
    _UiBinding(session: session, area: PlannerArea.period, onChange: storageRedraw),
  ];

  @override
  List<Map<String, Object?>> exportStoredValues() => [
    _periodEncode58(
      days: _days,
      cycles: _cycles,
      custom: _custom,
      preferences: _prefs,
      nextId: _nextId,
    ),
  ];

  @override
  void restoreStoredValues(List<Map<String, Object?>?> values) {
    final data = values.single;
    if (data == null) {
      _adopt58(_PeriodSnapshot58({}, const [], const [], _PeriodPreferences58(), 1));
      _keepView58();
      return;
    }
    final snapshot = _periodDecode58(data);
    _adopt58(snapshot);
    _keepView58();
  }

  // The widget also receives the preferences from its parent. The document is
  // the owner of record: what it says wins, and the parent is told, so the
  // settings tab and the period tab show the same numbers.
  void _keepView58() {
    if (!identical(_prefs, widget.preferences)) {
      widget.preferences
        ..support = _prefs.support
        ..reminder = _prefs.reminder
        ..minute = _prefs.minute
        ..before = _prefs.before;
    }
    _syncOpenNote58();
  }

  void _adopt58(_PeriodSnapshot58 snapshot) {
    _days = {
      for (final entry in snapshot.days.entries) entry.key: entry.value.copy(),
    };
    _cycles = [
      for (final cycle in snapshot.cycles)
        _PeriodCycle58(cycle.id, cycle.start, end: cycle.end),
    ];
    _custom = List<String>.of(snapshot.custom);
    // The preferences object is shared with the parent on purpose: the parent
    // owns the instance, the document owns the values.
    _prefs
      ..support = snapshot.preferences.support
      ..reminder = snapshot.preferences.reminder
      ..minute = snapshot.preferences.minute
      ..before = snapshot.preferences.before;
    _nextId = snapshot.cycleNextId;
  }

  _PeriodSnapshot58 _snapshot58() => _PeriodSnapshot58(
    {
      for (final entry in _days.entries) entry.key: entry.value.copy(),
    },
    [
      for (final cycle in _cycles)
        _PeriodCycle58(cycle.id, cycle.start, end: cycle.end),
    ],
    List<String>.of(_custom),
    _prefs.copy(),
    _nextId,
  );

  void _syncOpenNote58() {
    final text = _days[_key(_selected)]?.note ?? '';
    if (_note.text != text) {
      _note.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  /// Applies one change to the period document and reports honestly.
  ///
  /// The whole snapshot is copied first and restored if anything refuses, so a
  /// rejected cycle or a rejected label leaves no half record. A storage
  /// failure keeps the applied values: the pending payload stays in the binding
  /// and the next flush retries exactly that payload, so the change is never
  /// applied twice.
  Future<bool> _commit58(String label, void Function() mutate, {String? success}) async {
    if (_disposed || !mounted) return false;
    if (_busy) return false;
    // Resolve the session before any await: no context is used across an async
    // gap, and a page that lost its scope stores nothing.
    final _UiSession session;
    try {
      session = _PlannerScope.of(context);
    } on StateError {
      return false;
    }
    _busy = true;
    _busyLabel = label;
    storageRedraw();
    final rollback = _snapshot58();
    try {
      mutate();
      await flushStored();
      final stored = await session.controller.readState(PlannerArea.period);
      if (stored == null ||
          plannerCanonicalJson(stored.data) !=
              plannerCanonicalJson(_periodEncode58(
                days: _days,
                cycles: _cycles,
                custom: _custom,
                preferences: _prefs,
                nextId: _nextId,
              ))) {
        throw const _PeriodRefusal58(
          'ذخیره تایید نشد؛ تغییر در صف ماند و دوباره تلاش می شود.',
        );
      }
      if (success != null && mounted) _notice(success);
      return true;
    } on _PeriodRefusal58 catch (refusal) {
      _adopt58(rollback);
      if (mounted) {
        _syncOpenNote58();
        _notice(refusal.reason);
      }
      return false;
    } on FormatException {
      _adopt58(rollback);
      if (mounted) {
        _syncOpenNote58();
        _notice('این تغییر با ساختار دفتر پریود سازگار نیست؛ ثبت نشد.');
      }
      return false;
    } catch (error) {
      // The store did not confirm. Keep the applied values and say so; the
      // pending payload is still in the binding.
      if (mounted) _notice(_periodFailure58(error));
      return false;
    } finally {
      _busy = false;
      _busyLabel = null;
      if (mounted) storageRedraw();
    }
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  void _select(DateTime date) {
    final day = _progressDate(date);
    if (day.isAfter(_today)) {
      _notice('ثبت روزهای آینده ممکن نیست.');
      return;
    }
    setState(() {
      _selected = day;
      _note.text = _days[_key(day)]?.note ?? '';
    });
  }



  Future<bool> _confirm(String title, String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: _dialogTitle(dialogContext, title),
          content: Text(text, style: const TextStyle(fontSize: 12, height: 1.9)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('تایید'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _cycleAction() async {
    final ongoing = _ongoing;
    final question = ongoing == null
        ? 'امروز به عنوان روز اول دوره ثبت شود؟ این کار مربوط به امروز است، نه تاریخ انتخاب شده علائم.'
        : 'امروز به عنوان روز آخر دوره ثبت شود؟';
    if (!await _confirm(ongoing == null ? 'شروع دوره' : 'پایان دوره', question)) return;
    if (!mounted) return;
    if (ongoing == null && _periodActual58(_cycles, _today, _today)) {
      _notice('امروز قبلا در یک دوره ثبت شده است؛ برای اصلاح، تاریخچه را بررسی کن.');
      return;
    }
    if (ongoing == null) {
      await _commit58(
        'شروع دوره',
        () {
          _cycles.add(_PeriodCycle58(_nextId, _today));
          _nextId = _nextId + 1;
        },
        success: 'شروع دوره ثبت شد.',
      );
      if (mounted) setState(_contextText.clear);
    } else {
      final index = _cycles.indexOf(ongoing);
      if (index < 0) return;
      if (_today.isBefore(ongoing.start)) {
        _notice('روز آخر نمی تواند قبل از روز اول باشد.');
        return;
      }
      await _commit58(
        'پایان دوره',
        () => _cycles[index].end = _today,
        success: 'پایان دوره ثبت شد.',
      );
      if (mounted) setState(_contextText.clear);
    }
  }

  Future<void> _deleteCycle(_PeriodCycle58 cycle) async {
    if (!await _confirm('حذف دوره', 'این دوره از تاریخچه حذف شود؟ علائم و یادداشت های روزانه پاک نمی شوند.')) {
      return;
    }
    if (!mounted) return;
    final index = _cycles.indexWhere((item) => item.id == cycle.id);
    if (index < 0) return;
    await _commit58('حذف دوره', () => _cycles.removeAt(index), success: 'دوره حذف شد.');
    if (mounted) setState(_contextText.clear);
  }

  Future<void> _pickDate() async {
    final date = await _moneyPickDate(context, _selected, 'تاریخ ثبت علائم');
    if (!mounted || date == null) return;
    _select(date);
    if (!_progressDate(date).isAfter(_today)) {
      setState(() => _center = _progressDate(date));
      _centerRibbon();
    }
  }

  Future<void> _editCycleStart(_PeriodCycle58 cycle) async {
    final date = await _moneyPickDate(context, cycle.start, 'روز اول دوره');
    if (!mounted || date == null) return;
    final start = _progressDate(date);
    if (start.isAfter(_today)) {
      _notice('روز اول دوره نمی تواند در آینده باشد.');
      return;
    }
    if (cycle.end != null && start.isAfter(cycle.end!)) {
      _notice('روز اول نباید بعد از روز آخر باشد.');
      return;
    }
    if (cycle.end != null && cycle.end!.difference(start).inDays > 20) {
      _notice('دوره بیش از بیست روز پذیرفته نمی شود؛ روز آخر را هم بررسی کن.');
      return;
    }
    final clash = _cycles.any(
      (item) => item.id != cycle.id && _key(item.start) == _key(start),
    );
    if (clash) {
      _notice('دوره دیگری از همین روز شروع شده است؛ دو دوره از یک روز پذیرفته نمی شود.');
      return;
    }
    final index = _cycles.indexWhere((item) => item.id == cycle.id);
    if (index < 0) return;
    await _commit58(
      'ویرایش شروع دوره',
      () => _cycles[index] = _PeriodCycle58(cycle.id, start, end: _cycles[index].end),
      success: 'روز اول دوره ویرایش شد.',
    );
    if (!mounted) return;
    // A start that moved changes the estimate; the saved daily message of the
    // day is rebuilt from the new estimate, never from the old one.
    setState(_contextText.clear);
  }

  Future<void> _editCycleEnd(_PeriodCycle58 cycle) async {
    final initial = cycle.end ?? _today;
    final date = await _moneyPickDate(context, initial, 'روز آخر دوره');
    if (!mounted || date == null) return;
    final end = _progressDate(date);
    if (end.isAfter(_today)) {
      _notice('روز آخر نمی تواند در آینده باشد.');
      return;
    }
    if (end.isBefore(cycle.start)) {
      _notice('روز آخر نباید قبل از روز اول باشد.');
      return;
    }
    if (end.difference(cycle.start).inDays > 20) {
      _notice('دوره بیش از بیست روز پذیرفته نمی شود؛ اگر ثبت اشتباه است، شروع را درست کن.');
      return;
    }
    final index = _cycles.indexWhere((item) => item.id == cycle.id);
    if (index < 0) return;
    await _commit58(
      'ویرایش پایان دوره',
      () => _cycles[index].end = end,
      success: 'روز آخر دوره ویرایش شد.',
    );
  }

  void _toggle(String group, String label) {
    if (_selected.isAfter(_today)) {
      _notice('ثبت روزهای آینده ممکن نیست.');
      return;
    }
    final day = _day.copy();
    final values = day.groups.putIfAbsent(group, () => <String>{});
    if (!values.remove(label)) {
      if (_periodSingle58.contains(group) || _periodAbsent58[group] == label) {
        values.clear();
      } else {
        values.remove(_periodAbsent58[group]);
      }
      values.add(label);
    }
    final key = _key(_selected);
    setState(() {
      _days[key] = day;
      if (!day.recorded) _days.remove(key);
    });
  }

  Future<void> _saveNote() async {
    final key = _key(_selected);
    final text = _note.text;
    if ((_days[key]?.note ?? '') == text) return;
    await _commit58('یادداشت روز', () {
      final day = (_days[key] ?? _PeriodDay58()).copy()..note = text;
      if (day.recorded) {
        _days[key] = day;
      } else {
        _days.remove(key);
      }
    }, success: 'یادداشت این روز ثبت شد.');
  }

  Future<void> _addCustom() async {
    final name = _customName.text.trim();
    if (name.isEmpty) {
      _notice('نام علامت را بنویس.');
      return;
    }
    if (name.length > 60) {
      _notice('نام علامت حداکثر شصت نویسه است.');
      return;
    }
    if (_custom.contains(name) || (_periodOptions58['delkhah'] ?? const []).contains(name)) {
      _notice('این علامت قبلا در فهرست هست.');
      return;
    }
    if (_custom.length >= 60) {
      _notice('بیشتر از شصت علامت دلخواه پذیرفته نمی شود.');
      return;
    }
    final ok = await _commit58('علامت دلخواه', () {
      _custom.add(name);
      final day = _day.copy();
      day.groups.putIfAbsent('delkhah', () => <String>{}).add(name);
      _days[_key(_selected)] = day;
    }, success: 'علامت دلخواه اضافه شد.');
    if (ok && mounted) _customName.clear();
  }

  Future<void> _removeCustom(String name) async {
    // A label that is not in the list must not remain inside a day either: the
    // document and its list are checked together when it is read, so removing
    // the label without removing its uses would make the record unreadable.
    if (!await _confirm(
      'حذف علامت دلخواه',
      'این علامت از فهرست و از روزهایی که ثبت شده برداشته شود؟ نامش در سابقه نمی ماند.',
    )) {
      return;
    }
    if (!mounted) return;
    await _commit58(
      'حذف علامت دلخواه',
      () {
        _custom.remove(name);
        for (final key in _days.keys.toList()) {
          final day = _days[key]!;
          if (day.groups['delkhah']?.contains(name) != true) continue;
          final copy = day.copy()..groups['delkhah']!.remove(name);
          if (copy.recorded) {
            _days[key] = copy;
          } else {
            _days.remove(key);
          }
        }
        if (_note.text != (_days[_key(_selected)]?.note ?? '')) _syncOpenNote58();
      },
      success: 'علامت دلخواه حذف شد.',
    );
  }

  Future<void> _savePreferences(VoidCallback change, String success) async {
    await _commit58(
      'تنظیمات پریود',
      change,
      success: success,
    );
  }

  // -------------------------------------------------------------------------
  // Small view helpers. They are private to this page and reuse only helpers
  // that already exist in file 48 and file 56; nothing accepted is redefined.
  // -------------------------------------------------------------------------

  Widget _hint(String text) => Text(
    text,
    style: TextStyle(color: _muted, fontSize: 11, height: 1.9),
  );

  Widget _box(String title, Widget child) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: _surface,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(color: _border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  void _centerRibbon() {
    if (_ribbonCentered) return;
    _ribbonCentered = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ribbon.hasClients) {
        _ribbon.jumpTo(_ribbon.position.maxScrollExtent / 2);
      }
    });
  }

  String _status() {
    final ongoing = _ongoing;
    if (ongoing != null) return 'روز ${_fa(_today.difference(ongoing.start).inDays + 1)} دوره';


    final predicted = _predicted;
    if (predicted == null) return 'هنوز دوره ای ثبت نشده';
    final remaining = predicted.difference(_today).inDays;
    if (remaining <= 3) {
      return remaining <= 0 ? 'زمان احتمالی دوره نزدیک است' : 'حدود ${_fa(remaining)} روز تا زمان احتمالی دوره';
    }
    return 'روز ${_fa(_today.difference(_history.first.start).inDays + 1)} چرخه';
  }

  DateTime? get _predicted => _periodPredicted58(_history, _cycles);
  int get _cycleMean => _periodMeanCycle58(_history);
  int get _durationMean => _periodMeanDuration58(_history);
  bool _actual(DateTime day) => _periodActual58(_cycles, day, _today);
  bool _probable(DateTime day) => _periodProbable58(_predicted, _durationMean, day);

  String _image(String group, String label) {
    if (group == 'sheddat_dard' && label == 'متوسط') return 'pd_h2';
    return _periodLabelSticker58[label] ?? 'pd_period_flower';
  }

  bool _hasSwatch(String group) => group == 'rang_khoon' || group == 'rang_lakebini';

  Color? _swatch(String group, String label) => _hasSwatch(group)
      ? const {
          'صورتی': Color(0xFFE887AE),
          'قرمز روشن': Color(0xFFE74764),
          'قرمز تیره': Color(0xFF982B4B),
          'قهوه ای': Color(0xFF8B5540),
          'نارنجی': Color(0xFFEC9954),
        }[label]
      : null;

  // ---- ribbon ----

  Widget _ribbonCard() {
    final predicted = _predicted;
    _centerRibbon();
    return _box(
      _status(),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hint(predicted == null
              ? 'با ثبت شروع دوره، زمان احتمالی بعدی نمایش داده می شود.'
              : 'زمان احتمالی دوره بعد: ${_label(predicted)} · چرخه حدود ${_fa(_cycleMean)} روزه'),
          if (_cycles.isNotEmpty)
            _hint('میانگین طول دوره: ${_fa(_durationMean)} روز؛ بر اساس حداکثر شش ثبت معتبر، یا پیش فرض ۲۸ و ۵ روز در نبود سابقه کافی.'),
          const SizedBox(height: 9),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  setState(() => _center = _center.subtract(const Duration(days: 7)));
                },
                child: const Text('روزهای قبل', style: TextStyle(fontSize: 10)),
              ),
              const Spacer(),
              TextButton(
                onPressed: () {
                  setState(() => _center = _center.add(const Duration(days: 7)));
                },
                child: const Text('روزهای بعد', style: TextStyle(fontSize: 10)),
              ),
            ],
          ),
          SizedBox(
            height: 100,
            child: LayoutBuilder(
              builder: (_, constraints) {
                final width = ((constraints.maxWidth - 36) / 7).clamp(32.0, 84.0).toDouble();
                return ListView.separated(
                  controller: _ribbon,
                  scrollDirection: Axis.horizontal,
                  itemCount: 21,
                  separatorBuilder: (_, index) => const SizedBox(width: 6),
                  itemBuilder: (_, index) {
                    final day = _center.add(Duration(days: index - 10));
                    final jalali = _goalJalali(day);
                    final saved = _days[_key(day)];
                    final actual = _actual(day);
                    final probable = _probable(day) && !actual;
                    final selected = day == _selected;
                    final future = day.isAfter(_today);
                    return Semantics(
                      label: '${_label(day)}${actual ? ' دوره ثبت شده' : probable ? ' زمان احتمالی' : ''}',
                      button: true,
                      child: InkWell(
                        onTap: future ? null : () => _select(day),
                        borderRadius: BorderRadius.circular(12),
                        child: Opacity(
                          opacity: future ? .5 : 1,
                          child: Container(
                            width: width,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: actual ? const Color(0xFFD970A5).withAlpha(40) : _input,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? const Color(0xFFE18EB8)
                                    : probable
                                        ? const Color(0xFFB79AE4)
                                        : _border,
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  day == _today
                                      ? 'امروز'
                                      : const ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'][(day.weekday + 1) % 7],
                                  style: const TextStyle(fontSize: 9),
                                ),
                                Text(_fa(jalali.$3), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                                Text(_goalMonthNames[jalali.$2 - 1], style: const TextStyle(fontSize: 8)),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (saved?.groups['lakebini']?.contains('داشتم') == true)
                                      const Icon(Icons.circle, size: 5, color: Color(0xFFF05A72)),
                                    if (saved?.recorded == true)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(horizontal: 2),
                                        child: Icon(Icons.circle, size: 5, color: Color(0xFFBBA5E8)),
                                      ),
                                    if (day == _today)
                                      const Icon(Icons.remove, size: 10, color: Color(0xFFBBA5E8)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          _hint('صورتی: دوره ثبت شده · کادر یاسی: زمان احتمالی · نقطه قرمز: لکه بینی · نقطه یاسی: ثبت روزانه'),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy ? null : _cycleAction,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB56992),
              foregroundColor: Colors.white,
            ),
            child: Text(_ongoing == null ? 'دوره شروع شد' : 'دوره تمام شد'),
          ),
          _hint('شروع و پایان فقط برای امروز است. انتخاب علائم، خونریزی یا لکه بینی، خودکار دوره را شروع یا تمام نمی کند.'),
          Wrap(
            children: [
              TextButton(
                onPressed: () {
                  _select(_today);
                  setState(() => _center = _today);
                },
                child: const Text('برگشت به امروز', style: TextStyle(fontSize: 11)),
              ),
              TextButton(
                onPressed: _pickDate,
                child: const Text('انتخاب تاریخ دیگر', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---- daily form ----

  Widget _options(String group) {
    final options = group == 'delkhah' ? _custom : (_periodOptions58[group] ?? const <String>[]);
    final values = _day.groups[group] ?? <String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hint(_periodSingle58.contains(group)
            ? 'یک گزینه؛ دوباره بزنی لغو می شود.'
            : 'چند گزینه می توانی انتخاب کنی؛ دوباره بزنی لغو می شود.'),


        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (_, constraints) {
            if (options.isEmpty) {
              return _hint(group == 'delkhah'
                  ? 'هنوز علامت دلخواهی نداری؛ از کادر پایین اضافه کن.'
                  : 'گزینه ای ثبت نشده است.');
            }
            final fitsOneRow =
                options.length <= 5 || constraints.maxWidth >= options.length * 62 + (options.length - 1) * 4;
            final columns = fitsOneRow ? options.length : (options.length / 2).ceil();
            final width = ((constraints.maxWidth - (columns - 1) * 4) / columns).floorToDouble();
            final imageSize = (width - 8).clamp(14.0, 34.0).toDouble();
            return Wrap(
              spacing: 4,
              runSpacing: 6,
              children: [
                for (final optionLabel in options)
                  _StickerOption(
                    // The key of an option is its group AND its label, because
                    // texts such as صورتی and متوسط appear in more than one
                    // group and must stay separate tiles.
                    key: ValueKey('period58-$group-$optionLabel'),
                    sticker: _image(group, optionLabel),
                    label: optionLabel,
                    width: width,
                    imageSize: imageSize,
                    compact: true,
                    selected: values.contains(optionLabel),
                    swatch: _swatch(group, optionLabel),
                    onTap: () => _toggle(group, optionLabel),
                  ),
              ],
            );
          },
        ),
        if (group == 'delkhah') ...[
          const SizedBox(height: 12),
          TextField(
            controller: _customName,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'نام علامت دلخواه',
              counterText: '',
            ),
          ),
          Row(
            children: [
              TextButton.icon(
                onPressed: _busy ? null : _addCustom,
                icon: const Icon(Icons.add, size: 17),
                label: const Text('اضافه کردن علامت'),
              ),
            ],
          ),
          if (_custom.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final name in _custom)
                  InputChip(
                    label: Text(name, style: const TextStyle(fontSize: 10)),
                    onDeleted: _busy ? null : () => _removeCustom(name),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _dailyForm() => _box(
    'وضعیتت در این روز چطور بود؟',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _popupField('تاریخ ثبت', _label(_selected), _pickDate),
        const SizedBox(height: 10),
        _hint('همه گزینه ها اختیاری اند و در همین دستگاه برای همین حساب ثبت می شوند. انتخاب نکردن یعنی ثبت نشده، نه نداشتن علامت.'),
        const SizedBox(height: 8),
        for (final group in _periodGroupOrder58)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              border: Border.all(color: _hairline),
              borderRadius: BorderRadius.circular(13),
            ),
            child: ExpansionTile(
              key: ValueKey('period58-${_key(_selected)}-$group'),
              initiallyExpanded: _open.contains(group),
              onExpansionChanged: (value) {
                if (value) {
                  _open.add(group);
                } else {
                  _open.remove(group);
                }
              },
              tilePadding: const EdgeInsets.symmetric(horizontal: 11),
              childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              title: Text(_periodTitles58[group]!, style: const TextStyle(fontSize: 12)),
              subtitle: Text(
                (_day.groups[group] ?? <String>{}).isEmpty ? 'ثبت نشده' : _day.groups[group]!.join('، '),
                style: TextStyle(fontSize: 10, color: _muted, height: 1.8),
              ),
              children: [_options(group)],
            ),
          ),
        const SizedBox(height: 6),
        TextField(
          controller: _note,
          maxLength: 2000,
          minLines: 3,
          maxLines: 6,
          textInputAction: TextInputAction.newline,
          decoration: const InputDecoration(
            labelText: 'یادداشت خصوصی این روز',
            hintText: 'توضیح دلخواه درباره همین روز...',
          ),
        ),
        Row(
          children: [
            FilledButton(
              onPressed: _busy ? null : _saveNote,
              child: const Text('ثبت یادداشت', style: TextStyle(fontSize: 11)),
            ),
            const SizedBox(width: 8),
            if (_busy && _busyLabel == 'یادداشت روز')
              Text('در حال ثبت...', style: TextStyle(fontSize: 10, color: _muted)),
          ],
        ),
        const SizedBox(height: 6),
        _hint('یادداشت فقط با ثبت همین دکمه ذخیره می شود و فقط با انتخاب جداگانه خودت وارد گزارش پزشک می شود. خواب، آب و نمره حال را در صفحه امروز ثبت کن؛ اینجا دوباره وارد نمی شوند.'),
      ],
    ),
  );

  Widget _supportCard() {
    final number = _today.difference(DateTime.utc(2020)).inDays;
    final category = _contextOfToday();
    final key = _key(_today);
    if (category != null) {
      final i = number % 100;
      _contextText.putIfAbsent(key, () {
        final stems = _periodContextStems58[category]!;
        return stems[i % 10] + _periodContextEnds58[i ~/ 10];
      });
    }
    final context = _contextText[key];
    return _box(
      'کمی مهربانی با خودت',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Sticker('pd_period_pinkheart', size: 25),
              const SizedBox(width: 8),
              Expanded(
                child: _hint(
                  _periodDailyStems58[(number % 365) % 73] + _periodDailyEnds58[(number % 365) ~/ 73],
                ),
              ),
            ],
          ),
          if (context != null) ...[
            const SizedBox(height: 10),
            _hint(context),
          ],
          const SizedBox(height: 8),
          _hint('پیام امروز ثابت می ماند؛ همراهی است، نه تشخیص یا توصیه درمانی.'),
        ],
      ),
    );
  }

  String? _contextOfToday() => _periodContextOf58(
    groups: _days[_key(_today)]?.groups ?? const <String, Set<String>>{},
    predicted: _predicted,
    ongoing: _ongoing != null,
    today: _today,
    before: _prefs.before,
    sleepQuality: widget.sleepQuality,
  );

  // ---- history ----

  Widget _historyCard() {
    final history = _history;
    return _box(
      'تاریخچه دوره ها',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (history.isEmpty) _hint('هنوز دوره ای ثبت نشده؛ روز اول، دکمه شروع دوره را بزن.'),
          for (final cycle in history)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _Sticker('pd_period_flower', size: 26),
              title: Text(
                '${_label(cycle.start)} تا ${cycle.end == null ? 'در جریان' : _label(cycle.end!)}',
                style: const TextStyle(fontSize: 11, height: 1.8),
              ),
              subtitle: _hint(
                '${cycle.length == null ? 'دوره باز' : '${_fa(cycle.length!)} روز دوره'}'
                '${history.indexOf(cycle) == 0 ? '' : ' · چرخه ${_fa(history[history.indexOf(cycle) - 1].start.difference(cycle.start).inDays)} روز'}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'ویرایش روز اول',
                    icon: const Icon(Icons.event_outlined, size: 18),
                    onPressed: _busy ? null : () => _editCycleStart(cycle),
                  ),
                  IconButton(
                    tooltip: cycle.end == null ? 'ثبت روز آخر' : 'ویرایش روز آخر',
                    icon: const Icon(Icons.event_available_outlined, size: 18),


                    onPressed: _busy ? null : () => _editCycleEnd(cycle),
                  ),
                  IconButton(
                    tooltip: 'حذف دوره',
                    icon: const Icon(Icons.delete_outline, size: 19),
                    onPressed: _busy ? null : () => _deleteCycle(cycle),
                  ),
                ],
              ),
            ),
          if (history.isNotEmpty)
            _hint('ویرایش تاریخ ها برای اصلاح ثبت اشتباه است. دو دوره از یک روز شروع نمی شوند و طول دوره بیش از بیست روز در این صفحه پذیرفته نمی شود.'),
        ],
      ),
    );
  }

  // ---- report ----

  bool _inRange(String key) {
    final day = _progressDate(DateTime.parse(key));
    return !day.isBefore(_from) && !day.isAfter(_to);
  }

  bool _allowed(String group, String label) =>
      _reportGroups.contains(group) && (_reportSexual || !{'میل کم', 'میل زیاد'}.contains(label));

  Widget _range() => _box(
    'بازه و حریم خصوصی گزارش',
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _popupField(
          'از تاریخ',
          _label(_from),
          () async {
            final picked = await _moneyPickDate(context, _from, 'از تاریخ');
            if (!mounted || picked == null) return;
            final date = _progressDate(picked);
            if (date.isAfter(_to)) {
              _notice('شروع نباید بعد از پایان باشد.');
              return;
            }
            setState(() {
              _from = date;
              _reportNotes.clear();
            });
          },
        ),
        const SizedBox(height: 12),
        _popupField(
          'تا تاریخ',
          _label(_to),
          () async {
            final picked = await _moneyPickDate(context, _to, 'تا تاریخ');
            if (!mounted || picked == null) return;
            final date = _progressDate(picked);
            if (date.isBefore(_from) || date.isAfter(_today)) {
              _notice('پایان باید از شروع تا امروز باشد.');
              return;
            }
            setState(() {
              _to = date;
              _reportNotes.clear();
            });
          },
        ),
        const SizedBox(height: 10),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('انتخاب گروه های گزارش', style: TextStyle(fontSize: 12)),
          subtitle: _hint('سینه، ترشحات و علائم دلخواه در حالت پیش فرض انتخاب نیستند.'),
          children: [
            for (final group in _periodGroupOrder58)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(_periodTitles58[group]!, style: const TextStyle(fontSize: 11)),
                value: _reportGroups.contains(group),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _reportGroups.add(group);
                  } else {
                    _reportGroups.remove(group);
                  }
                }),
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('اجازه نمایش برچسب های میل جنسی', style: TextStyle(fontSize: 11)),
              value: _reportSexual,
              onChanged: (value) => setState(() => _reportSexual = value ?? false),
            ),
          ],
        ),
        if (_tab == 2) ...[
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('تاریخچه و عضویت در دوره', style: TextStyle(fontSize: 11)),
            value: _reportCycles,
            onChanged: (value) => setState(() => _reportCycles = value ?? false),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('انتخاب جداگانه یادداشت ها', style: TextStyle(fontSize: 12)),
            children: [
              for (final entry in (_days.entries.where((item) => _inRange(item.key) && item.value.note.trim().isNotEmpty).toList()
                ..sort((a, b) => b.key.compareTo(a.key))))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_label(DateTime.parse(entry.key)), style: const TextStyle(fontSize: 11)),
                  subtitle: _hint('یادداشت خصوصی؛ انتخاب یعنی اجازه ورود به خروجی.'),
                  value: _reportNotes.contains(entry.key),
                  onChanged: (value) => setState(() {
                    if (value == true) {
                      _reportNotes.add(entry.key);
                    } else {
                      _reportNotes.remove(entry.key);
                    }
                  }),
                ),
              _hint('هیچ یادداشتی خودکار وارد گزارش نمی شود.'),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _stats() {
    final counts = <String, Map<String, int>>{};
    final groupDays = <String, int>{};
    final days = <String>{};
    for (final entry in _days.entries.where((item) => _inRange(item.key))) {
      for (final group in entry.value.groups.entries) {
        final allowed = group.value.where((label) => _allowed(group.key, label)).toList();
        if (allowed.isEmpty) continue;
        days.add(entry.key);
        groupDays[group.key] = (groupDays[group.key] ?? 0) + 1;
        for (final label in allowed) {
          final values = counts.putIfAbsent(group.key, () => <String, int>{});
          values[label] = (values[label] ?? 0) + 1;
        }
      }
    }
    final ranking = <(String, String, int)>[];
    for (final group in counts.entries) {
      for (final label in group.value.entries) {
        if (label.key != _periodAbsent58[group.key]) ranking.add((group.key, label.key, label.value));
      }
    }
    ranking.sort((a, b) => b.$3.compareTo(a.$3));
    final span = _to.difference(_from).inDays + 1;
    return _box(
      'فراوانی علائم',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hint('${_fa(days.length)} روز ثبت شده از ${_fa(span)} روز · ${_fa(span - days.length)} روز بدون ثبت در گروه های انتخاب شده'),
          _hint('درصد هر گزینه از روزهایی است که همان گروه ثبت شده؛ نه از همه روزهای بازه. ثبت نکردن، نبود علامت نیست.'),
          if (counts.isEmpty) _hint('داده ای برای گروه های انتخاب شده در این بازه نیست.'),
          if (ranking.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('پرتکرارترین ثبت ها', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            for (final item in ranking.take(10)) _hint('${item.$2} · ${_fa(item.$3)} روز'),
          ],
          for (final group in counts.entries) ...[
            const SizedBox(height: 16),
            Text(_periodTitles58[group.key]!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            for (final count in (group.value.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: Row(
                  children: [
                    _Sticker(_image(group.key, count.key), size: 23),
                    const SizedBox(width: 7),
                    Expanded(child: _hint(count.key)),
                    _hint('${_fa(count.value)} روز · ${_progressNumber(count.value / groupDays[group.key]! * 100)}٪'),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 12),
          _hint('این آمار فقط شمارش ثبت های انتخاب شده است؛ علت، تشخیص، روز باروری یا ارتباط پزشکی از آن نتیجه گیری نمی شود. یادداشت ها، خواب، آب و نمره حال در آمار علائم نیستند.'),
        ],
      ),
    );
  }

  List<List<String>> _reportRows() {
    final rows = <List<String>>[
      ['تاریخ', 'گروه', 'ثبت', 'در دوره'],
    ];
    for (final entry in (_days.entries.where((item) => _inRange(item.key)).toList()
      ..sort((a, b) => b.key.compareTo(a.key)))) {
      final date = DateTime.parse(entry.key);
      final membership = _reportCycles ? (_actual(_progressDate(date)) ? 'بله' : 'خیر') : '';
      for (final group in entry.value.groups.entries) {
        for (final label in group.value.where((value) => _allowed(group.key, value))) {
          rows.add([_label(date), _periodTitles58[group.key]!, label, membership]);


        }
      }
      if (_reportNotes.contains(entry.key) && entry.value.note.trim().isNotEmpty) {
        rows.add([_label(date), 'یادداشت انتخاب شده', entry.value.note, membership]);
      }
    }
    if (_reportCycles) {
      for (final cycle in _history) {
        final end = cycle.end ?? _today;
        if (cycle.start.isAfter(_to) || end.isBefore(_from)) continue;
        final start = cycle.start.isBefore(_from) ? _from : cycle.start;
        final clippedEnd = end.isAfter(_to) ? _to : end;
        rows.add([
          _label(start),
          'دوره ثبت شده',
          'تا ${_label(clippedEnd)} · ${_fa(clippedEnd.difference(start).inDays + 1)} روز'
              '${cycle.end == null || start != cycle.start || clippedEnd != end ? ' (محدود به بازه یا در جریان)' : ''}',
          '',
        ]);
      }
    }
    return rows;
  }

  String _csvCell(String text) {
    if (RegExp(r'^\s_[=+@-]|^[\t\r\n]').hasMatch(text)) text = "'$text";
    return '"${text.replaceAll('"', '""')}"';
  }

  Widget _report() {
    final rows = _reportRows();
    final text = rows.map((row) => row.join(' | ')).join('\n\n');
    return _box(
      'پیش نمایش گزارش پزشک',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hint('قبل از کپی، گروه ها و یادداشت های انتخاب شده را بررسی کن. هیچ اطلاعاتی به پزشک یا سرور ارسال نمی شود.'),
          const SizedBox(height: 10),
          if (rows.length == 1)
            _hint('در این بازه و با این انتخاب ها داده ای برای گزارش نیست.')
          else
            SelectableText(text, style: const TextStyle(fontSize: 11, height: 1.9)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: [
              OutlinedButton(
                onPressed: rows.length == 1
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: text));
                        if (mounted) _notice('متن گزارش در کلیپ بورد کپی شد؛ اگر مشترک است، بعد از استفاده پاکش کن.');
                      },
                child: const Text('کپی متن گزارش', style: TextStyle(fontSize: 11)),
              ),
              OutlinedButton(
                onPressed: rows.length == 1
                    ? null
                    : () async {
                        final csv = rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
                        await Clipboard.setData(ClipboardData(text: '\uFEFF$csv'));
                        if (mounted) _notice('محتوای CSV کپی شد؛ این کار فایل دانلود نمی کند.');
                      },
                child: const Text('کپی محتوای CSV', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          _hint('دانلود مستقیم CSV و چاپ هنوز به Flutter وصل نیستند؛ کپی خروجی مطابق انتخاب های همین صفحه است.'),
        ],
      ),
    );
  }

  // ---- body ----

  @override
  Widget build(BuildContext context) {
    return storedBody(() {
      _syncOpenNote58();
      _centerRibbon();
      return SingleChildScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 728),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _Sticker('pd_period_flower', size: 29),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('پریود', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
                    ),
                    _PlannerBackButton(onBack: widget.onBack),
                  ],
                ),
                const SizedBox(height: 9),
                if (!widget.enabled)
                  _box(
                    'پریود ترکر خاموش است',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _hint('خاموش بودن این بخش فقط نمایش آن را پنهان می کند؛ دوره ها، علائم و یادداشت ها در همین حساب باقی مانده اند و با روشن کردن دوباره برمی گردند.'),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: widget.onEnable,
                          child: const Text('روشن کردن پریود ترکر'),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _hint('دفتر شخصی تجربه بدنت؛ بدون قضاوت'),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (var index = 0; index < 3; index++)
                        ChoiceChip(
                          label: Text(
                            const ['ثبت و تاریخچه', 'آمار علائم', 'گزارش پزشک'][index],
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: _tab == index,
                          onSelected: (_) {
                            // A note that is only in the text field is stored
                            // before the view changes, so switching a tab can
                            // never drop what the user typed.
                            if (_note.text != (_days[_key(_selected)]?.note ?? '')) {
                              unawaited(_saveNote());
                            }
                            setState(() => _tab = index);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_busy && _busyLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'در حال ثبت $_busyLabel...',
                        style: TextStyle(color: _muted, fontSize: 11, height: 1.9),
                      ),
                    ),
                  if (_tab == 0) ...[
                    if (_prefs.support && _selected == _today) _supportCard(),
                    _ribbonCard(),
                    _dailyForm(),
                    _historyCard(),
                    Row(
                      children: [
                        TextButton.icon(
                          onPressed: _busy ? null : () => _savePreferences(() => _prefs.reminder = !_prefs.reminder, 'تنظیم اعلان ذخیره شد.'),
                          icon: Icon(
                            _prefs.reminder ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
                            size: 17,
                          ),
                          label: Text(
                            _prefs.reminder ? 'اعلان روزانه روشن است' : 'اعلان روزانه خاموش است',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: widget.onSettings,
                          icon: const Icon(Icons.settings_outlined, size: 17),
                          label: const Text('تنظیمات پریود'),
                        ),
                      ],
                    ),
                  ] else ...[
                    _range(),
                    if (_tab == 1) _stats() else _report(),
                  ],
                  _hint('دوره ها، علائم، یادداشت ها و تنظیمات این بخش در همین دستگاه و برای همین حساب ذخیره می شوند و با ورود به همان حساب روی ویندوز هم دیده می شوند. اطلاعات ساختگی وارد نشده است.'),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }
}
