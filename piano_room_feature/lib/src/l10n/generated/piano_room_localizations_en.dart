// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'piano_room_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class PianoRoomLocalizationsEn extends PianoRoomLocalizations {
  PianoRoomLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get title => 'Piano room';

  @override
  String get place =>
      'Block D6, Room 055\nKey at reception, leave your ID there';

  @override
  String get thisWeek => 'This week';

  @override
  String get nextWeek => 'Next week';

  @override
  String get opensSunday => 'Next week opens Sunday at 21:00';

  @override
  String get remindOpening => 'Remind me when booking opens';

  @override
  String get nextWeekIsOpen => 'Next week is open';

  @override
  String get closed => 'Booking is closed';

  @override
  String hoursBooked(int booked, int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: '$booked of $limit hours booked',
      zero: 'No hours for you this week',
    );
    return '$_temp0';
  }

  @override
  String allBooked(int limit) {
    String _temp0 = intl.Intl.pluralLogic(
      limit,
      locale: localeName,
      other: 'All hours booked',
      two: 'Both hours booked',
      one: 'Your hour is booked',
    );
    return '$_temp0';
  }

  @override
  String get penalty => 'Your weekly limit is reduced';

  @override
  String get available => 'free';

  @override
  String get otherBooking => 'taken';

  @override
  String get ownSlot => 'yours';

  @override
  String get picked => 'picked';

  @override
  String get notEligible => 'cannot be booked';

  @override
  String slotLabel(String date, String time, String status) {
    return '$date, $time, $status';
  }

  @override
  String bookOne(String slot) {
    return 'Book $slot';
  }

  @override
  String bookMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Book $count hours',
    );
    return '$_temp0';
  }

  @override
  String get yourHour => 'Your hour';

  @override
  String get release => 'Release';

  @override
  String get released => 'Released';

  @override
  String get releaseBlocked => 'It can no longer be released';

  @override
  String get completed => 'Completed';

  @override
  String get dropped => 'Dropped, counts toward your limit';

  @override
  String get noShow => 'No-show, counts toward your limit';

  @override
  String get loading => 'Loading the week';

  @override
  String get loadingHint => 'Loading';

  @override
  String stale(String error) {
    return '$error The hours may have changed.';
  }

  @override
  String get acceptedStale => 'Done, but the week could not be refreshed.';

  @override
  String get empty => 'No schedule for this week';

  @override
  String get retry => 'Retry';

  @override
  String get offline => 'You are offline.';

  @override
  String get serviceUnavailable => 'Piano room is unavailable right now.';

  @override
  String conflict(String slot) {
    return 'Someone else just took $slot.';
  }

  @override
  String get quotaError => 'You have no hours left this week.';

  @override
  String get windowError => 'Booking is closed.';

  @override
  String get pastError => 'This hour has already started.';

  @override
  String get deadlineError => 'It can no longer be released.';

  @override
  String get campusAccountRequired =>
      'Piano room is for NU students.\nSign in to NUmer with your university email (@nu.edu.kz) to use it.';

  @override
  String get genericError => 'This did not work. Try again.';

  @override
  String get developmentClosed =>
      'Standalone access is available only in debug development builds.';

  @override
  String get developmentMisconfigured =>
      'This build is missing the settings it needs to reach the booking service.';

  @override
  String timeRange(String start, String end) {
    return '$start – $end';
  }
}
