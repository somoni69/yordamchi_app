import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Шапка корневого экрана вкладки («Корзина», «Мои заказы»): заголовок H1 как у «Личного кабинета»
/// и «Каталога», те же отступы, без линии снизу.
class TabAppBar extends StatelessWidget implements PreferredSizeWidget {
  const TabAppBar({super.key, required this.title, this.actions});

  final String title;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      toolbarHeight: 64,
      titleSpacing: AppSpacing.page,
      title: Text(title, style: AppText.pageTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: actions,
    );
  }
}
