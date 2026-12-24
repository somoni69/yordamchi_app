import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../../shared/widgets/widgets.dart';
import 'orders_providers.dart';

/// Куда отправить товары, пока прошлый заказ не доставлен.
enum AdditionChoice {
  add('add'),
  newOrder('new'),

  /// «Отмена» под сообщением в чате, когда курьер уже едет: заказ не создаётся.
  dismiss('cancel');

  const AdditionChoice(this.api);

  final String api;
}

/// Слова вопроса «добавить к заказу или новый» — одни и те же в шторке и в чате. [fee] — цена ещё одной доставки.
({String title, String text, String? add, String fresh}) additionTexts(BuildContext context, AdditionMode mode, Object number, double? fee) {
  final paid = (fee ?? 0) > 0;
  final v = {'n': number, 'fee': money(fee ?? 0, context.lang.code)};
  final courier = mode == AdditionMode.courier;
  return (
    title: context.t('addition.title.${mode.name}', v),
    text: courier ? context.t(paid ? 'addition.courierText' : 'addition.courierFree', v) : context.t('addition.text'),
    add: courier ? null : context.t('addition.add', v),
    fresh: courier ? context.t('addition.make') : context.t(mode == AdditionMode.assembling && paid ? 'addition.newFee' : 'addition.new', v),
  );
}

/// Прежний заказ не доставлен, а клиент отправляет ещё список или корзину: к нему (доставка одна) или новый.
/// Закрыли шторку — null, всё остаётся на месте.
Future<AdditionChoice?> showAdditionSheet(BuildContext context, OpenOrder order) {
  final texts = additionTexts(context, order.mode, order.number, order.fee);
  return showAppBottomSheet<AdditionChoice>(
    context,
    title: texts.title,
    description: texts.text,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (texts.add != null) ...[
          AppButton(
            key: const ValueKey('addition-add'),
            label: texts.add!,
            icon: LucideIcons.plus,
            size: AppButtonSize.lg,
            expand: true,
            onPressed: () => Navigator.of(ctx).pop(AdditionChoice.add),
          ),
          const SizedBox(height: 10),
        ],
        AppButton(
          key: const ValueKey('addition-new'),
          label: texts.fresh,
          variant: texts.add != null ? AppButtonVariant.outline : AppButtonVariant.primary,
          size: AppButtonSize.lg,
          expand: true,
          onPressed: () => Navigator.of(ctx).pop(AdditionChoice.newOrder),
        ),
        if (texts.add == null) ...[
          const SizedBox(height: 10),
          AppButton(
            label: ctx.t('common.cancel'),
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.lg,
            expand: true,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ],
    ),
  );
}

/// Ответ на вопрос о прежнем заказе: [addTo] — добавить к нему; [newOrder] — клиент выбрал новый; ни того ни другого —
/// спрашивать было не о чем.
typedef AdditionAnswer = ({OpenOrder? addTo, bool newOrder});

const AdditionAnswer noOpenOrder = (addTo: null, newOrder: false);

/// Недоставленный заказ клиента. Узнать не вышло — null: список важнее вопроса.
Future<OpenOrder?> fetchOpenOrder(WidgetRef ref) async {
  if (!ref.read(hasSessionProvider)) return null;
  try {
    return await ref.read(listsRepoProvider).openOrder();
  } catch (_) {
    return null;
  }
}

/// Спросить, куда отправить товары, если прежний заказ не доставлен. null — клиент передумал.
Future<AdditionAnswer?> askOpenOrder(BuildContext context, OpenOrder? order) async {
  if (order == null) return noOpenOrder;
  return switch (await showAdditionSheet(context, order)) {
    AdditionChoice.add => (addTo: order, newOrder: false),
    AdditionChoice.newOrder => (addTo: null, newOrder: true),
    _ => null,
  };
}
