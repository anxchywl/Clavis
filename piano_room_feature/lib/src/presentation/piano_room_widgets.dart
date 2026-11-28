import 'package:numer_ui/compat.dart';
import 'package:flutter/material.dart';

// secondary text keeps the primary ink so small lines stay readable
Color roomInk(BuildContext context) => AppColors.of(context).textPrimary;

Color roomSurface(BuildContext context) => AppColors.of(context).surface;

Color roomBorder(BuildContext context) => AppColors.of(context).borderGrey;

Color roomAccent(BuildContext context) => AppColors.of(context).primary;

Color roomOnAccent(BuildContext context) => AppColors.of(context).white;

Color roomDanger(BuildContext context) => AppColors.of(context).errorText;

// a quiet text action that still meets the minimum touch target
class RoomTextAction extends StatelessWidget {
  const RoomTextAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: color ?? roomAccent(context),
      minimumSize: const Size(
        AppSpacing.buttonHeightDf,
        AppSpacing.buttonHeightDf,
      ),
      padding: AppSpacing.buttonPaddingCompact,
      textStyle: AppTextStyles.of(context).buttonSmall,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.borderRadiusMd),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

// a failed or empty schedule is a sentence and a way to try again
class RoomStateMessage extends StatelessWidget {
  const RoomStateMessage({
    super.key,
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
    child: Column(
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.of(
              context,
            ).bodyLarge.copyWith(color: roomInk(context)),
          ),
        ),
        AppSpacing.verticalSm,
        RoomTextAction(label: actionLabel, onPressed: onAction),
      ],
    ),
  );
}

class ScheduleSkeleton extends StatelessWidget {
  const ScheduleSkeleton({super.key, required this.loadingLabel});

  final String loadingLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('schedule-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(liveRegion: true, label: loadingLabel),
        const NumerSkeleton(rows: 6),
      ],
    );
  }
}
