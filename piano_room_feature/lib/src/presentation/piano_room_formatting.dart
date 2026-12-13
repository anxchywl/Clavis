import 'package:intl/intl.dart';

import '../domain/piano_room_failure.dart';
import '../domain/piano_room_models.dart';
import '../l10n/piano_room_strings.dart';

String roomLongDay(PianoRoomLocalizations s, DateTime date) =>
    DateFormat.MMMMEEEEd(s.localeName).format(date);

String roomWeekday(PianoRoomLocalizations s, DateTime date) =>
    DateFormat.E(s.localeName).format(date);

String roomHour(PianoRoomLocalizations s, DateTime start) =>
    DateFormat.Hm(s.localeName).format(start);

String roomTime(PianoRoomLocalizations s, DateTime start, DateTime end) =>
    s.timeRange(roomHour(s, start), roomHour(s, end));

String roomSlot(PianoRoomLocalizations s, PianoRoomSlot slot) =>
    '${roomWeekday(s, slot.start)}, ${roomHour(s, slot.start)}';

// nothing is said about a booking that is simply on
String? bookingStatus(PianoRoomLocalizations s, BookingStatus status) =>
    switch (status) {
      BookingStatus.confirmed || BookingStatus.released => null,
      BookingStatus.completed => s.completed,
      BookingStatus.dropped => s.dropped,
      BookingStatus.noShow => s.noShow,
    };

String failureMessage(
  PianoRoomLocalizations s,
  PianoRoomFailureCode code, {
  List<PianoRoomSlot> taken = const [],
}) => switch (code) {
  PianoRoomFailureCode.offline => s.offline,
  PianoRoomFailureCode.serviceUnavailable => s.serviceUnavailable,
  PianoRoomFailureCode.campusAccountRequired => s.campusAccountRequired,
  PianoRoomFailureCode.conflict when taken.isNotEmpty => s.conflict(
    [for (final slot in taken) roomSlot(s, slot)].join('; '),
  ),
  PianoRoomFailureCode.quota => s.quotaError,
  PianoRoomFailureCode.windowClosed => s.windowError,
  PianoRoomFailureCode.past => s.pastError,
  PianoRoomFailureCode.releaseDeadline => s.deadlineError,
  _ => s.genericError,
};
