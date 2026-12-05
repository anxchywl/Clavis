import 'package:flutter/material.dart';
import 'package:numer_ui/numer_ui.dart';

const double _size = 48;
const double _stroke = 3.5;
const Duration _drawing = Duration(milliseconds: 520);

// drawn from the left as if by hand
class DrawnCheck extends StatelessWidget {
  const DrawnCheck({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return ExcludeSemantics(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: NumerMotion.of(context, _drawing),
          curve: NumerMotion.enter,
          builder: (context, drawn, _) => CustomPaint(
            size: const Size.square(_size),
            painter: _CheckPainter(drawn: drawn, color: color),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter({required this.drawn, required this.color});

  final double drawn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Path()
      ..moveTo(size.width * 0.21, size.height * 0.52)
      ..lineTo(size.width * 0.40, size.height * 0.71)
      ..lineTo(size.width * 0.79, size.height * 0.31);
    final line = whole.computeMetrics().single;
    canvas.drawPath(
      line.extractPath(0, line.length * drawn),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = _stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) =>
      oldDelegate.drawn != drawn || oldDelegate.color != color;
}
