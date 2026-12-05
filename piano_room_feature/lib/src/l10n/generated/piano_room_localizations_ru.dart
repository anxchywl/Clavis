// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'piano_room_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class PianoRoomLocalizationsRu extends PianoRoomLocalizations {
  PianoRoomLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get title => 'Фортепианная комната';

  @override
  String get location => 'Блок D6, комната 055';

  @override
  String get previousWeek => 'Предыдущая неделя';

  @override
  String get nextWeek => 'Следующая неделя';

  @override
  String get upcoming => 'Запись ещё не открыта';

  @override
  String get open => 'Запись открыта';

  @override
  String get closed => 'Запись закрыта';

  @override
  String get unavailable => 'Статус записи недоступен';

  @override
  String quota(int booked, int limit) {
    return 'Использовано за неделю: $booked из $limit';
  }

  @override
  String remaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Осталось $count записи',
      many: 'Осталось $count записей',
      few: 'Осталось $count записи',
      one: 'Осталась $count запись',
      zero: 'Доступных записей нет',
    );
    return '$_temp0';
  }

  @override
  String get penalty =>
      'Ваш недельный лимит снижен. Восстановить его может только администратор.';

  @override
  String get available => 'Свободно';

  @override
  String get otherBooking => 'Занято';

  @override
  String get ownSlot => 'Ваша запись';

  @override
  String get notEligible => 'Запись недоступна';

  @override
  String get bookSlot => 'Забронировать';

  @override
  String availableCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count свободного места',
      many: '$count свободных мест',
      few: '$count свободных места',
      one: '$count свободное место',
      zero: 'Свободных мест нет',
    );
    return '$_temp0';
  }

  @override
  String slotLabel(String date, String time, String status) {
    return '$date, $time, $status';
  }

  @override
  String get myBookings => 'Мои записи';

  @override
  String get noBookings => 'На эту неделю у вас нет записей.';

  @override
  String get release => 'Освободить время';

  @override
  String get releaseBlocked =>
      'Освободить время нельзя менее чем за 10 минут до начала или после завершения записи.';

  @override
  String get confirmed => 'Подтверждено';

  @override
  String get released => 'Освобождено';

  @override
  String get completed => 'Завершено';

  @override
  String get dropped => 'Пропущено, учитывается в лимите';

  @override
  String get noShow => 'Неявка, учитывается в лимите';

  @override
  String get confirmTitle => 'Подтвердите запись';

  @override
  String get confirm => 'Записаться';

  @override
  String get cancel => 'Отмена';

  @override
  String get done => 'Готово';

  @override
  String get success => 'Запись подтверждена';

  @override
  String quotaImpact(int count, int limit) {
    return 'После записи: использовано $count из $limit мест за неделю.';
  }

  @override
  String get reminder =>
      'Возьмите ключ на ресепшене и оставьте удостоверение студента. Если не сможете прийти, освободите время не позднее чем за 10 минут до начала.';

  @override
  String get loading => 'Загрузка расписания на неделю';

  @override
  String get loadingHint => 'Загрузка';

  @override
  String stale(String error) {
    return 'Расписание могло устареть. $error';
  }

  @override
  String get mutationAcceptedStale =>
      'Изменение принято, но обновить расписание не удалось. Показанное расписание могло устареть.';

  @override
  String get submitting => 'Сохранение записи';

  @override
  String get empty => 'Расписание на эту неделю отсутствует.';

  @override
  String get retry => 'Повторить';

  @override
  String get offline =>
      'Нет подключения. Восстановите соединение и повторите попытку. Доступность мест не проверена.';

  @override
  String get serviceUnavailable =>
      'Фортепианная комната сейчас недоступна. Попробуйте позже.';

  @override
  String get conflict =>
      'Это время уже заняли. Расписание обновлено; выберите другое время.';

  @override
  String get conflictUnverified =>
      'Это время уже заняли. Подключитесь к сети, чтобы обновить расписание.';

  @override
  String get quotaError => 'Недельный лимит записей исчерпан.';

  @override
  String get windowError => 'Время записи закрыто.';

  @override
  String get pastError => 'Это время уже началось.';

  @override
  String get deadlineError => 'Срок отмены прошёл.';

  @override
  String get campusAccountRequired =>
      'Фортепианная комната доступна студентам NU.\nЧтобы пользоваться комнатой, войдите в NUmer с университетской почтой (@nu.edu.kz).';

  @override
  String get genericError =>
      'Действие недоступно. Обновите расписание и повторите попытку.';

  @override
  String get developmentClosed =>
      'Автономный доступ доступен только в отладочной сборке.';

  @override
  String get developmentMisconfigured =>
      'В этой сборке нет настроек для подключения к сервису бронирования.';

  @override
  String get releaseTitle => 'Освободить это время?';

  @override
  String get releaseSuccess => 'Время освобождено';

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
    return 'Следующая неделя откроется $date в 21:00';
  }

  @override
  String opensAt(String date) {
    return 'Откроется $date в 21:00';
  }
}
