import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/realtime/realtime.dart';
import '../../data/models/chat.dart';
import '../../data/models/order.dart';
import '../../data/repositories/lists_repo.dart';
import '../orders/extra_card.dart';

/// «Новая сумма» после дописанных товаров: пока на неё не ответили — карточка с кнопками, потом — обычное сообщение.
class ExtraMessage extends ConsumerStatefulWidget {
  const ExtraMessage({super.key, required this.meta, required this.fallback});

  final ChatMeta meta;
  final Widget fallback;

  @override
  ConsumerState<ExtraMessage> createState() => _ExtraMessageState();
}

class _ExtraMessageState extends ConsumerState<ExtraMessage> {
  OrderView? _order;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    try {
      final d = await ref.read(listsRepoProvider).selection(widget.meta.token!);
      if (mounted && seq == _seq) setState(() => _order = d);
    } catch (_) {
      // не загрузилось — останется текст сообщения
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(orderChangedStreamProvider, (_, next) {
      if (next.value?.id == (_order?.id ?? widget.meta.orderId)) _load();
    });
    ref.listen<int>(reconnectProvider, (_, _) => _load());
    final o = _order;
    final extra = o?.extra;
    if (o == null || extra == null || !extra.sent || extra.sentAt == null || extra.sentAt != widget.meta.sentAt) return widget.fallback;
    return ExtraCard(
      order: o,
      onChanged: (d) {
        _seq++;
        setState(() => _order = d);
      },
    );
  }
}
