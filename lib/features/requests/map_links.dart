import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../data/models/service_request.dart';
import '../../shared/widgets/app_button.dart';
import '../profile/profile_widgets.dart';

/// Безопасная ссылка на карту: только http/https.
Uri? safeMapUri(String? raw) {
  final v = raw?.trim();
  if (v == null || v.isEmpty) return null;
  final uri = Uri.tryParse(v);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return null;
  return uri;
}

/// Кнопки «2ГИС», «Google Карты» (по координатам) и/или своя ссылка «Карта».
class MapLinksBar extends StatelessWidget {
  const MapLinksBar({
    super.key,
    this.links,
    this.mapUrl,
    this.alwaysOwn = false,
    this.compact = false,
  });

  final MapLinksData? links;
  final String? mapUrl;

  /// Показывать кнопку «Карта» со своей ссылкой даже если уже есть `links`.
  final bool alwaysOwn;

  /// `sm` внутри карточек и чата, `md` в крупной карточке ответа.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final items = <({String key, String label, Uri uri, IconData? trailing})>[];
    if (links != null) {
      final dgis = safeMapUri(links!.dgis);
      final google = safeMapUri(links!.google);
      if (dgis != null) {
        items.add((key: 'dgis', label: context.t('addr.dgis'), uri: dgis, trailing: LucideIcons.externalLink));
      }
      if (google != null) {
        items.add((key: 'google', label: context.t('addr.google'), uri: google, trailing: LucideIcons.externalLink));
      }
    }
    final own = safeMapUri(mapUrl);
    if (own != null && (items.isEmpty || alwaysOwn)) {
      items.add((key: 'own', label: context.t('addr.ownMap'), uri: own, trailing: LucideIcons.externalLink));
    }
    if (items.isEmpty) return const SizedBox.shrink();

    final size = compact ? AppButtonSize.sm : AppButtonSize.md;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          AppButton(
            key: ValueKey('map-link-${item.key}'),
            label: item.label,
            trailingIcon: item.trailing,
            size: size,
            onPressed: () => StoreLinks.open(context, item.uri),
          ),
      ],
    );
  }
}
