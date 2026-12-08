import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

import '../application/piano_room_controller.dart';
import '../domain/piano_room_models.dart';
import '../l10n/piano_room_strings.dart';
import 'piano_room_formatting.dart';

const double _lineHeight = 48;

// one line about the week on screen, and what else has to be said
class WeekStatus extends StatelessWidget {
  const WeekStatus({
    super.key,
    required this.controller,
    required this.isReminding,
    required this.onRemindChanged,
  });

  final PianoRoomController controller;

  // null while the host cannot remind
  final ValueListenable<bool>? isReminding;
  final ValueChanged<bool>? onRemindChanged;

  @override
  Widget build(BuildContext context) {
    final s = PianoRoomLocalizations.of(context);
    final c = controller;
    final isReminding = this.isReminding;
    final onRemindChanged = this.onRemindChanged;
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _lineHeight),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: _Line(_status(s))),
              if (_isWaiting && isReminding != null && onRemindChanged != null)
                ValueListenableBuilder(
                  valueListenable: isReminding,
                  builder: (context, isOn, _) => NumerBell(
                    isOn: isOn,
                    label: s.remindOpening,
                    onChanged: onRemindChanged,
                  ),
                ),
            ],
          ),
        ),
        if (c.week?.quota.isPenalized ?? false) _Line(s.penalty),
        if (c.hasStaleData)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(child: _Line(_staleness(s))),
              TextButton(onPressed: c.load, child: Text(s.retry)),
            ],
          ),
      ],
    );
  }

  bool get _isWaiting => controller.isNextWeek
      ? controller.window == BookingWindowStatus.upcoming
      : controller.policy.nextOpening(controller.now()) != null;

  String _status(PianoRoomLocalizations s) {
    if (_isWaiting) return s.opensSunday;
    final c = controller;
    if (!c.isNextWeek) {
      final next = c.policy.shiftDays(c.selectedWeek, 7);
      return c.policy.window(next, c.now()) == BookingWindowStatus.open
          ? s.nextWeekIsOpen
          : s.closed;
    }
    if (c.window != BookingWindowStatus.open) return s.closed;
    final quota = c.week?.quota;
    if (quota == null) return '';
    return quota.remaining == 0 && quota.limit > 0
        ? s.allBooked(quota.limit)
        : s.hoursBooked(quota.booked, quota.limit);
  }

  String _staleness(PianoRoomLocalizations s) => controller.wasChanged
      ? s.acceptedStale
      : s.stale(failureMessage(s, controller.loadFailure!));
}

class _Line extends StatelessWidget {
  const _Line(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: context.text.item.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
