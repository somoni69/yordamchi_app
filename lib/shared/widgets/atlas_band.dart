import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Икат-полоса «атлас»: h6, скруглённая; полосы lapis/atlasBlue по 32px, апрельковые штрихи 4px каждые 16px.
/// Использовать умеренно (разделитель секций).
class AtlasBand extends StatelessWidget {
  const AtlasBand({super.key, this.height = 6});

  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: const CustomPaint(painter: _AtlasPainter()),
    ),
  );
}

class _AtlasPainter extends CustomPainter {
  const _AtlasPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final a = Paint()..color = AppColors.lapis;
    final b = Paint()..color = AppColors.atlasBlue;
    final tick = Paint()..color = AppColors.apricot;
    var i = 0;
    for (double x = 0; x < size.width; x += 32, i++) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 32, size.height), i.isEven ? a : b);
    }
    for (double x = 6; x < size.width; x += 16) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 4, size.height), tick);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
