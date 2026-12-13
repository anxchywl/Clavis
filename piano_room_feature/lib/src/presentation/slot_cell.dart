import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

const double slotCellHeight = 39;
const double _inset = 2;
const double _checkSize = 18;
const double _pickedFrom = 0.7;
const Size _dash = Size(12, 2);

enum SlotLook { free, picked, own, taken, closed }

class SlotCell extends StatelessWidget {
  const SlotCell({
    super.key,
    required this.look,
    required this.label,
    required this.onTap,
  });

  final SlotLook look;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    final cell = SizedBox(
      height: slotCellHeight,
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: _face(context),
      ),
    );
    if (onTap == null) {
      return Semantics(
        container: true,
        label: label,
        excludeSemantics: true,
        child: cell,
      );
    }
    return NumerPressable(
      onTap: onTap,
      semanticLabel: label,
      selected: look == SlotLook.picked,
      child: cell,
    );
  }

  Widget _face(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPicked = look == SlotLook.picked;
    return NumerSpringValue(
      value: isPicked ? 1 : 0,
      spring: NumerSpring.pop,
      builder: (context, value) => Transform.scale(
        scale: isPicked ? _pickedFrom + (1 - _pickedFrom) * value : 1,
        child: AnimatedContainer(
          duration: NumerMotion.of(context, NumerMotion.slow),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _fill(scheme),
            borderRadius: BorderRadius.circular(NumerRadius.md),
          ),
          child: _mark(scheme),
        ),
      ),
    );
  }

  Color _fill(ColorScheme scheme) => switch (look) {
    SlotLook.free => scheme.primaryContainer,
    SlotLook.picked || SlotLook.own => scheme.primary,
    SlotLook.taken => scheme.surface,
    SlotLook.closed => scheme.surfaceContainerLow,
  };

  Widget? _mark(ColorScheme scheme) => switch (look) {
    SlotLook.picked => Icon(
      Icons.check_rounded,
      size: _checkSize,
      color: scheme.onPrimary,
    ),
    SlotLook.taken => SizedBox.fromSize(
      size: _dash,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.outlineVariant,
          borderRadius: BorderRadius.circular(NumerRadius.full),
        ),
      ),
    ),
    _ => null,
  };
}
