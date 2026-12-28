import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';

/// Плитки разделов в 2 колонки (без горизонтального скролла): иконка, название, подпись.
/// Порядок и видимость приходят из админки (`GET /catalog/sections`).
/// Общие для главной и «Каталога»; [compact] — низкие плитки без подписи, чтобы товары оставались на экране.
class SectionTiles extends StatelessWidget {
  const SectionTiles({super.key, required this.sections, this.compact = false});

  final List<AppSection> sections;
  final bool compact;

  static const double _gap = 10;
  static const double _subGap = 4;
  static const double _nameSize = 15.5;

  /// Мельче название в одну строку не ужимаем — лучше две строки.
  static const double _oneLineMin = 13;

  static const _tones = [
    (AppColors.lapisSoft, AppColors.lapis),
    (AppColors.apricotSoft, AppColors.handnote),
    (AppColors.leafSoft, AppColors.leaf),
    (AppColors.amberSoft, AppColors.amber),
  ];

  double get _padding => compact ? 12 : 14;

  /// Размер названий и высота текста, одинаковые для всех плиток.
  ///
  /// Самое длинное слово помещается целиком: на узком телефоне «Стройматериалы» иначе рвётся посреди слова.
  /// В низких плитках название по возможности в одну строку. Высота — по самой высокой плитке: все четыре равны.
  (TextStyle, double) _measure(BuildContext context, double width) {
    final inherited = DefaultTextStyle.of(context).style;
    final scaler = MediaQuery.textScalerOf(context);
    Size size(String text, TextStyle style, {int maxLines = 1, double maxWidth = double.infinity}) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: inherited.merge(style)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: maxLines,
        ellipsis: '…',
      )..layout(maxWidth: maxWidth);
      final result = painter.size;
      painter.dispose();
      return result;
    }

    final base = AppText.cardTitle.copyWith(fontSize: _nameSize, height: 1.2);
    // 1 — запас на округление
    double fit(Iterable<String> texts) {
      final longest = texts.fold(0.0, (m, t) => math.max(m, size(t, base).width));
      return longest <= width - 1 ? _nameSize : (_nameSize * (width - 1) / longest * 5).floorToDouble() / 5;
    }

    var fontSize = compact ? fit(sections.map((s) => s.name)) : 0.0;
    if (fontSize < _oneLineMin) fontSize = math.max(12, fit(sections.expand((s) => s.name.split(RegExp(r'\s+')))));
    final style = base.copyWith(fontSize: fontSize);

    var height = 0.0;
    for (final s in sections) {
      var h = size(s.name, style, maxLines: 2, maxWidth: width).height;
      final sub = _subtitle(s);
      if (sub.isNotEmpty) h += _subGap + size(sub, AppText.hint, maxLines: 3, maxWidth: width).height;
      height = math.max(height, h);
    }
    return (style, height);
  }

  String _subtitle(AppSection s) => compact ? '' : (s.subtitle ?? '').trim();

  Widget _tile(int i, TextStyle nameStyle, double textHeight) {
    final (bg, fg) = _tones[i % _tones.length];
    return _SectionTile(section: sections[i], bg: bg, fg: fg, compact: compact, padding: _padding, subtitle: _subtitle(sections[i]), nameStyle: nameStyle, textHeight: textHeight);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // 2 — рамка карточки
        final (nameStyle, textHeight) = _measure(context, (box.maxWidth - _gap) / 2 - _padding * 2 - 2);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < sections.length; i += 2) ...[
              if (i > 0) const SizedBox(height: _gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _tile(i, nameStyle, textHeight)),
                    // нечётная последняя — на всю ширину: без «Услуг» их три, рядом осталась бы дыра
                    if (i + 1 < sections.length) ...[const SizedBox(width: _gap), Expanded(child: _tile(i + 1, nameStyle, textHeight))],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({
    required this.section,
    required this.bg,
    required this.fg,
    required this.compact,
    required this.padding,
    required this.subtitle,
    required this.nameStyle,
    required this.textHeight,
  });

  final AppSection section;
  final Color bg;
  final Color fg;
  final bool compact;
  final double padding;
  final String subtitle;
  final TextStyle nameStyle;
  final double textHeight;

  @override
  Widget build(BuildContext context) {
    final s = section;
    return AppCard(
      padding: EdgeInsets.all(padding),
      onTap: () => context.push(AppRoutes.section(s.slug)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionIconBadge(iconKey: s.icon, size: compact ? 40 : 44, bg: bg, fg: fg),
          SizedBox(height: compact ? 8 : 10),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: textHeight),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: nameStyle),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: SectionTiles._subGap),
                  Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.hint),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
