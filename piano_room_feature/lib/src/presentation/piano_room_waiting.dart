import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

import '../l10n/piano_room_strings.dart';
import 'room_column.dart';
import 'week_grid.dart';

// what a host shows until the clock tells which week it is
class PianoRoomWaiting extends StatelessWidget {
  const PianoRoomWaiting({super.key});

  @override
  Widget build(BuildContext context) =>
      const PianoRoomStringsScope(child: _Page());
}

class _Page extends StatelessWidget {
  const _Page();

  @override
  Widget build(BuildContext context) {
    final s = PianoRoomLocalizations.of(context);
    return NumerScrollPage(
      title: NumerFittedTitle(s.title),
      slivers: [
        SliverToBoxAdapter(
          child: Semantics(
            liveRegion: true,
            label: s.loading,
            child: NumerPending(
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: RoomColumn(
                    bottomInset: MediaQuery.paddingOf(context).bottom,
                    child: Column(
                      children: [
                        NumerModeSwitch(
                          labels: [s.thisWeek, s.nextWeek],
                          selected: -1,
                          onSelect: (_) {},
                        ),
                        const SizedBox(height: NumerSpace.sm),
                        const WaitingGrid(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
