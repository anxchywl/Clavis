import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/piano_room_failure.dart';
import '../domain/piano_room_models.dart';
import '../domain/piano_room_policy.dart';
import '../domain/piano_room_repository.dart';
import '../domain/piano_room_snapshot_validator.dart';

enum SchedulePhase { loading, ready, empty, failed }

class PianoRoomController extends ChangeNotifier {
  PianoRoomController({
    required this.repository,
    required this.policy,
    required this.session,
    required this.now,
    this.onBooked,
    this.onReleased,
  }) : selectedWeek = policy.initialWeek(now()),
       selectedDay = policy.initialDay(now());

  final PianoRoomRepository repository;
  final PianoRoomPolicy policy;
  final PianoRoomSession session;
  final DateTime Function() now;
  final void Function(PianoRoomBooking booking)? onBooked;
  final void Function(String bookingId)? onReleased;

  DateTime selectedWeek;
  int selectedDay;
  PianoRoomWeek? week;
  SchedulePhase phase = SchedulePhase.loading;
  PianoRoomFailureCode? loadFailure;
  PianoRoomFailureCode? mutationFailure;
  PianoRoomBooking? confirmedBooking;
  bool submitting = false;
  bool refreshing = false;

  int _generation = 0;
  bool _disposed = false;
  bool _accountRetired = false;
  bool _loadRunning = false;
  bool _loadQueued = false;
  DateTime? _loadingWeek;
  Future<void>? _loadCycle;
  final Map<String, String> _requests = {};

  BookingWindowStatus get window => policy.window(selectedWeek, now());
  bool get hasStaleData => week != null && loadFailure != null;
  bool get canRetryLoad =>
      loadFailure != PianoRoomFailureCode.campusAccountRequired;

  // a slot that has started is taken by nobody but is no longer free
  int freeSlots(PianoRoomDay day) => day.slots
      .where(
        (slot) =>
            slot.availability == SlotAvailability.available &&
            slot.start.isAfter(now()),
      )
      .length;

  // only the week in progress is asked when the next one opens
  DateTime? get nextOpening =>
      window == BookingWindowStatus.closed &&
          selectedWeek == policy.mondayOf(now())
      ? policy.nextOpening(now())
      : null;

  bool eligible(PianoRoomSlot slot) =>
      phase == SchedulePhase.ready &&
      !submitting &&
      slot.isEligible &&
      slot.start.isAfter(now()) &&
      window == BookingWindowStatus.open;

  bool canRelease(PianoRoomBooking booking) =>
      !submitting &&
      phase == SchedulePhase.ready &&
      policy.canRelease(booking, session.studentId, now());

  void selectDay(int index) {
    if (index < 0 || index > 6 || index == selectedDay) return;
    selectedDay = index;
    notifyListeners();
  }

  Future<void> moveWeek(int offset) async {
    if (offset == 0 || _disposed || !canRetryLoad) return;
    selectedWeek = policy.shiftDays(selectedWeek, offset * 7);
    _generation++;
    confirmedBooking = null;
    mutationFailure = null;
    await load(preserveData: false);
  }

  Future<void> load({bool preserveData = true}) {
    if (_disposed || !canRetryLoad) return Future.value();
    final hasSelectedWeek = week?.monday == selectedWeek;
    if (preserveData && hasSelectedWeek) {
      refreshing = true;
      loadFailure = null;
    } else {
      week = null;
      phase = SchedulePhase.loading;
      loadFailure = null;
      refreshing = false;
    }
    notifyListeners();

    if (_loadRunning) {
      if (_loadingWeek != selectedWeek) _loadQueued = true;
      return _loadCycle!;
    }

    late final Future<void> cycle;
    cycle = _runLoadCycle().whenComplete(() {
      if (identical(_loadCycle, cycle)) _loadCycle = null;
    });
    _loadCycle = cycle;
    return cycle;
  }

