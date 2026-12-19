import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

import '../application/piano_room_controller.dart';
import '../domain/piano_room_models.dart';
import '../l10n/piano_room_strings.dart';
import 'piano_room_formatting.dart';
import 'slot_cell.dart';

const double _hourWidth = 44;
const double _headerHeight = 42;
const double _maxTextScale = 1.3;
const int _firstHour = 9;
const int _hours = 13;

// seven days and thirteen hours at once, nothing hides behind a scroll
class WeekGrid extends StatelessWidget {
  const WeekGrid({
    super.key,
    required this.controller,
    required this.onOwnSlot,
  });

  final PianoRoomController controller;
  final ValueChanged<PianoRoomSlot> onOwnSlot;

  @override
  Widget build(BuildContext context) {
    final monday = controller.selectedWeek;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _maxTextScale,
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: _hourWidth),
              for (var day = 0; day < DateTime.daysPerWeek; day++)
                Expanded(
                  child: _DayHeader(
                    date: controller.policy.shiftDays(monday, day),
                  ),
                ),
            ],
          ),
          for (var hour = 0; hour < _hours; hour++) _row(context, hour),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int hour) {
    final monday = controller.selectedWeek;
    final start = controller.policy.date(
      monday.year,
      monday.month,
      monday.day,
      _firstHour + hour,
    );
    return Row(
      children: [
        _HourLabel(start),
        for (var day = 0; day < DateTime.daysPerWeek; day++)
          Expanded(child: _cell(context, day, hour)),
      ],
    );
  }

  Widget _cell(BuildContext context, int day, int hour) {
    final week = controller.week;
    // the week keeps its place while it loads
    if (week == null) {
      return const _WaitingCell();
    }
    final slot = week.days[day].slots[hour];
    final look = _lookOf(slot);
    final s = PianoRoomLocalizations.of(context);
    return SlotCell(
      look: look,
      label: s.slotLabel(
        roomLongDay(s, slot.start),
        roomTime(s, slot.start, slot.end),
        _status(s, look),
      ),
      onTap: switch (look) {
        SlotLook.free || SlotLook.picked => () => controller.togglePick(slot),
        SlotLook.own => () => onOwnSlot(slot),
        SlotLook.taken || SlotLook.closed => null,
      },
    );
  }

  SlotLook _lookOf(PianoRoomSlot slot) {
    if (controller.isOwn(slot)) return SlotLook.own;
    if (slot.availability == SlotAvailability.unavailable) {
      return SlotLook.taken;
    }
    if (controller.isPicked(slot)) return SlotLook.picked;
    return controller.isFree(slot) ? SlotLook.free : SlotLook.closed;
  }

  String _status(PianoRoomLocalizations s, SlotLook look) => switch (look) {
    SlotLook.free => s.available,
    SlotLook.picked => s.picked,
    SlotLook.own => s.ownSlot,
    SlotLook.taken => s.otherBooking,
    SlotLook.closed => s.notEligible,
  };
}

// the grid while the clock that names its days is not known
class WaitingGrid extends StatelessWidget {
  const WaitingGrid({super.key});

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: _maxTextScale,
    child: Column(
      children: [
        const SizedBox(height: _headerHeight),
        for (var hour = 0; hour < _hours; hour++)
          Row(
            children: [
              _HourLabel(DateTime(2000, 1, 1, _firstHour + hour)),
              for (var day = 0; day < DateTime.daysPerWeek; day++)
                const Expanded(child: _WaitingCell()),
            ],
          ),
      ],
    ),
  );
}

class _WaitingCell extends StatelessWidget {
  const _WaitingCell();

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: SlotCell(look: SlotLook.closed, label: '', onTap: null),
  );
}

class _HourLabel extends StatelessWidget {
  const _HourLabel(this.start);

  final DateTime start;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _hourWidth,
    child: ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          roomHour(PianoRoomLocalizations.of(context), start),
          style: context.text.meta,
        ),
      ),
    ),
  );
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final s = PianoRoomLocalizations.of(context);
    return Semantics(
      container: true,
      header: true,
      label: roomLongDay(s, date),
      excludeSemantics: true,
      child: SizedBox(
        height: _headerHeight,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            children: [
              Text(roomWeekday(s, date), style: context.text.status()),
              Text('${date.day}', style: context.text.itemStrong),
            ],
          ),
        ),
      ),
    );
  }
}
