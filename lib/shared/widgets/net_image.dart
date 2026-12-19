import 'package:cached_network_image/cached_network_image.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Кэшируемая сетевая картинка с плейсхолдером ImageOff.
class NetImage extends StatelessWidget {
  const NetImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius,
    this.background,
    this.placeholderIconSize = 24,
  });

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? radius;

  /// Фон под картинкой/плейсхолдером (по умолчанию прозрачный, у плейсхолдера surface2).
  final Color? background;
  final double placeholderIconSize;

  @override
  Widget build(BuildContext context) {
    Widget placeholder() => Container(
      width: width,
      height: height,
      color: background ?? AppColors.surface2,
      alignment: Alignment.center,
      child: Icon(LucideIcons.imageOff, size: placeholderIconSize, color: AppColors.ink3),
    );

    final u = url;
    Widget img;
    if (u == null || u.isEmpty) {
      img = placeholder();
    } else {
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
      // Декодируем под размер на экране, а не в исходном разрешении: фото товаров бывают
      // по 1–2 тыс. px — полноразмерное декодирование в сетке давало рывки при скролле и лишнюю память.
      Widget build(double? w) => CachedNetworkImage(
        imageUrl: u,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: w != null && w.isFinite && w > 0 ? (w * dpr).clamp(64, 1440).round() : null,
        fadeInDuration: AppMotion.normal,
        fadeOutDuration: Duration.zero,
        placeholder: (_, _) => Container(width: width, height: height, color: background ?? Colors.transparent),
        errorWidget: (_, _, _) => placeholder(),
      );
      img = width != null && width!.isFinite ? build(width) : LayoutBuilder(builder: (_, c) => build(c.maxWidth));
      if (background != null) img = ColoredBox(color: background!, child: img);
    }
    if (radius != null) img = ClipRRect(borderRadius: radius!, child: img);
    return img;
  }
}
