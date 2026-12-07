// Offline general reminder bank:
// 32 openings x 32 actions = 1024 combinations.
//
// These are composed messages, not 1024 separately authored paragraphs.
// No personal data, network, inferred progress or disabled-feature hints.
class PlannerReminderTexts {
  static const List<String> _openings = [
    'برای امروز لازم نیست همه چیز را یک جا حل کنی.',
    'یک قدم کوچک هم می تواند شروع خوبی باشد.',
    'برنامه قرار است به تو کمک کند، نه اینکه فشارت بدهد.',
    'می توانی برای امروز یک انتخاب ساده داشته باشی.',
    'قرار نیست هر روز شبیه روز قبل باشد.',
    'شروع دوباره به یک روز خاص نیاز ندارد.',
    'می شود مسیر را با شرایط امروز هماهنگ کرد.',
    'همه کارها اهمیت یکسانی ندارند.',
    'برنامه خوب برای تغییر کردن هم جا دارد.',
    'لازم نیست برای شروع، همه جزئیات روشن باشند.',
    'می توانی قدم بعدی را کوچک تر انتخاب کنی.',
    'امروز هم حق داری با سرعت خودت پیش بروی.',
    'ساده کردن برنامه به معنی کنار گذاشتن آن نیست.',
    'بعضی روزها یک تصمیم روشن از یک فهرست بلند مفیدتر است.',
    'برای ادامه دادن، لازم نیست منتظر شرایط کامل بمانی.',
    'برنامه امروز می تواند با توان امروزت هماهنگ باشد.',
    'یک فهرست کوتاه هم می تواند کاربردی باشد.',
    'همیشه می شود به برنامه یک نگاه تازه انداخت.',
    'انتخاب اولویت، یعنی لازم نیست همه چیز اول باشد.',
    'می توانی بین کارها برای خودت جا باز کنی.',
    'کم کردن شلوغی برنامه هم یک انتخاب معتبر است.',
    'قدم بعدی لازم نیست بزرگ یا چشمگیر باشد.',
    'برنامه تو لازم نیست شبیه برنامه دیگران باشد.',
    'تغییر یک تصمیم، لزوما به معنی شکست نیست.',
    'می توانی به جای عجله، یک شروع روشن داشته باشی.',
    'قرار نیست ارزش روزت را تعداد تیک ها تعیین کند.',
    'برای نوشتن یک برنامه ساده، زمان زیادی لازم نیست.',
    'اگر شرایط عوض شده، برنامه هم می تواند عوض شود.',
    'یک انتخاب متناسب، از چند تصمیم اجباری بهتر است.',
    'می توانی از همین نقطه ادامه بدهی.',
    'لازم نیست برای برنامه داشتن، روز بی نقصی داشته باشی.',
    'گاهی روشن کردن قدم بعدی، خودش کافی است.',
  ];