  Future<void> _runLoadCycle() async {
    _loadRunning = true;
    try {
      do {
        _loadQueued = false;
        final monday = selectedWeek;
        _loadingWeek = monday;
        await _loadWeek(monday);
      } while (!_disposed &&
          canRetryLoad &&
          (_loadQueued || _loadingWeek != selectedWeek));
    } finally {
      _loadRunning = false;
      _loadingWeek = null;
    }
  }

  Future<void> _loadWeek(DateTime monday) async {
    try {
      final result = await repository.loadWeek(monday);
      validatePianoRoomWeek(
        result,
        requestedMonday: monday,
        studentId: session.studentId,
        policy: policy,
      );
      if (_disposed || monday != selectedWeek || !canRetryLoad) return;
      week = result;
      phase = result.days.isEmpty ? SchedulePhase.empty : SchedulePhase.ready;
      loadFailure = null;
    } on PianoRoomFailure catch (failure) {
      _applyLoadFailure(monday, failure.code);
    } catch (_) {
      _applyLoadFailure(monday, PianoRoomFailureCode.unavailable);
    }
    if (!_disposed && monday == selectedWeek) {
      refreshing = false;
      notifyListeners();
    }
  }

  void _applyLoadFailure(DateTime monday, PianoRoomFailureCode code) {
    if (_disposed || monday != selectedWeek || !canRetryLoad) return;
    loadFailure = code;
    refreshing = false;
    if (!canRetryLoad ||
        week?.monday != monday ||
        phase == SchedulePhase.empty) {
      week = null;
      phase = SchedulePhase.failed;
    }
  }

  void timeChanged() {
    if (!_disposed) notifyListeners();
  }

  int projectedBooked(String slotId) => week!.quota.afterBooking(
    alreadyCounted: week!.bookings.any(
      (booking) =>
          booking.slotId == slotId && policy.countsTowardQuota(booking.status),
    ),
  );

  bool get canRetryMutation =>
      mutationFailure == null ||
      mutationFailure == PianoRoomFailureCode.offline ||
      mutationFailure == PianoRoomFailureCode.serviceUnavailable;

  void clearOutcome() {
    mutationFailure = null;
    confirmedBooking = null;
  }

  Future<bool> book(PianoRoomSlot slot) async {
    if (submitting || _disposed) return false;
    final request = _requests.putIfAbsent(
      slot.id,
      () => List.generate(
        24,
        (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join(),
    );
    return _mutate(
      () => repository.book(slotId: slot.id, requestId: request),
      report: (booked) => onBooked?.call(booked!),
    );
  }

  Future<bool> release(PianoRoomBooking booking) => _mutate(() async {
    await repository.release(booking.id);
    _requests.remove(booking.slotId);
    return null;
  }, report: (_) => onReleased?.call(booking.id));

  // an accepted change belongs to the old account, so its host must not hear it
  void retireAccount() => _accountRetired = true;

  Future<bool> _mutate(
    Future<PianoRoomBooking?> Function() operation, {
    required void Function(PianoRoomBooking? booking) report,
  }) async {
    if (submitting || _disposed) return false;
    final generation = _generation;
    submitting = true;
    clearOutcome();
    notifyListeners();
    PianoRoomBooking? booking;
    var accepted = false;
    try {
      booking = await operation();
      accepted = true;
    } on PianoRoomFailure catch (failure) {
      if (!_disposed && generation == _generation) {
        mutationFailure = failure.code;
      }
    } catch (_) {
      if (!_disposed && generation == _generation) {
        mutationFailure = PianoRoomFailureCode.unavailable;
      }
    }
    // a host error propagates from here, after the screen has been settled
    try {
      if (accepted && !_accountRetired) report(booking);
    } finally {
      if (!_disposed) {
        submitting = false;
        if (generation == _generation) {
          if (accepted) confirmedBooking = booking;
          if (mutationFailure == PianoRoomFailureCode.campusAccountRequired) {
            _applyLoadFailure(
              selectedWeek,
              PianoRoomFailureCode.campusAccountRequired,
            );
          }
          if (canRetryLoad) {
            await load();
          } else {
            notifyListeners();
          }
        } else {
          notifyListeners();
        }
      }
    }
    return accepted && !_disposed && generation == _generation;
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
