import 'dart:async';

import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

import '../application/piano_room_controller.dart';
import '../domain/piano_room_failure.dart';
import '../domain/piano_room_models.dart';
import '../l10n/piano_room_strings.dart';
import 'drawn_check.dart';
import 'piano_room_formatting.dart';

const Duration _farewell = Duration(milliseconds: 1400);

// an hour of your own, it turns into the answer in place and then leaves
class HourSheet extends StatefulWidget {
  const HourSheet({super.key, required this.controller, required this.booking});

  final PianoRoomController controller;
  final PianoRoomBooking booking;

  @override
  State<HourSheet> createState() => _HourSheetState();
}

class _HourSheetState extends State<HourSheet> {
  bool _isBusy = false;
  bool _isReleased = false;
  Timer? _leaving;

  PianoRoomController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.clearOutcome();
  }

  @override
  void dispose() {
    _leaving?.cancel();
    super.dispose();
  }

  Future<void> _release() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    var isReleased = false;
    try {
      isReleased = await _controller.release(widget.booking);
    } finally {
      // a throwing host callback must not leave the sheet locked
      if (mounted) {
        setState(() {
          _isBusy = false;
          _isReleased = isReleased;
        });
      }
    }
    if (!mounted || !isReleased) return;
    _leaving = Timer(_farewell, () {
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = PianoRoomLocalizations.of(context);
    return NumerSheetStepsScope(
      onBack: null,
      isBusy: _isBusy,
      child: NumerSheetFrame(
        child: NumerStepMorph(
          child: Column(
            key: ValueKey(_isReleased),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              NumerSheetBar(
                title: _isReleased ? s.released : s.yourHour,
                hasBack: false,
              ),
              const SizedBox(height: NumerSpace.sm),
              Text(
                roomTime(s, widget.booking.start, widget.booking.end),
                textAlign: TextAlign.center,
                style: context.text.figure,
              ),
              Text(
                roomLongDay(s, widget.booking.start),
                textAlign: TextAlign.center,
                style: context.text.heading,
              ),
              const SizedBox(height: NumerSpace.lg),
              if (_isReleased)
                const DrawnCheck()
              else
                ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) => _details(context, s),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _details(BuildContext context, PianoRoomLocalizations s) {
    final scheme = Theme.of(context).colorScheme;
    final failure = _controller.canRetryLoad
        ? _controller.mutationFailure
        : _controller.loadFailure;
    final canRelease = _isBusy || _controller.canRelease(widget.booking);
    final quiet = context.text.item.copyWith(color: scheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          canRelease
              ? s.place
              : bookingStatus(s, widget.booking.status) ?? s.releaseBlocked,
          textAlign: TextAlign.center,
          style: quiet,
        ),
        if (failure != null) ...[
          const SizedBox(height: NumerSpace.lg),
          Semantics(
            liveRegion: true,
            child: Text(
              failureMessage(s, failure),
              textAlign: TextAlign.center,
              style: context.text.item.copyWith(color: scheme.error),
            ),
          ),
        ],
        if (canRelease &&
            failure != PianoRoomFailureCode.campusAccountRequired) ...[
          const SizedBox(height: NumerSpace.xl),
          FilledButton(
            style: NumerTheme.destructive(scheme),
            onPressed: _isBusy ? null : _release,
            child: NumerButtonChild(
              label: s.release,
              loading: _isBusy,
              loadingHint: s.loadingHint,
            ),
          ),
        ],
      ],
    );
  }
}
