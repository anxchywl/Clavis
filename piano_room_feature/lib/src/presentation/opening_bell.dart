import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

import '../l10n/piano_room_strings.dart';

const double _target = 48;
const double _size = 22;
const Duration _ring = Duration(milliseconds: 620);
const double _swing = 0.28;

// swings when it is turned on, like a bell that was touched
class OpeningBell extends StatefulWidget {
  const OpeningBell({super.key, required this.isOn, required this.onChanged});

  final ValueListenable<bool> isOn;
  final ValueChanged<bool> onChanged;

  @override
  State<OpeningBell> createState() => _OpeningBellState();
}

class _OpeningBellState extends State<OpeningBell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _swinging = AnimationController(
    vsync: this,
    duration: _ring,
  );

  @override
  void dispose() {
    _swinging.dispose();
    super.dispose();
  }

  void _toggle() {
    final isOn = !widget.isOn.value;
    if (isOn && !MediaQuery.disableAnimationsOf(context)) {
      _swinging.forward(from: 0);
    }
    widget.onChanged(isOn);
  }

  @override
  Widget build(BuildContext context) {
    final label = PianoRoomLocalizations.of(context).remindOpening;
    return ValueListenableBuilder(
      valueListenable: widget.isOn,
      builder: (context, isOn, _) => Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: NumerPressable(
          onTap: _toggle,
          semanticLabel: label,
          selected: isOn,
          child: SizedBox.square(
            dimension: _target,
            child: RotationTransition(
              alignment: Alignment.topCenter,
              turns: _swinging.drive(_Swing()),
              child: Icon(
                isOn
                    ? Icons.notifications_rounded
                    : Icons.notifications_none_rounded,
                size: _size,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Swing extends Animatable<double> {
  @override
  double transform(double t) => sin(t * 3 * pi) * (1 - t) * _swing / (2 * pi);
}
