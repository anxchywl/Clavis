library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'src/application/piano_room_controller.dart';
import 'src/application/piano_room_scope.dart';
import 'src/domain/piano_room_models.dart';
import 'src/domain/piano_room_policy.dart';
import 'src/domain/piano_room_repository.dart';
import 'src/l10n/piano_room_strings.dart';
import 'src/presentation/piano_room_screen.dart';

export 'src/domain/piano_room_failure.dart';
export 'src/domain/piano_room_models.dart';
export 'src/domain/piano_room_policy.dart';
export 'src/domain/piano_room_repository.dart';
export 'src/l10n/piano_room_strings.dart';
export 'src/presentation/piano_room_waiting.dart';

class PianoRoomFeature extends StatefulWidget {
  const PianoRoomFeature({
    super.key,
    required this.session,
    required this.repository,
    required this.policy,
    required this.now,
    this.refreshInterval = const Duration(seconds: 30),
    this.onBooked,
    this.onReleased,
    this.onWeekLoaded,
    this.isOpeningReminderOn,
    this.onOpeningReminderChanged,
  });
  final PianoRoomSession session;
  final PianoRoomRepository repository;
  final PianoRoomPolicy policy;
  final DateTime Function() now;
  final Duration refreshInterval;
  final void Function(PianoRoomBooking booking)? onBooked;
  final void Function(String bookingId)? onReleased;

  // every complete answer, also when it shows what is known already
  final void Function(PianoRoomWeek week)? onWeekLoaded;

  // the bell beside the opening time, there is none without both
  final ValueListenable<bool>? isOpeningReminderOn;
  final ValueChanged<bool>? onOpeningReminderChanged;
  @override
  State<PianoRoomFeature> createState() => _PianoRoomFeatureState();
}

// phones that wait for the same opening do not all ask in the same instant
const _maxOpeningDelayMs = 1000;

class _PianoRoomFeatureState extends State<PianoRoomFeature>
    with WidgetsBindingObserver {
  late PianoRoomController _controller;
  Timer? _timer;
  DateTime? _lastTick;
  Timer? _openingTimer;
  DateTime? _nextOpening;
  final _openingDelay = Duration(
    milliseconds: Random().nextInt(_maxOpeningDelayMs),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _create();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(widget.refreshInterval, (_) => _tick());
    _planOpening();
  }

  // every answer can correct the clock, so each change plans it again
  void _planOpening() {
    final now = widget.now();
    final opening = widget.policy.nextOpening(now);
    // without a next one the timer of an opening just passed still runs
    if (_timer == null || opening == null) return;
    _nextOpening = opening;
    _openingTimer?.cancel();
    _openingTimer = Timer(opening.difference(now) + _openingDelay, _open);
  }

  void _open() {
    final opening = _nextOpening;
    if (opening == null) return;
    if (widget.now().isBefore(opening)) return _planOpening();
    _nextOpening = null;
    _controller.bookingOpened();
  }

  void _tick({bool resumed = false}) {
    final instant = widget.now();
    if (!resumed && instant == _lastTick) return;
    _lastTick = instant;
    if (_controller.submitting ||
        _controller.phase == SchedulePhase.loading ||
        !_controller.canRetryLoad) {
      return;
    }
    if (resumed ||
        (_controller.window == BookingWindowStatus.open &&
            !_controller.hasStaleData)) {
      unawaited(_controller.load());
    } else {
      _controller.timeChanged();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _open();
      _startTimer();
      _tick(resumed: true);
    } else {
      _timer?.cancel();
      _timer = null;
      _openingTimer?.cancel();
    }
  }

  void _create() {
    _lastTick = widget.now();
    _controller = PianoRoomController(
      repository: widget.repository,
      policy: widget.policy,
      session: widget.session,
      now: widget.now,
      // read through the widget, so a rebuilt host callback needs no new state
      onBooked: (booking) => widget.onBooked?.call(booking),
      onReleased: (bookingId) => widget.onReleased?.call(bookingId),
      onWeekLoaded: (week) => widget.onWeekLoaded?.call(week),
    )..addListener(_planOpening);
    unawaited(_controller.load());
  }

  @override
  void didUpdateWidget(PianoRoomFeature oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.studentId != widget.session.studentId ||
        oldWidget.repository != widget.repository ||
        oldWidget.policy != widget.policy) {
      if (oldWidget.session.studentId != widget.session.studentId) {
        _controller.retireAccount();
      }
      _controller.dispose();
      _create();
    }
    if (oldWidget.refreshInterval != widget.refreshInterval) _startTimer();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _openingTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PianoRoomStringsScope(
    child: PianoRoomScope(
      key: ValueKey(widget.session.studentId),
      controller: _controller,
      child: PianoRoomScreen(
        key: ObjectKey(_controller),
        isReminding: widget.isOpeningReminderOn,
        onRemindChanged: widget.onOpeningReminderChanged,
      ),
    ),
  );
}
