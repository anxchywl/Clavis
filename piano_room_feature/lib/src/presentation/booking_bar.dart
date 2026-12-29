import 'dart:math';

import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

import '../l10n/piano_room_strings.dart';

// rises under the week once an hour is picked, the week above keeps its place
class BookingBar extends StatefulWidget {
  const BookingBar({
    super.key,
    required this.label,
    required this.message,
    required this.isBusy,
    required this.onBook,
  });

  // null while nothing is picked
  final String? label;
  final String? message;
  final bool isBusy;
  final VoidCallback onBook;

  @override
  State<BookingBar> createState() => _BookingBarState();
}

class _BookingBarState extends State<BookingBar> {
  // what it said last, so it leaves with its words
  late String? _label = widget.label;
  late String? _message = widget.message;

  bool get _isShown => widget.label != null || widget.message != null;

  @override
  void didUpdateWidget(BookingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isShown) return;
    // the button keeps its words while the picked hours turn into booked ones
    if (!widget.isBusy) _label = widget.label;
    _message = widget.message;
  }

  @override
  Widget build(BuildContext context) => NumerSpringValue(
    value: _isShown ? 1 : 0,
    spring: NumerSpring.settle,
    builder: (context, value) => value <= 0 && !_isShown
        ? const SizedBox.shrink()
        : ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: max(0, value),
              child: IgnorePointer(ignoring: !_isShown, child: _content()),
            ),
          ),
  );

  // where the tab bar of the host stands, above it while it is there
  static double _bottomOf(BuildContext context) {
    final padding = MediaQuery.paddingOf(context).bottom;
    return padding > MediaQuery.viewPaddingOf(context).bottom
        ? padding
        : NumerTabBar.bottomOf(context);
  }

  Widget _content() {
    final s = PianoRoomLocalizations.of(context);
    final message = _message;
    final label = _label;
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          NumerSpace.lg,
          NumerSpace.md,
          NumerSpace.lg,
          _bottomOf(context),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: NumerSpace.md,
          children: [
            if (message != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: context.text.item.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ),
            if (label != null)
              FilledButton(
                onPressed: widget.isBusy ? null : widget.onBook,
                child: NumerButtonChild(
                  label: label,
                  loading: widget.isBusy,
                  loadingHint: s.loadingHint,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
