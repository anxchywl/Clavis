import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

// a phone column even on a tablet, so cells never stretch across the screen
const double _readingWidth = 576;

class RoomColumn extends StatelessWidget {
  const RoomColumn({super.key, required this.bottomInset, required this.child});

  final double bottomInset;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _readingWidth),
      child: Padding(
        padding: EdgeInsets.only(
          left: NumerSpace.md,
          right: NumerSpace.lg,
          bottom: bottomInset + NumerSpace.lg,
        ),
        child: child,
      ),
    ),
  );
}
