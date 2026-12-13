// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'piano_room_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Kazakh (`kk`).
class PianoRoomLocalizationsKk extends PianoRoomLocalizations {
  PianoRoomLocalizationsKk([String locale = 'kk']) : super(locale);

  @override
  String get title => 'Фортепиано бөлмесі';

  @override
  String get place =>
      'D6 блогы, 055-бөлме\nКілт ресепшнде, ID картаңызды қалдырыңыз';

  @override
  String get thisWeek => 'Осы апта';

  @override
  String get nextWeek => 'Келесі апта';

  @override
  String get opensSunday => 'Келесі апта жексенбіде сағат 21:00-де ашылады';

  @override
  String get remindOpening => 'Брондау ашылғанда еске салу';

  @override
  String get nextWeekIsOpen => 'Келесі апта ашық';

  @override
  String get closed => 'Брондау жабық';

  @override
  String hoursBooked(int booked, int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: 'Брондалған сағат: $booked / $limit',
      zero: 'Осы аптаға сағат жоқ',
    );
    return '$_temp0';
  }

  @override
  String allBooked(int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: 'Барлық сағат брондалды',
      two: 'Екі сағат та брондалды',
      one: 'Сағатыңыз брондалды',
    );
    return '$_temp0';
  }

  @override
  String get penalty => 'Апталық лимитіңіз азайтылды';

  @override
  String get available => 'бос';

  @override
  String get otherBooking => 'бос емес';

  @override
  String get ownSlot => 'сіздікі';

  @override
  String get picked => 'таңдалды';

  @override
  String get notEligible => 'брондауға болмайды';

  @override
  String slotLabel(String date, String time, String status) {
    return '$date, $time, $status';
  }

  @override
  String bookOne(String slot) {
    return 'Брондау: $slot';
  }

  @override
  String bookMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count сағатты брондау',
    );
    return '$_temp0';
  }

  @override
  String get yourHour => 'Сіздің сағатыңыз';

  @override
  String get release => 'Босату';

  @override
  String get released => 'Босатылды';

  @override
  String get releaseBlocked => 'Енді босату мүмкін емес';

  @override
  String get completed => 'Аяқталды';

  @override
  String get dropped => 'Қолданылмады, лимитте есептеледі';

  @override
  String get noShow => 'Келмедіңіз, лимитте есептеледі';

  @override
  String get loading => 'Апта жүктелуде';

  @override
  String get loadingHint => 'Жүктелуде';

  @override
  String stale(String error) {
    return '$error Сағаттар өзгерген болуы мүмкін.';
  }

  @override
  String get acceptedStale => 'Дайын, бірақ аптаны жаңарту мүмкін болмады.';

  @override
  String get empty => 'Осы аптаға кесте жоқ';

  @override
  String get retry => 'Қайталау';

  @override
  String get offline => 'Байланыс жоқ.';

  @override
  String get serviceUnavailable => 'Фортепиано бөлмесі қазір қолжетімсіз.';

  @override
  String conflict(String slot) {
    return '$slot уақытын басқа адам алып қойды.';
  }

  @override
  String get quotaError => 'Бұл аптада сағатыңыз қалмады.';

  @override
  String get windowError => 'Брондау жабық.';

  @override
  String get pastError => 'Бұл сағат басталып кетті.';

  @override
  String get deadlineError => 'Енді босату мүмкін емес.';

  @override
  String get campusAccountRequired =>
      'Фортепиано бөлмесі NU студенттеріне арналған.\nБөлмені пайдалану үшін NUmer қолданбасына университеттік поштаңызбен (@nu.edu.kz) кіріңіз.';

  @override
  String get genericError => 'Бұл орындалмады. Қайталап көріңіз.';

  @override
  String get developmentClosed =>
      'Жеке іске қосу тек әзірлеуге арналған debug нұсқасында қолжетімді.';

  @override
  String get developmentMisconfigured =>
      'Бұл нұсқада брондау сервисіне қосылу баптаулары жоқ.';

  @override
  String timeRange(String start, String end) {
    return '$start – $end';
  }
}
