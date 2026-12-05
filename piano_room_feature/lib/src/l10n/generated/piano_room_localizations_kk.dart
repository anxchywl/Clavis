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
  String get location => 'D6 блогы, 055-бөлме';

  @override
  String get previousWeek => 'Алдыңғы апта';

  @override
  String get nextWeek => 'Келесі апта';

  @override
  String get upcoming => 'Брондау әлі ашылған жоқ';

  @override
  String get open => 'Брондау ашық';

  @override
  String get closed => 'Брондау жабық';

  @override
  String get unavailable => 'Брондау күйі қолжетімсіз';

  @override
  String quota(int booked, int limit) {
    return 'Апталық орындар пайдаланылды: $booked / $limit';
  }

  @override
  String remaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count брондау қалды',
      zero: 'Қалған брондау жоқ',
    );
    return '$_temp0';
  }

  @override
  String get penalty =>
      'Апталық лимитіңіз азайтылды. Оны тек әкімші қалпына келтіре алады.';

  @override
  String get available => 'Бос';

  @override
  String get otherBooking => 'Бос емес';

  @override
  String get ownSlot => 'Сіздің брондауыңыз';

  @override
  String get notEligible => 'Брондауға қолжетімсіз';

  @override
  String get bookSlot => 'Брондау';

  @override
  String availableCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count бос орын',
      zero: 'Бос орын жоқ',
    );
    return '$_temp0';
  }

  @override
  String slotLabel(String date, String time, String status) {
    return '$date, $time, $status';
  }

  @override
  String get myBookings => 'Менің брондауларым';

  @override
  String get noBookings => 'Осы аптада брондауыңыз жоқ.';

  @override
  String get release => 'Брондаудан бас тарту';

  @override
  String get releaseBlocked =>
      'Басталуына 10 минуттан аз уақыт қалғанда немесе брондау аяқталғаннан кейін бас тарту мүмкін емес.';

  @override
  String get confirmed => 'Расталды';

  @override
  String get released => 'Босатылды';

  @override
  String get completed => 'Аяқталды';

  @override
  String get dropped => 'Қолданылмады, лимитте есептеледі';

  @override
  String get noShow => 'Келмеді, лимитте есептеледі';

  @override
  String get confirmTitle => 'Брондауды растаңыз';

  @override
  String get confirm => 'Брондау';

  @override
  String get cancel => 'Бас тарту';

  @override
  String get done => 'Дайын';

  @override
  String get success => 'Брондау расталды';

  @override
  String quotaImpact(int count, int limit) {
    return 'Брондаудан кейін: апталық $limit орынның $count орны пайдаланылады.';
  }

  @override
  String get reminder =>
      'Кілтті қабылдау орнынан алып, студенттік картаңызды қалдырыңыз. Келе алмасаңыз, басталуына кемінде 10 минут қалғанда брондаудан бас тартыңыз.';

  @override
  String get loading => 'Апталық кесте жүктелуде';

  @override
  String get loadingHint => 'Жүктелуде';

  @override
  String stale(String error) {
    return 'Кесте ескірген болуы мүмкін. $error';
  }

  @override
  String get mutationAcceptedStale =>
      'Өзгеріс қабылданды, бірақ кестені жаңарту мүмкін болмады. Көрсетілген кесте ескірген болуы мүмкін.';

  @override
  String get submitting => 'Брондау сақталуда';

  @override
  String get empty => 'Осы аптаға кесте жоқ.';

  @override
  String get retry => 'Қайталау';

  @override
  String get offline =>
      'Байланыс жоқ. Қайта қосылып, әрекетті қайталаңыз. Орындардың қолжетімділігі тексерілген жоқ.';

  @override
  String get serviceUnavailable =>
      'Фортепиано бөлмесі қазір қолжетімсіз. Кейінірек қайталап көріңіз.';

  @override
  String get conflict =>
      'Бұл орынды басқа адам брондап қойды. Кесте жаңартылды; басқа уақытты таңдаңыз.';

  @override
  String get conflictUnverified =>
      'Бұл орынды басқа адам брондап қойды. Кестені жаңарту үшін желіге қосылыңыз.';

  @override
  String get quotaError => 'Апталық брондау лимитіне жеттіңіз.';

  @override
  String get windowError => 'Брондау уақыты аяқталды.';

  @override
  String get pastError => 'Бұл уақыт басталып кетті.';

  @override
  String get deadlineError => 'Бас тарту мерзімі өтті.';

  @override
  String get campusAccountRequired =>
      'Фортепиано бөлмесі NU студенттеріне арналған.\nБөлмені пайдалану үшін NUmer қолданбасына университеттік поштаңызбен (@nu.edu.kz) кіріңіз.';

  @override
  String get genericError =>
      'Бұл әрекет қолжетімсіз. Кестені жаңартып, қайталап көріңіз.';

  @override
  String get developmentClosed =>
      'Жеке іске қосу тек әзірлеуге арналған debug нұсқасында қолжетімді.';

  @override
  String get developmentMisconfigured =>
      'Бұл нұсқада брондау сервисіне қосылу баптаулары жоқ.';

  @override
  String get releaseTitle => 'Бұл орыннан бас тартасыз ба?';

  @override
  String get releaseSuccess => 'Орын босатылды';

  @override
  String weekLabel(String start, String end) {
    return '$start - $end';
  }

  @override
  String timeRange(String start, String end) {
    return '$start - $end';
  }

  @override
  String nextWeekOpensAt(String date) {
    return 'Келесі апта $date сағат 21:00-де ашылады';
  }

  @override
  String opensAt(String date) {
    return '$date сағат 21:00-де ашылады';
  }
}
