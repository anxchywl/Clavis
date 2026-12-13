import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:numer_ui/numer_ui.dart';

import '../application/piano_room_controller.dart';
import '../application/piano_room_scope.dart';
import '../domain/piano_room_models.dart';
import '../l10n/piano_room_strings.dart';
import 'booking_bar.dart';
import 'hour_sheet.dart';
import 'piano_room_formatting.dart';
import 'week_grid.dart';
import 'week_pager.dart';
import 'week_status.dart';

// a phone column even on a tablet, so cells never stretch across the screen
const double _readingWidth = 576;

class PianoRoomScreen extends StatefulWidget {
  const PianoRoomScreen({
    super.key,
    required this.isReminding,
    required this.onRemindChanged,
  });

  // null while the host cannot remind
  final ValueListenable<bool>? isReminding;
  final ValueChanged<bool>? onRemindChanged;

  @override
  State<PianoRoomScreen> createState() => _PianoRoomScreenState();
}

class _PianoRoomScreenState extends State<PianoRoomScreen> {
  late PianoRoomController _controller;
  Route<void>? _hourRoute;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller = PianoRoomScope.of(context);
  }

  // a sheet of the account that left must not stay over the next one
  @override
  void dispose() {
    final route = _hourRoute;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
    super.dispose();
  }

  Future<void> _book() async {
    final controller = _controller;
    try {
      await controller.book(controller.pickedSlots);
    } finally {
      if (controller.wasChanged) unawaited(HapticFeedback.lightImpact());
    }
  }

  Future<void> _openHour(PianoRoomSlot slot) async {
    final controller = _controller;
    final booking = controller.bookingOf(slot);
    if (booking == null || controller.submitting) return;
    await showNumerFormSheet<void>(
      context,
      builder: (context) {
        final route = ModalRoute.of(context);
        if (mounted) _hourRoute = route as Route<void>?;
        return PianoRoomStringsScope(
          child: HourSheet(controller: controller, booking: booking),
        );
      },
    );
    if (!mounted) return;
    _hourRoute = null;
    // its error was said in the sheet
    if (controller.mutationFailure != null) controller.clearOutcome();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = PianoRoomLocalizations.of(context);
    final c = _controller;
    // the bar takes this inset from the page
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => NumerScrollPage(
        title: NumerFittedTitle(s.title),
        actions: [?_bell(s)],
        onRefresh: c.canRetryLoad ? c.load : null,
        bottomBar: _bar(s),
        slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _readingWidth),
                child: Padding(
                  padding: EdgeInsets.only(
                    left: NumerSpace.md,
                    right: NumerSpace.lg,
                    bottom: bottomInset + NumerSpace.lg,
                  ),
                  child: _content(s),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _bell(PianoRoomLocalizations s) {
    final PianoRoomScreen(:isReminding, :onRemindChanged) = widget;
    if (isReminding == null || onRemindChanged == null) return null;
    return ValueListenableBuilder(
      valueListenable: isReminding,
      builder: (context, isOn, _) => NumerBell(
        isOn: isOn,
        label: s.remindOpening,
        onChanged: onRemindChanged,
      ),
    );
  }

  Widget _bar(PianoRoomLocalizations s) {
    final c = _controller;
    final picked = c.pickedSlots;
    final failure = _hourRoute == null ? c.mutationFailure : null;
    return BookingBar(
      isBusy: c.submitting && _hourRoute == null,
      label: !c.canRetryLoad || picked.isEmpty
          ? null
          : picked.length == 1
          ? s.bookOne(roomSlot(s, picked.single))
          : s.bookMany(picked.length),
      message: !c.canRetryLoad || failure == null
          ? null
          : failureMessage(s, failure, taken: c.takenSlots),
      onBook: _book,
    );
  }

  Widget _content(PianoRoomLocalizations s) {
    final c = _controller;
    if (!c.canRetryLoad) return _message(s, failureMessage(s, c.loadFailure!));
    return Column(
      children: [
        NumerModeSwitch(
          labels: [s.thisWeek, s.nextWeek],
          selected: c.isNextWeek ? 1 : 0,
          onSelect: (index) => c.showWeek(isNext: index == 1),
        ),
        const SizedBox(height: NumerSpace.sm),
        WeekPager(
          week: c.selectedWeek,
          onTurn: (isForward) => c.showWeek(isNext: isForward),
          child: _week(s),
        ),
        WeekStatus(controller: c),
      ],
    );
  }

  Widget _week(PianoRoomLocalizations s) {
    final c = _controller;
    return switch (c.phase) {
      SchedulePhase.failed => _message(s, failureMessage(s, c.loadFailure!)),
      SchedulePhase.empty => _message(s, s.empty),
      SchedulePhase.loading => Semantics(
        liveRegion: true,
        label: s.loading,
        child: NumerPending(
          child: WeekGrid(controller: c, onOwnSlot: _openHour),
        ),
      ),
      SchedulePhase.ready => WeekGrid(controller: c, onOwnSlot: _openHour),
    };
  }

  Widget _message(PianoRoomLocalizations s, String text) => Semantics(
    liveRegion: true,
    child: NumerEmptyState(
      message: text,
      actionLabel: s.retry,
      onAction: _controller.canRetryLoad ? _controller.load : null,
    ),
  );
}
