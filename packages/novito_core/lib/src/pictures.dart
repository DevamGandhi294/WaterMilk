import 'package:material_ui/material_ui.dart';

/// Drawings on an 80 x 100 grid, the same ones as in the design.
class ProductPicture extends StatelessWidget {
  const ProductPicture(this.kind, {super.key, this.size = 64});
  final String kind;
  final double size;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(size: Size(size * .8, size), painter: kind == 'milk' ? const _Milk() : _Jar(kind == 'jar_tap')));
}

Paint _fill(int c) => Paint()..color = Color(c);
Paint _pen(int c, double w) => Paint()
  ..color = Color(c)
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round;

class _Jar extends CustomPainter {
  const _Jar(this.tap);
  final bool tap;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 80, s.height / 100);
    c.drawOval(const Rect.fromLTWH(13, 91, 54, 8), _fill(0x1F0E1B2E));
    c.drawRRect(RRect.fromLTRBR(31, 3, 49, 13, const Radius.circular(3)), _fill(0xFF083E99));
    final shape = Path()
      ..moveTo(33, 13)..lineTo(47, 13)..lineTo(47, 18)
      ..cubicTo(47, 22, 66, 24, 66, 35)..lineTo(66, 87)
      ..arcToPoint(const Offset(59, 94), radius: const Radius.circular(7))..lineTo(21, 94)
      ..arcToPoint(const Offset(14, 87), radius: const Radius.circular(7))..lineTo(14, 35)
      ..cubicTo(14, 24, 33, 22, 33, 18)..close();
    c.drawPath(shape, _fill(0xFFBFDBFF));
    c.save();
    c.clipPath(shape);
    c.drawRect(const Rect.fromLTRB(14, 42, 66, 94), _fill(0xFF5B9DF5));
    c.drawRect(const Rect.fromLTRB(53, 42, 66, 94), _fill(0xFF2F78DD));
    c.drawLine(const Offset(14, 57), const Offset(66, 57), _pen(0xFFD9E9FF, 3));
    c.drawLine(const Offset(14, 74), const Offset(66, 74), _pen(0xFFD9E9FF, 3));
    c.restore();
    c.drawLine(const Offset(21, 38), const Offset(21, 86), _pen(0xB3FFFFFF, 4));
    if (tap) {
      final t = Path()..moveTo(40, 80)..lineTo(56, 80)..lineTo(56, 85)..lineTo(62, 85)..lineTo(62, 93)..lineTo(56, 93)..lineTo(56, 89)..lineTo(40, 89)..close();
      c.drawPath(t, _fill(0xFFFFFFFF));
      c.drawPath(t, _pen(0xFF083E99, 2.5));
      c.drawLine(const Offset(49, 80), const Offset(49, 74), _pen(0xFF083E99, 3));
      c.drawLine(const Offset(44, 73), const Offset(54, 73), _pen(0xFF083E99, 3));
    }
  }

  @override
  bool shouldRepaint(_Jar old) => old.tap != tap;
}

class _Milk extends CustomPainter {
  const _Milk();

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 80, s.height / 100);
    c.drawOval(const Rect.fromLTWH(18, 91, 44, 8), _fill(0x1F0E1B2E));
    c.drawRRect(RRect.fromLTRBR(30, 4, 50, 13, const Radius.circular(3)), _fill(0xFF0B57D0));
    final shape = Path()
      ..moveTo(32, 13)..lineTo(48, 13)..lineTo(48, 27)
      ..cubicTo(48, 33, 59, 37, 59, 47)..lineTo(59, 87)
      ..arcToPoint(const Offset(52, 94), radius: const Radius.circular(7))..lineTo(28, 94)
      ..arcToPoint(const Offset(21, 87), radius: const Radius.circular(7))..lineTo(21, 47)
      ..cubicTo(21, 37, 32, 33, 32, 27)..close();
    c.drawPath(shape, _fill(0xFFFFFFFF));
    c.save();
    c.clipPath(shape);
    c.drawRect(const Rect.fromLTRB(21, 56, 59, 94), _fill(0xFFE8F1FF));
    c.restore();
    c.drawPath(shape, _pen(0xFF9DB2D0, 2));
  }

  @override
  bool shouldRepaint(_Milk old) => false;
}

class NovitoLogo extends StatelessWidget {
  const NovitoLogo({super.key, this.size = 46, this.drop = Colors.white, this.mark = const Color(0xFF0B57D0)});
  final double size;
  final Color drop, mark;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: _Logo(drop, mark)));
}

class _Logo extends CustomPainter {
  const _Logo(this.drop, this.mark);
  final Color drop, mark;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 48, s.height / 48);
    c.drawPath(
      Path()
        ..moveTo(24, 3)..cubicTo(32, 13, 39, 20, 39, 29)
        ..arcToPoint(const Offset(9, 29), radius: const Radius.circular(15))
        ..cubicTo(9, 20, 16, 13, 24, 3)..close(),
      Paint()..color = drop,
    );
    c.drawPath(
      Path()..moveTo(17, 29)..lineTo(22, 34)..lineTo(31, 24),
      _pen(mark.toARGB32(), 4)..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Logo old) => old.drop != drop || old.mark != mark;
}