  static const List<String> _actions = [
    'اگر دوست داری، فقط مهم ترین کار امروز را مشخص کن.',
    'یک نگاه کوتاه به برنامه بینداز و ببین چه چیزی هنوز به کارت می آید.',
    'اگر کاری مبهم است، اولین حرکت مشخص آن را بنویس.',
    'می توانی یک کار بزرگ را به یک بخش کوچک و روشن تقسیم کنی.',
    'برای کاری که انتخاب می کنی، یک نقطه شروع ساده مشخص کن.',
    'اگر فهرست شلوغ شده، موارد غیر ضروری را دوباره بررسی کن.',
    'یک کار را انتخاب کن که با فرصت فعلی تو هماهنگ باشد.',
    'اگر برنامه ای دیگر مناسب نیست، می توانی آن را اصلاح کنی.',
    'قبل از اضافه کردن کار تازه، ببین واقعا به چه چیزی نیاز داری.',
    'اگر چیزی ذهنت را مشغول کرده، می توانی آن را کوتاه یادداشت کنی.',
    'برای قدم بعدی، یک عنوان واضح و قابل فهم بنویس.',
    'می توانی فقط یک بخش از فهرستت را مرور کنی.',
    'اگر بین چند کار مرددی، یکی را برای بررسی اول انتخاب کن.',
    'ببین کدام بخش برنامه را می شود ساده تر کرد.',
    'در صورت نیاز، یک کار را به زمان مناسب تری منتقل کن.',
    'می توانی بین کار ضروری و کار اختیاری تفاوت بگذاری.',
    'اگر کاری به چند مرحله نیاز دارد، فعلا مرحله اول را مشخص کن.',
    'یک یادداشت کوتاه برای چیزی که نمی خواهی فراموش شود بنویس.',
    'می توانی برنامه را با زمان واقعی در دسترست هماهنگ کنی.',
    'اگر فهرستی نداری، یک مورد برای شروع کافی است.',
    'ببین امروز چه چیزی ارزش توجه بیشتری دارد.',
    'می توانی کاری را انتخاب کنی که شروع کردنش روشن تر است.',
    'اگر تصمیمی عوض شده، یادداشت مربوط به آن را به روز کن.',
    'برای کاری که مبهم مانده، یک سوال مشخص بنویس.',
    'می توانی یک مورد غیر ضروری را فعلا از برنامه کنار بگذاری.',
    'اگر دوست داری، برای قدم بعدی یک زمان واقع بینانه در نظر بگیر.',
    'نگاهی بینداز و مواردی را که دیگر لازم نیستند مشخص کن.',
    'می توانی به جای چند شروع هم زمان، یک شروع انتخاب کنی.',
    'اگر کاری منتظر اطلاعات بیشتری است، همان نیاز را یادداشت کن.',
    'یک مورد را طوری بنویس که بعدا هم منظورت از آن روشن باشد.',
    'در صورت نیاز، ترتیب کارها را با شرایط فعلی تغییر بده.',
    'قبل از بستن پلنر، می توانی قدم بعدی را برای خودت روشن کنی.',
  ];

  static int get count {
    return _openings.length * _actions.length;
  }

  static String textAt(int index) {
    if (index < 0 || index >= count) {
      throw RangeError(
        'Reminder text index is out of range.',
      );
    }

    final opening = _openings[
      index % _openings.length
    ];

    final action = _actions[
      index ~/ _openings.length
    ];

    return '$opening $action';
  }

  // Stable for the same local calendar date and variation.
  // No clock read.
  //
  // The coprime multiplier visits all 1024 combinations
  // before repeating.
  static String forDay(
    DateTime localDay, {
    int variation = 0,
  }) {
    _validateDate(localDay);

    if (variation < 0 || variation >= count) {
      throw RangeError(
        'Reminder variation is out of range.',
      );
    }

    final day = DateTime.utc(
      localDay.year,
      localDay.month,
      localDay.day,
    ).difference(
      DateTime.utc(1970, 1, 1),
    ).inDays;

    final index =
        ((day % count) * 337 + variation) % count;

    return textAt(index);
  }

  // For the in-app 365-day view.
  // Calendar arithmetic avoids daylight-saving date shifts.
  static List<String> forRange({
    required DateTime firstLocalDay,
    int days = 365,
    int variation = 0,
  }) {
    _validateDate(firstLocalDay);

    if (firstLocalDay.year > 9997 ||
        days < 1 ||
        days > 365 ||
        variation < 0 ||
        variation >= count) {
      throw RangeError(
        'Invalid reminder text range.',
      );
    }

    return List<String>.unmodifiable(
      List<String>.generate(
        days,
        (index) {
          final date = DateTime(
            firstLocalDay.year,
            firstLocalDay.month,
            firstLocalDay.day + index,
          );

          return forDay(
            date,
            variation: variation,
          );
        },
      ),
    );
  }

  static void _validateDate(DateTime value) {
    if (value.isUtc ||
        value.year < 1970 ||
        value.year > 9998) {
      throw const FormatException(
        'A supported local calendar date is required.',
      );
    }
  }
}