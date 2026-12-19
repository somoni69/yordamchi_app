import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';
import '../../data/models/product.dart';
import '../../data/repositories/catalog_repo.dart';
import '../../shared/widgets/widgets.dart';

/// Выбор товара в подборку («Заменить» / «Добавить»): варианты Автоподбора + поиск по каталогу.
/// Возвращает id выбранного товара (или null).
Future<String?> showProductChooser(BuildContext context, {required String title, OrderItem? item}) {
  final line = item?.sourceLine;
  return showAppBottomSheet<String>(
    context,
    title: title,
    description: line != null && line.isNotEmpty ? context.t('selection.fromYourList', {'line': line}) : null,
    builder: (_) => ProductChooser(alternatives: item?.alternatives ?? const []),
  );
}

/// Содержимое шторки выбора: поле поиска; <2 символов — `alternatives`, иначе GET /catalog/suggest (debounce 300 мс).
class ProductChooser extends ConsumerStatefulWidget {
  const ProductChooser({super.key, this.alternatives = const [], this.onPick});

  final List<ProductLite> alternatives;

  /// По умолчанию — закрыть шторку с id товара.
  final ValueChanged<String>? onPick;

  @override
  ConsumerState<ProductChooser> createState() => _ProductChooserState();
}

class _ProductChooserState extends ConsumerState<ProductChooser> {
  static const _debounce = Duration(milliseconds: 300);

  final _q = TextEditingController();
  Timer? _timer;
  List<ProductLite> _found = const [];
  bool _searching = false;
  int _seq = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _q.dispose();
    super.dispose();
  }

  String get _query => _q.text.trim();

  void _onChanged(String _) {
    _timer?.cancel();
    final q = _query;
    if (q.length < 2) {
      _seq++;
      setState(() {
        _found = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _timer = Timer(_debounce, () => _search(q));
  }

  Future<void> _search(String q) async {
    final seq = ++_seq;
    try {
      final res = await ref.read(catalogRepoProvider).suggest(q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _found = res;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _found = const [];
        _searching = false;
      });
    }
  }

  void _pick(ProductLite p) {
    if (widget.onPick != null) {
      widget.onPick!(p.id);
    } else {
      Navigator.of(context).pop(p.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final searchMode = _query.length >= 2;
    final list = searchMode ? _found : widget.alternatives;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _q,
          onChanged: _onChanged,
          textInputAction: TextInputAction.search,
          style: AppText.input,
          decoration: InputDecoration(
            hintText: context.t('selection.searchProduct'),
            prefixIcon: const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
            suffixIcon: _q.text.isEmpty
                ? null
                : IconButton(
                    tooltip: context.t('search.clear'),
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () {
                      _q.clear();
                      _onChanged('');
                    },
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              borderSide: const BorderSide(color: AppColors.lineStrong),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              borderSide: const BorderSide(color: AppColors.lineStrong),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              borderSide: const BorderSide(color: AppColors.lapis, width: 1.5),
            ),
          ),
        ),
        if (!searchMode && widget.alternatives.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            context.t('selection.suggested'),
            style: AppText.text(size: 13.5, weight: FontWeight.w500, color: AppColors.ink3),
          ),
        ],
        const SizedBox(height: 6),
        if (_searching && list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(
              children: [
                const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                const SizedBox(height: 10),
                Text(context.t('app.flow.selection.searching'), style: AppText.hint),
              ],
            ),
          )
        else if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              searchMode ? context.t('selection.nothingFound') : context.t('selection.typeToSearch'),
              textAlign: TextAlign.center,
              style: AppText.text(size: 14.5, color: AppColors.ink3),
            ),
          )
        else
          for (final p in list) _ChooserRow(product: p, onTap: p.inStock ? () => _pick(p) : null),
      ],
    );
  }
}

class _ChooserRow extends StatelessWidget {
  const _ChooserRow({required this.product, this.onTap});

  final ProductLite product;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final lang = context.lang.code;
    final radius = BorderRadius.circular(16);
    return Opacity(
      opacity: p.inStock ? 1 : 0.5,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(14)),
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.all(4),
                child: NetImage(url: p.thumb, fit: BoxFit.contain, background: AppColors.surface2, placeholderIconSize: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(size: 15, weight: FontWeight.w500, height: 1.3),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '${money(p.price, lang)} / ${unitLabel(p.unit, lang)}'),
                          if (p.oldPrice != null && p.oldPrice! > p.price) ...[
                            const TextSpan(text: '  '),
                            TextSpan(text: money(p.oldPrice, lang), style: AppText.oldPrice),
                          ],
                          if (!p.inStock) TextSpan(text: ' · ${context.t('product.outOfStock')}'),
                        ],
                      ),
                      style: tabular(AppText.text(size: 13.5, color: AppColors.ink3)),
                    ),
                  ],
                ),
              ),
              if (p.inStock) ...[const SizedBox(width: 8), const Icon(LucideIcons.plus, size: 20, color: AppColors.lapis)],
            ],
          ),
        ),
      ),
    );
  }
}
