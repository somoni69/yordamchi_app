import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../shared/widgets/widgets.dart';

/// Куда отправить товары, пока прошлый заказ ещё подбирают.
enum AdditionChoice {
  add('add'),
  newOrder('new');

  const AdditionChoice(this.api);

  final String api;
}

/// Есть заказ «Подбираем товары», а клиент отправляет ещё список: добавить к нему (доставка одна) или оформить новый.
/// Закрыли шторку — null, список остаётся на месте.
Future<AdditionChoice?> showAdditionSheet(BuildContext context, {required int number}) {
  return showAppBottomSheet<AdditionChoice>(
    context,
    title: context.t('addition.title', {'n': number}),
    description: context.t('addition.text'),
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton(
          key: const ValueKey('addition-add'),
          label: ctx.t('addition.add', {'n': number}),
          icon: LucideIcons.plus,
          size: AppButtonSize.lg,
          expand: true,
          onPressed: () => Navigator.of(ctx).pop(AdditionChoice.add),
        ),
        const SizedBox(height: 10),
        AppButton(
          key: const ValueKey('addition-new'),
          label: ctx.t('addition.new'),
          variant: AppButtonVariant.outline,
          size: AppButtonSize.lg,
          expand: true,
          onPressed: () => Navigator.of(ctx).pop(AdditionChoice.newOrder),
        ),
      ],
    ),
  );
}
