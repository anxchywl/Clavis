import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

// a flick faster than this turns the week, a slow drag is left alone
const double _swipeVelocity = 240;
const double _slide = 28;
const Duration _turning = Duration(milliseconds: 380);

// the new week slides in from the side it was asked for, by word or by swipe
class WeekPager extends StatefulWidget {
  const WeekPager({
    super.key,
    required this.week,
    required this.onTurn,
    required this.child,
  });

  final DateTime week;
  final ValueChanged<bool> onTurn;
  final Widget child;

  @override
  State<WeekPager> createState() => _WeekPagerState();
}

class _WeekPagerState extends State<WeekPager> {
  bool _isForward = true;

  @override
  void didUpdateWidget(WeekPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.week != oldWidget.week) {
      _isForward = widget.week.isAfter(oldWidget.week);
    }
  }

  void _onSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() >= _swipeVelocity) widget.onTurn(velocity < 0);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragEnd: _onSwipe,
    child: AnimatedSwitcher(
      duration: NumerMotion.of(context, _turning),
      reverseDuration: NumerMotion.of(context, NumerMotion.fast),
      switchInCurve: NumerMotion.enter,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [
          for (final child in previous) IgnorePointer(child: child),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) =>
          FadeTransition(opacity: animation, child: _slideIn(child, animation)),
      child: KeyedSubtree(key: ValueKey(widget.week), child: widget.child),
    ),
  );

  Widget _slideIn(Widget child, Animation<double> animation) {
    if (child.key != ValueKey(widget.week)) return child;
    final from = _isForward ? _slide : -_slide;
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Transform.translate(
        offset: Offset(from * (1 - animation.value), 0),
        child: child,
      ),
      child: child,
    );
  }
}
