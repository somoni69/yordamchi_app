import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import 'empty_state.dart';

/// Временный экран-заглушка (заменяется реализацией фичи).
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: EmptyState(icon: LucideIcons.hammer, title: title, text: [context.t('app.common.comingSoon'), ?subtitle].join('\n')),
      ),
    );
  }
}
