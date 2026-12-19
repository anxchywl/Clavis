import 'dart:async';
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
    this.onWeekLoaded,
  }) : selectedWeek = policy.initialWeek(now());

  final PianoRoomRepository repository;
  final PianoRoomPolicy policy;
  final PianoRoomSession session;
  final DateTime Function() now;
  final void Function(PianoRoomBooking booking)? onBooked;
  final void Function(String bookingId)? onReleased;
  final void Function(PianoRoomWeek week)? onWeekLoaded;

  DateTime selectedWeek;
  PianoRoomWeek? week;
  SchedulePhase phase = SchedulePhase.loading;
  PianoRoomFailureCode? loadFailure;
  PianoRoomFailureCode? mutationFailure;
  // the hours of the last request that someone else took first
  List<PianoRoomSlot> takenSlots = const [];
  // the last request changed something, also when the rest of it failed
  bool wasChanged = false;
  bool submitting = false;
  bool refreshing = false;

  int _generation = 0;
  bool _disposed = false;
  bool _accountRetired = false;
  bool _loadRunning = false;
  bool _loadQueued = false;
  DateTime? _loadingWeek;
  DateTime? _changingWeek;
  // a change overlaps the running load, its answer may not show the change
  bool _isAnswerOld = false;
  Future<void>? _loadCycle;
  final Map<String, String> _requests = {};
  final List<String> _picks = [];
  // accepted but not yet in a loaded week, so a failed refresh cannot hide them
  final Map<String, PianoRoomBooking> _accepted = {};

  BookingWindowStatus get window => policy.window(selectedWeek, now());
  bool get hasStaleData => week != null && loadFailure != null;
  bool get canRetryLoad =>
      loadFailure != PianoRoomFailureCode.campusAccountRequired;

  DateTime get _currentWeek => policy.mondayOf(now());
  bool get isNextWeek => selectedWeek.isAfter(_currentWeek);

  // the most hours that can be picked at once
  int get _room => week?.quota.remaining ?? 0;

  List<PianoRoomSlot> get pickedSlots => [
    for (final day in week?.days ?? const <PianoRoomDay>[])
      for (final slot in day.slots)
        if (_picks.contains(slot.id)) slot,
  ];

  bool isPicked(PianoRoomSlot slot) => _picks.contains(slot.id);

  bool isOwn(PianoRoomSlot slot) =>
      slot.belongsToCurrentStudent || _accepted.containsKey(slot.id);

  bool isFree(PianoRoomSlot slot) =>
      phase == SchedulePhase.ready &&
      slot.isEligible &&
      !isOwn(slot) &&
      slot.start.isAfter(now()) &&
      window == BookingWindowStatus.open;

  // the booking behind an hour of your own
  PianoRoomBooking? bookingOf(PianoRoomSlot slot) {
    for (final booking in week?.bookings ?? const <PianoRoomBooking>[]) {
      if (booking.slotId == slot.id &&
          booking.status != BookingStatus.released) {
        return booking;
      }
    }
    return _accepted[slot.id];
  }

  bool canRelease(PianoRoomBooking booking) =>
      !submitting &&
      phase == SchedulePhase.ready &&
      policy.canRelease(booking, session.studentId, now());

  // one pick too many replaces the oldest
  void togglePick(PianoRoomSlot slot) {
    if (submitting || _disposed) return;
    if (!_picks.remove(slot.id)) {
      if (!isFree(slot) || _room == 0) return;
      if (_picks.length >= _room) _picks.removeAt(0);
      _picks.add(slot.id);
    }
    clearOutcome();
    notifyListeners();
  }

  void _dropLostPicks() {
    final free = {
      for (final slot in pickedSlots)
        if (isFree(slot)) slot.id,
    };
    _picks.retainWhere(free.contains);
    while (_picks.length > _room) {
      _picks.removeAt(0);
    }
  }

  Future<void> showWeek({required bool isNext}) async {
    if (_disposed || !canRetryLoad || isNext == isNextWeek) return;
    _turnTo(isNext ? policy.shiftDays(_currentWeek, 7) : _currentWeek);
    await load(preserveData: false);
  }

  void _turnTo(DateTime monday) {
    selectedWeek = monday;
    _generation++;
    _picks.clear();
    _accepted.clear();
    clearOutcome();
  }

  // the timer keeps the last failure on screen until an answer comes
  Future<void> load({bool preserveData = true, bool keepsFailure = false}) {
    if (_disposed || !canRetryLoad) return Future.value();
    if (selectedWeek.isBefore(_currentWeek)) _turnTo(_currentWeek);
    final hasSelectedWeek = week?.monday == selectedWeek;
    if (preserveData && hasSelectedWeek) {
      refreshing = true;
      if (!keepsFailure) loadFailure = null;
    } else {
      week = null;
      phase = SchedulePhase.loading;
      loadFailure = null;
      refreshing = false;
    }
    notifyListeners();

    if (_loadRunning) {
      if (_loadingWeek != selectedWeek || (_isAnswerOld && !submitting)) {
        _loadQueued = true;
      }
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
    _isAnswerOld = submitting && _changingWeek == monday;
    PianoRoomWeek? loaded;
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
      _accepted.clear();
      _dropLostPicks();
      if (phase == SchedulePhase.ready && !_isAnswerOld) loaded = result;
    } on PianoRoomFailure catch (failure) {
      _applyLoadFailure(monday, failure.code);
    } catch (_) {
      _applyLoadFailure(monday, PianoRoomFailureCode.unavailable);
    }
    if (!_disposed && monday == selectedWeek) {
      refreshing = false;
      notifyListeners();
    }
    if (loaded != null && !_accountRetired) onWeekLoaded?.call(loaded);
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
    if (_disposed) return;
    if (selectedWeek.isBefore(_currentWeek)) {
      unawaited(load());
      return;
    }
    if (!submitting) _dropLostPicks();
    notifyListeners();
  }

  // the free hours come with an answer given after the opening
  void bookingOpened() {
    final hasOpenWeek =
        week?.monday == selectedWeek &&
        week?.window == BookingWindowStatus.open &&
        !hasStaleData;
    if (submitting || window != BookingWindowStatus.open || hasOpenWeek) {
      return timeChanged();
    }
    if (_loadingWeek == selectedWeek) _isAnswerOld = true;
    unawaited(load());
  }

  bool get canRetryMutation =>
      mutationFailure == null ||
      mutationFailure == PianoRoomFailureCode.offline ||
      mutationFailure == PianoRoomFailureCode.serviceUnavailable;

  void clearOutcome() {
    mutationFailure = null;
    takenSlots = const [];
    wasChanged = false;
  }

  String _requestFor(String slotId) => _requests.putIfAbsent(
    slotId,
    () => List.generate(
      24,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join(),
  );

  // a known request gets its old booking back, even one that was released since
  Future<PianoRoomBooking> _request(String slotId) async {
    Future<PianoRoomBooking> send() =>
        repository.book(slotId: slotId, requestId: _requestFor(slotId));
    final booking = await send();
    if (booking.status != BookingStatus.released || _accountRetired) {
      return booking;
    }
    _requests.remove(slotId);
    return send();
  }

  // the server takes one hour at a time, a lost one does not stop the next
  Future<bool> book(List<PianoRoomSlot> slots) => _mutate((accept) async {
    PianoRoomFailure? lost;
    final taken = <PianoRoomSlot>[];
    for (final slot in slots) {
      if (_accountRetired) return;
      try {
        final booking = await _request(slot.id);
        _accepted[slot.id] = booking;
        accept(() => onBooked?.call(booking));
      } on PianoRoomFailure catch (failure) {
        if (failure.code != PianoRoomFailureCode.conflict) rethrow;
        lost = failure;
        taken.add(slot);
        _picks.remove(slot.id);
        takenSlots = taken;
      }
    }
    if (lost != null) throw lost;
  });

  Future<bool> release(PianoRoomBooking booking) => _mutate((accept) async {
    await repository.release(booking.id);
    _requests.remove(booking.slotId);
    _accepted.remove(booking.slotId);
    accept(() => onReleased?.call(booking.id));
  });

  // an accepted change belongs to the old account, so its host must not hear it
  void retireAccount() => _accountRetired = true;

  Future<bool> _mutate(
    Future<void> Function(void Function(VoidCallback report) accept) operation,
  ) async {
    if (submitting || _disposed) return false;
    final generation = _generation;
    submitting = true;
    _changingWeek = selectedWeek;
    if (_loadingWeek == selectedWeek) _isAnswerOld = true;
    clearOutcome();
    notifyListeners();
    final reports = <VoidCallback>[];
    PianoRoomFailureCode? failed;
    try {
      await operation(reports.add);
    } on PianoRoomFailure catch (failure) {
      failed = failure.code;
    } catch (_) {
      failed = PianoRoomFailureCode.unavailable;
    }
    // a host error propagates from here, after the screen has been settled
    try {
      if (!_accountRetired) _reportAll(reports);
    } finally {
      if (!_disposed) {
        await _settle(
          isCurrent: generation == _generation,
          failed: failed,
          isChanged: reports.isNotEmpty,
        );
      }
    }
    return failed == null && !_disposed && generation == _generation;
  }

  // one that throws does not keep the others from the host
  void _reportAll(Iterable<VoidCallback> reports) {
    if (reports.isEmpty) return;
    try {
      reports.first();
    } finally {
      _reportAll(reports.skip(1));
    }
  }

  Future<void> _settle({
    required bool isCurrent,
    required PianoRoomFailureCode? failed,
    required bool isChanged,
  }) async {
    submitting = false;
    if (!isCurrent) {
      _accepted.clear();
      clearOutcome();
      // the open week was loaded before the change
      if (isChanged && canRetryLoad) return load();
      return notifyListeners();
    }
    mutationFailure = failed;
    wasChanged = isChanged;
    _picks.removeWhere(_accepted.containsKey);
    if (failed == PianoRoomFailureCode.campusAccountRequired) {
      _applyLoadFailure(
        selectedWeek,
        PianoRoomFailureCode.campusAccountRequired,
      );
    }
    if (canRetryLoad) return load();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
