import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/catalog_repo.dart';
import '../../router.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/async_value_view.dart';
import '../../shared/widgets/empty_state.dart';
import '../home/home_screen.dart' show openBannerLink;
import 'profile_screen.dart' show infoPages;
import '../../shared/widgets/icon3d.dart';

/// Инфо-страница `/info/:slug` (delivery | contacts | privacy | offer).
class InfoPageScreen extends ConsumerWidget {
  const InfoPageScreen({super.key, required this.slug});

  final String slug;

  String _fallbackTitle(BuildContext context) {
    final key = 'info.$slug';
    final v = context.t(key);
    return v == key ? context.t('info.nav') : v;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(infoPageProvider(slug));
    final lang = context.lang.code;
    final title = page.value?.title(lang);
    return Scaffold(
      appBar: AppBar(title: Text(title != null && title.isNotEmpty ? title : _fallbackTitle(context), overflow: TextOverflow.ellipsis)),
      body: AsyncValueView(
        value: page,
        onRetry: () => ref.invalidate(infoPageProvider(slug)),
        error: (e) {
          if (e is ApiException && e.isNotFound) {
            return Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: LucideIcons.fileQuestion,
                  title: context.t('app.account.info.notFoundTitle'),
                  text: context.t('app.account.info.notFoundText'),
                  actions: [
                    AppButton(
                      label: context.t('app.common.back'),
                      variant: AppButtonVariant.outline,
                      icon: LucideIcons.chevronLeft,
                      onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.profile),
                    ),
                  ],
                ),
              ),
            );
          }
          return Center(
            child: SingleChildScrollView(
              child: ErrorView(error: e, onRetry: () => ref.invalidate(infoPageProvider(slug))),
            ),
          );
        },
        data: (p) {
          final blocks = parseInfoBody(p.body(lang));
          return RefreshIndicator(
            onRefresh: () => ref.refresh(infoPageProvider(slug).future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 20, AppSpacing.page, 32),
              children: [
                Text(p.title(lang).isNotEmpty ? p.title(lang) : _fallbackTitle(context), style: AppText.pageTitle),
                const SizedBox(height: 16),
                if (blocks.isEmpty)
                  Text(context.t('app.account.info.notFoundText'), style: AppText.bodySm)
                else
                  for (final b in blocks) _BlockView(block: b),
                const SizedBox(height: 24),
                const Divider(),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (s, icon) in infoPages)
                      if (s != slug)
                        ActionChip(
                          avatar: BrandIcon(icon, size: 16, color: AppColors.lapis),
                          label: Text(context.t('info.$s')),
                          labelStyle: AppText.text(size: 14, weight: FontWeight.w500, color: AppColors.ink),
                          backgroundColor: AppColors.surface,
                          side: const BorderSide(color: AppColors.line),
                          shape: const StadiumBorder(),
                          onPressed: () => context.pushReplacement(AppRoutes.info(s)),
                        ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

enum InfoBlockKind { heading, paragraph, bullets }

class InfoBlock {
  const InfoBlock(this.kind, this.lines);

  final InfoBlockKind kind;
  final List<String> lines;
}

/// Простая разметка из админки: «## Заголовок», абзацы, «- пункт». HTML вычищается, переносы строк сохраняются.
List<InfoBlock> parseInfoBody(String raw) {
  var s = raw.replaceAll('\r', '');
  // HTML → текст: блочные теги в переносы, пункты списков в «- », остальные теги убрать.
  s = s
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAllMapped(RegExp(r'<h[1-6][^>]*>', caseSensitive: false), (_) => '\n\n## ')
      .replaceAll(RegExp(r'</(p|div|h[1-6]|ul|ol)>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '\n- ')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&laquo;', '«')
      .replaceAll('&raquo;', '»')
      .replaceAll('&mdash;', '—')
      .replaceAll('&ndash;', '–')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
  // Markdown-акценты: **жирный**, __жирный__ — просто убрать маркеры.
  s = s.replaceAll(RegExp(r'\*\*|__'), '');

  final out = <InfoBlock>[];
  for (final chunk in s.split(RegExp(r'\n\s*\n'))) {
    final lines = chunk.split('\n').map((l) => l.trimRight()).where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) continue;
    final first = lines.first.trimLeft();
    final h = RegExp(r'^#{1,6}\s+').firstMatch(first);
    if (h != null) {
      out.add(InfoBlock(InfoBlockKind.heading, [first.substring(h.end).trim()]));
      if (lines.length > 1) out.addAll(_bodyBlocks(lines.sublist(1)));
      continue;
    }
    out.addAll(_bodyBlocks(lines));
  }
  return out;
}

final _bullet = RegExp(r'^\s*(?:[-•*]|\d+[.)])\s+');

List<InfoBlock> _bodyBlocks(List<String> lines) {
  if (lines.every((l) => _bullet.hasMatch(l))) {
    return [InfoBlock(InfoBlockKind.bullets, lines.map((l) => l.replaceFirst(_bullet, '').trim()).toList())];
  }
  return [InfoBlock(InfoBlockKind.paragraph, lines.map((l) => l.trim()).toList())];
}

final _link = RegExp(r'\[([^\]\n]+)\]\((/[^\s)]*)\)');

/// Текст, в котором «[слова](/адрес)» — ссылка на страницу приложения.
class _LinkedText extends StatefulWidget {
  const _LinkedText(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  State<_LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<_LinkedText> {
  final List<TapGestureRecognizer> _taps = [];

  void _clear() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final spans = <TextSpan>[];
    var from = 0;
    for (final m in _link.allMatches(widget.text)) {
      final tap = TapGestureRecognizer()..onTap = () => openBannerLink(context, m[2]);
      _taps.add(tap);
      spans
        ..add(TextSpan(text: widget.text.substring(from, m.start)))
        ..add(
          TextSpan(
            text: m[1],
            recognizer: tap,
            style: const TextStyle(color: AppColors.lapis, fontWeight: FontWeight.w600, decoration: TextDecoration.underline),
          ),
        );
      from = m.end;
    }
    spans.add(TextSpan(text: widget.text.substring(from)));
    return SelectableText.rich(TextSpan(children: spans), style: widget.style);
  }
}

class _BlockView extends StatelessWidget {
  const _BlockView({required this.block});

  final InfoBlock block;

  @override
  Widget build(BuildContext context) {
    final body = AppText.text(size: 16, color: AppColors.ink, height: 1.55);
    switch (block.kind) {
      case InfoBlockKind.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          child: Text(block.lines.first, style: AppText.sectionTitle),
        );
      case InfoBlockKind.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _LinkedText(block.lines.join('\n'), style: body),
        );
      case InfoBlockKind.bullets:
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in block.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 10, right: 10, left: 2),
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(color: AppColors.apricot, shape: BoxShape.circle),
                      ),
                      Expanded(child: _LinkedText(l, style: body)),
                    ],
                  ),
                ),
            ],
          ),
        );
    }
  }
}
