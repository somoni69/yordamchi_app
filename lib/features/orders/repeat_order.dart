import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/i18n/i18n.dart';
import '../../data/repositories/lists_repo.dart';
import '../../router.dart';
import '../../shared/widgets/toast.dart';
import '../home/list_draft.dart';

/// «Повторить»: товары прошлого заказа — в список на главной. Заказа ещё нет: клиент правит строки
/// и сам нажимает «Отправить».
Future<void> openRepeatInList(BuildContext context, WidgetRef ref, String orderId) async {
  try {
    final r = await ref.read(listsRepoProvider).repeatLines(orderId);
    if (!context.mounted) return;
    if (r.text.trim().isEmpty) {
      showToast(context, context.t('note.repeatEmpty'));
    } else {
      ref.read(listDraftProvider.notifier).addRepeat(RepeatOf(id: r.id, number: r.number), r.text);
    }
    context.go(AppRoutes.home);
  } catch (e) {
    if (context.mounted) showToast(context, errorText(e), tone: ToastTone.error);
  }
}
