import 'package:flutter/material.dart';
import 'package:numer_ui/compat.dart';

import '../application/piano_room_controller.dart';
import '../domain/piano_room_models.dart';
import '../l10n/piano_room_strings.dart';
import 'booking_sheet.dart';
import 'piano_room_formatting.dart';
import 'piano_room_widgets.dart';

class SlotRow extends StatelessWidget {
  const SlotRow({super.key, required this.slot, required this.controller});
  final PianoRoomSlot slot;
  final PianoRoomController controller;

  @override
  Widget build(BuildContext context) {
    final s = PianoRoomLocalizations.of(context);
    final enabled = controller.eligible(slot);
    void book() => showRoomSheet(
      context,
      BookingSheet(controller: controller, slot: slot),
    );
    final ink = roomInk(context);
    final status = switch (slot.availability) {
      SlotAvailability.own => s.ownSlot,
      SlotAvailability.unavailable => s.otherBooking,
      SlotAvailability.available => enabled ? s.available : s.notEligible,
    };
    // only the exceptions are spelled out; a bookable slot gets the book
    // action and one nobody can book shows just its time
    final visibleStatus = slot.availability == SlotAvailability.available
        ? null
        : status;
    return Semantics(
      label: s.slotLabel(
        roomDate(s, slot.start),
        roomTime(s, slot.start, slot.end),
        status,
      ),
      button: true,
      enabled: enabled,
      onTap: enabled ? book : null,
      excludeSemantics: true,
      child: InkWell(
        onTap: enabled ? book : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSpacing.buttonHeightDf + AppSpacing.sm,
          ),
          child: Padding(
            // the button is tall enough to carry the row on its own
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.df,
              vertical: AppSpacing.xs,
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              runAlignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.df,
              children: [
                Text(
                  roomTime(s, slot.start, slot.end),
                  style: AppTextStyles.of(
                    context,
                  ).bodyLarge.copyWith(color: ink),
                ),
                if (visibleStatus != null)
                  Text(
                    visibleStatus,
                    style: AppTextStyles.of(context).labelLarge.copyWith(
                      color: slot.belongsToCurrentStudent
                          ? roomAccent(context)
                          : ink,
                    ),
                  )
                else if (enabled)
                  AppTextButton(text: s.bookSlot, onPressed: book),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
