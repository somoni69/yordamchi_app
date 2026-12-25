import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';

const String _logoSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="16" fill="#2B3A8F"/>'
    '<path d="M19 17h26v30l-4-3-4 3-4-3-4 3-4-3-4 3-2-1.5z" fill="#FBF8F1"/>'
    '<path d="M24 26h16M24 32h12M24 38h14" stroke="#2B3A8F" stroke-width="2.6" stroke-linecap="round"/>'
    '<circle cx="46" cy="18" r="6" fill="#F29E38"/></svg>';

/// Знак (чек-записка на лаписе с апрельковой точкой). 40px в шапке.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.string(_logoSvg, width: size, height: size, semanticsLabel: context.t('brand.name'));
}

/// Словесный знак «Ёрдамчи.тч» — Geologica 17/700 ink.
class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.showTagline = false, this.color = AppColors.ink});

  final bool showTagline;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final name = Text(context.t('brand.name'), style: AppText.wordmark.copyWith(color: color));
    if (!showTagline) return name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        name,
        Text(context.t('brand.tagline'), style: AppText.text(size: 12.5, color: AppColors.ink3, height: 1.2)),
      ],
    );
  }
}

/// Знак + словесный знак.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.size = 40, this.showTagline = false});

  final double size;
  final bool showTagline;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      LogoMark(size: size),
      const SizedBox(width: 10),
      Wordmark(showTagline: showTagline),
    ],
  );
}
