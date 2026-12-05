// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'piano_room_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class PianoRoomLocalizationsRu extends PianoRoomLocalizations {
  PianoRoomLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get title => 'Комната с пианино';

  @override
  String get place =>
      'Блок D6, комната 055\nКлюч на ресепшене, оставьте там ID';

  @override
  String get thisWeek => 'Эта неделя';

  @override
  String get nextWeek => 'Следующая неделя';

  @override
  String get opensSunday => 'Запись откроется в воскресенье в 21:00';

  @override
  String get remindOpening => 'Напомнить, когда откроется запись';

  @override
  String get nextWeekIsOpen => 'Следующая неделя открыта';

  @override
  String get closed => 'Запись закрыта';

  @override
  String hoursBooked(int booked, int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: 'Занято часов: $booked из $limit',
      zero: 'На эту неделю часов нет',
    );
    return '$_temp0';
  }

  @override
  String allBooked(int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: 'Все часы забронированы',
      two: 'Оба часа забронированы',
      one: 'Ваш час забронирован',
    );
    return '$_temp0';
  }

  @override
  String get penalty => 'Ваш недельный лимит снижен';

  @override
  String get available => 'свободно';

  @override
  String get otherBooking => 'занято';

  @override
  String get ownSlot => 'ваше';

  @override
  String get picked => 'выбрано';

  @override
  String get notEligible => 'нельзя забронировать';

  @override
  String slotLabel(String date, String time, String status) {
    return '$date, $time, $status';
  }

  @override
  String bookOne(String slot) {
    return 'Забронировать $slot';
  }

  @override
  String bookMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Забронировать $count часов',
      few: 'Забронировать $count часа',
      one: 'Забронировать $count час',
    );
    return '$_temp0';
  }

  @override
  String get yourHour => 'Ваш час';

  @override
  String get release => 'Освободить';

  @override
  String get released => 'Освобождено';

  @override
  String get releaseBlocked => 'Освободить уже нельзя';

  @override
  String get completed => 'Завершено';

  @override
  String get dropped => 'Пропущено, учитывается в лимите';

  @override
  String get noShow => 'Неявка, учитывается в лимите';

  @override
  String get loading => 'Неделя загружается';

  @override
  String get loadingHint => 'Загрузка';

  @override
  String stale(String error) {
    return '$error Часы могли измениться.';
  }

  @override
  String get acceptedStale => 'Готово, но обновить неделю не удалось.';

  @override
  String get empty => 'На эту неделю расписания нет';

  @override
  String get retry => 'Повторить';

  @override
  String get offline => 'Нет подключения.';

  @override
  String get serviceUnavailable => 'Комната с пианино сейчас недоступна.';

  @override
  String conflict(String slot) {
    return '$slot только что заняли.';
  }

  @override
  String get quotaError => 'На этой неделе часов больше нет.';

  @override
  String get windowError => 'Запись закрыта.';

  @override
  String get pastError => 'Этот час уже начался.';

  @override
  String get deadlineError => 'Освободить уже нельзя.';

  @override
  String get campusAccountRequired =>
      'Фортепианная комната доступна студентам NU.\nЧтобы пользоваться комнатой, войдите в NUmer с университетской почтой (@nu.edu.kz).';

  @override
  String get genericError => 'Не получилось. Попробуйте ещё раз.';

  @override
  String get developmentClosed =>
      'Автономный доступ доступен только в отладочной сборке.';

  @override
  String get developmentMisconfigured =>
      'В этой сборке нет настроек для подключения к сервису бронирования.';

  @override
  String timeRange(String start, String end) {
    return '$start – $end';
  }
}
