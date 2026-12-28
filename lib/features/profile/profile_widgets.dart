import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/icon3d.dart';
import '../../shared/widgets/toast.dart';

/// Карточка-группа строк меню (без вложенных карточек): surface, рамка line, радиус 20.
class MenuGroup extends StatelessWidget {
  const MenuGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(const Divider(height: 1, indent: 64));
      rows.add(children[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(title!, style: AppText.groupLabel),
          ),
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.card),
            side: const BorderSide(color: AppColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: rows),
        ),
      ],
    );
  }
}

/// Строка меню: иконка в мягком круге, подпись, подзаголовок, шеврон.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.label,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.tone = AppColors.lapis,
    this.toneBg = AppColors.lapisSoft,
    this.showChevron = true,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color tone;
  final Color toneBg;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              if (Art.forIcon(icon) case final art?)
                Icon3D(art, size: 38)
              else
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: toneBg, shape: BoxShape.circle),
                  child: Icon(icon, size: 18, color: tone),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(size: 15, weight: FontWeight.w500, color: tone == AppColors.lapis ? AppColors.ink : tone),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: tabular(AppText.text(size: 13, color: AppColors.ink3, height: 1.3)),
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
              if (trailing == null && showChevron && onTap != null) const Icon(LucideIcons.chevronRight, size: 20, color: AppColors.ink3),
            ],
          ),
        ),
      ),
    );
  }
}

/// Переключатель языка: пилюля surface2, активный сегмент surface с тенью.
class LanguageSegments extends StatelessWidget {
  const LanguageSegments({super.key, required this.value, required this.onChanged});

  final AppLang value;
  final ValueChanged<AppLang> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Stack(
        children: [
          // Плашка едет под выбранный язык сразу по нажатию.
          Positioned.fill(
            child: AnimatedAlign(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : AppMotion.normal,
              curve: AppMotion.curve,
              alignment: value == AppLang.values.first ? Alignment.centerLeft : Alignment.centerRight,
              child: FractionallySizedBox(
                widthFactor: 1 / AppLang.values.length,
                heightFactor: 1,
                child: DecoratedBox(
                  key: const ValueKey('lang-pill'),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                    boxShadow: const [BoxShadow(color: Color(0x1417203A), blurRadius: 4, offset: Offset(0, 1))],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final l in AppLang.values)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: l == value,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(l),
                      child: SizedBox(
                        height: 40,
                        child: Center(
                          child: Text(
                            l.nativeName,
                            style: AppText.text(size: 14, weight: FontWeight.w700, color: l == value ? AppColors.ink : AppColors.ink3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ссылки на контакты магазина: tel:, t.me, wa.me, instagram, mailto.
class StoreLinks {
  StoreLinks._();

  static Uri? phone(String raw) {
    final d = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (d.isEmpty) return null;
    return Uri(scheme: 'tel', path: d.startsWith('+') ? d : '+$d');
  }

  static Uri? _web(String raw, String base) {
    final v = raw.trim();
    if (v.isEmpty) return null;
    if (v.startsWith('http://') || v.startsWith('https://')) return Uri.tryParse(v);
    final handle = v.replaceFirst(RegExp(r'^@'), '').replaceFirst(RegExp(r'^(www\.)?[a-z.]+\.(me|com)/'), '');
    return Uri.tryParse('$base$handle');
  }

  static Uri? telegram(String raw) => _web(raw, 'https://t.me/');

  static Uri? instagram(String raw) => _web(raw, 'https://instagram.com/');

  static Uri? whatsapp(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return null;
    if (v.startsWith('http')) return Uri.tryParse(v);
    final d = v.replaceAll(RegExp(r'\D'), '');
    return d.isEmpty ? null : Uri.parse('https://wa.me/$d');
  }

  static Uri? email(String raw) => raw.trim().isEmpty ? null : Uri(scheme: 'mailto', path: raw.trim());

  /// Подпись хэндла: «@yordamchi» из URL или как есть.
  static String handle(String raw) {
    final v = raw.trim();
    final m = RegExp(r'(?:t\.me|instagram\.com|wa\.me)/([^/?#]+)').firstMatch(v);
    if (m != null) return m.group(1)!.startsWith('+') || RegExp(r'^\d').hasMatch(m.group(1)!) ? m.group(1)! : '@${m.group(1)}';
    return v;
  }

  static Future<void> open(BuildContext context, Uri? uri) async {
    if (uri == null) return;
    final failText = context.t('app.account.linkError');
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) showToast(context, failText, tone: ToastTone.error);
  }
}
