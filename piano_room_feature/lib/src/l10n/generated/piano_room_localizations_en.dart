// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'piano_room_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class PianoRoomLocalizationsEn extends PianoRoomLocalizations {
  PianoRoomLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get title => 'Piano Room';

  @override
  String get location => 'Block D6, Room 055';

  @override
  String get previousWeek => 'Previous week';

  @override
  String get nextWeek => 'Next week';

  @override
  String get upcoming => 'Booking has not opened yet';

  @override
  String get open => 'Booking is open';

  @override
  String get closed => 'Booking is closed';

  @override
  String get unavailable => 'Booking status is unavailable';

  @override
  String quota(int booked, int limit) {
    return '$booked of $limit weekly slots used';
  }

  @override
  String remaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bookings remaining',
      one: '$count booking remaining',
      zero: 'No bookings remaining',
    );
    return '$_temp0';
  }

  @override
  String get penalty =>
      'Your weekly limit has been reduced. Only an administrator can restore it.';

  @override
  String get available => 'Available';

  @override
  String get otherBooking => 'Unavailable';

  @override
  String get ownSlot => 'Your booking';

  @override
  String get notEligible => 'Not open for booking';

  @override
  String get bookSlot => 'Book';

  @override
  String availableCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count free slots',
      one: '$count free slot',
      zero: 'No free slots',
    );
    return '$_temp0';
  }

  @override
  String slotLabel(String date, String time, String status) {
    return '$date, $time, $status';
  }

  @override
  String get myBookings => 'My bookings';

  @override
  String get noBookings => 'You have no bookings for this week.';

  @override
  String get release => 'Release slot';

  @override
  String get releaseBlocked =>
      'Release is unavailable within 10 minutes of the start or after the booking ends.';

  @override
  String get confirmed => 'Confirmed';

  @override
  String get released => 'Released';

  @override
  String get completed => 'Completed';

  @override
  String get dropped => 'Dropped, counts toward your quota';

  @override
  String get noShow => 'No-show, counts toward your quota';

  @override
  String get confirmTitle => 'Confirm booking';

  @override
  String get confirm => 'Book this slot';

  @override
  String get cancel => 'Cancel';

  @override
  String get done => 'Done';

  @override
  String get success => 'Booking confirmed';

  @override
  String quotaImpact(int count, int limit) {
    return 'After booking: $count of $limit weekly slots used.';
  }

  @override
  String get reminder =>
      'Collect the key at reception and leave your ID card. If you cannot come, release the slot at least 10 minutes before it starts.';

  @override
  String get loading => 'Loading the weekly schedule';

  @override
  String get loadingHint => 'Loading';

  @override
  String stale(String error) {
    return 'The schedule may be out of date. $error';
  }

  @override
  String get mutationAcceptedStale =>
      'Your change was accepted, but the schedule could not be refreshed. The displayed schedule may be out of date.';

  @override
  String get submitting => 'Saving your booking';

  @override
  String get empty => 'No schedule is available for this week.';

  @override
  String get retry => 'Retry';

  @override
  String get offline =>
      'You are offline. Reconnect and try again. Availability has not been verified.';

  @override
  String get serviceUnavailable =>
      'Piano room is unavailable right now, try again later.';

  @override
  String get conflict =>
      'Someone else booked this slot. The schedule has been refreshed; choose another time.';

  @override
  String get conflictUnverified =>
      'Someone else booked this slot. Reconnect to refresh the schedule.';

  @override
  String get quotaError => 'You have reached your weekly booking limit.';

  @override
  String get windowError => 'The booking window is closed.';

  @override
  String get pastError => 'This slot has already started.';

  @override
  String get deadlineError => 'The release deadline has passed.';

  @override
  String get campusAccountRequired =>
      'Piano room is for NU students.\nSign in to NUmer with your university email (@nu.edu.kz) to use it.';

  @override
  String get genericError =>
      'This action is unavailable. Refresh the schedule and try again.';

  @override
  String get developmentClosed =>
      'Standalone access is available only in debug development builds.';

  @override
  String get developmentMisconfigured =>
      'This build is missing the settings it needs to reach the booking service.';

  @override
  String get releaseTitle => 'Release this slot?';

  @override
  String get releaseSuccess => 'Slot released';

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
    return 'Next week opens $date at 21:00';
  }

  @override
  String opensAt(String date) {
    return 'Opens $date at 21:00';
  }
}
