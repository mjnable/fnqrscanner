import 'package:material_ui/material_ui.dart';

/// The Zanabler mark: three chevrons, drawn from the coordinates of
/// zanabler.com's own `favicon.svg` (viewBox -20 -20 1074 1234), so no SVG
/// package is needed. Colours are Zanabler's: sky blue on the left half,
/// a deeper blue on the right.
class ZanablerLogo extends StatelessWidget {
  const ZanablerLogo({super.key, this.height = 24});

  final double height;

  static const _viewBox = Rect.fromLTWH(-20, -20, 1074, 1234);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Zanabler logo',
      image: true,
      child: SizedBox(
        height: height,
        width: height * _viewBox.width / _viewBox.height,
        child: const CustomPaint(painter: _ZanablerMarkPainter()),
      ),
    );
  }
}

class _ZanablerMarkPainter extends CustomPainter {
  const _ZanablerMarkPainter();

  static const _left = Color(0xFF87CEEB);
  static const _right = Color(0xFF34AADC);

  static const _leftPolygons = [
    [Offset(516, 0), Offset(8, 293), Offset(58, 380), Offset(516, 115)],
    [Offset(516, 563), Offset(215, 737), Offset(263, 821), Offset(516, 675)],
    [Offset(516, 1194), Offset(8, 901), Offset(58, 814), Offset(516, 1079)],
  ];
  static const _rightPolygons = [
    [Offset(516, 0), Offset(1026, 293), Offset(976, 380), Offset(516, 115)],
    [Offset(516, 563), Offset(752, 427), Offset(800, 511), Offset(516, 675)],
    [Offset(516, 1194), Offset(1026, 901), Offset(976, 814), Offset(516, 1079)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final box = ZanablerLogo._viewBox;
    canvas
      ..scale(size.width / box.width, size.height / box.height)
      ..translate(-box.left, -box.top);
    _draw(canvas, _leftPolygons, _left);
    _draw(canvas, _rightPolygons, _right);
  }

  static void _draw(Canvas canvas, List<List<Offset>> polygons, Color color) {
    // The SVG fills each polygon and strokes it 16 wide with round joins.
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeJoin = StrokeJoin.round;
    for (final points in polygons) {
      final path = Path()..addPolygon(points, true);
      canvas
        ..drawPath(path, fill)
        ..drawPath(path, stroke);
    }
  }

  @override
  bool shouldRepaint(_ZanablerMarkPainter oldDelegate) => false;
}
