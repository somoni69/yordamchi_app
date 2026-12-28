import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/widgets.dart';

/// Больше сумма не занимает: длинной подписи итога остаётся место, а сумма ужимается сама.
const double _totalMaxWidth = 170;

/// Чек: «Товары», «Доставка» (скрыта, если только грузовые позиции), «Грузовая доставка»,
/// пунктир, «Итого» (суммы ровно по правому краю, табличные цифры), под ним — пояснения ([ReceiptNote]).
class TotalsBlock extends StatelessWidget {
  const TotalsBlock({
    super.key,
    required this.itemsTotal,
    required this.deliveryFee,
    required this.total,
    this.showDelivery = true,
    this.pickup = false,
    bool needsTruck = false,
    this.truckFee,
    this.truckPendingText,
    this.totalSize = 22,
    this.notes = const [],
  }) : needsTruck = needsTruck && !pickup;

  final double itemsTotal;
  final double deliveryFee;
  final double total;
  final bool showDelivery;

  /// Клиент забрал заказ сам: вместо цены доставки — «Самовывоз», грузовой доставки нет.
  final bool pickup;
  final bool needsTruck;
  final double? truckFee;
  final String? truckPendingText;
  final double totalSize;
  final List<ReceiptNote> notes;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    final displayDelivery = showDelivery && !(needsTruck && deliveryFee == 0);
    // Слова вместо суммы («оператор уточняет») могут не поместиться — переносятся, сумма — никогда.
    Widget row(String label, String value, {Color valueColor = AppColors.ink, bool words = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: AppText.text(size: 15, color: AppColors.ink2)),
          ),
          const SizedBox(width: 12),
          if (words)
            Flexible(child: Text(value, textAlign: TextAlign.end, style: AppText.text(size: 15, color: valueColor)))
          else
            Text(value, style: tabular(AppText.text(size: 15, color: valueColor))),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        row(context.t('order.itemsTotal'), money(itemsTotal, lang)),
        if (displayDelivery) row(context.t('order.delivery'), pickup ? context.t('order.pickup') : money(deliveryFee, lang), words: pickup),
        if (needsTruck)
          row(
            context.t('order.truckDelivery'),
            truckFee == null ? (truckPendingText ?? context.t('order.truckPending')) : money(truckFee, lang),
            valueColor: truckFee == null ? AppColors.amber : AppColors.ink,
            words: truckFee == null,
          ),
        const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: _DashedLine()),
        Row(
          children: [
            // Грузовую доставку ещё не посчитали — итог так и назван.
            Expanded(
              child: Text(context.t(needsTruck && truckFee == null ? 'cart.totalNoTruck' : 'order.total'), style: AppText.cardTitle),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _totalMaxWidth),
              child: Align(
                alignment: Alignment.centerRight,
                widthFactor: 1,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    money(total, lang),
                    key: const ValueKey('totals-total'),
                    style: tabular(AppText.display(size: totalSize, weight: FontWeight.w700)),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 4),
          for (final n in notes) Padding(padding: const EdgeInsets.only(top: 8), child: n),
        ],
      ],
    );
  }
}

/// Строка-пояснение под чеком: объёмная иконка + короткий текст.
class ReceiptNote extends StatelessWidget {
  const ReceiptNote({super.key, required this.icon, required this.text, this.color = AppColors.ink3});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: BrandIcon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: AppText.text(size: 13.5, color: color, height: 1.4)),
        ),
      ],
    );
  }
}

/// Пунктир «как на кассовом чеке».
class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 1,
    width: double.infinity,
    child: CustomPaint(painter: _DashPainter()),
  );
}

class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.lineStrong
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0.5), Offset((x + 4).clamp(0, size.width), 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Текст списка клиента (печатный шрифт Inter) на бумажной подложке.
class ListTextNote extends StatelessWidget {
  const ListTextNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: SelectableText(text, style: AppText.text(size: 16, height: 1.5, color: AppColors.ink)),
    );
  }
}

/// Миниатюры фото списка 80×80 (радиус 12); тап — полноэкранный просмотр с зумом.
class PhotoStrip extends StatelessWidget {
  const PhotoStrip({super.key, required this.urls, this.size = 80});

  final List<String> urls;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < urls.length; i++)
          Semantics(
            button: true,
            label: context.t('note.photoAlt', {'n': i + 1}),
            child: GestureDetector(
              onTap: () => showPhotoViewer(context, urls, initial: i),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadii.thumb),
                  border: Border.all(color: AppColors.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: NetImage(url: urls[i], width: size, height: size),
              ),
            ),
          ),
      ],
    );
  }
}

/// Полноэкранный просмотр фото (листание + InteractiveViewer).
Future<void> showPhotoViewer(BuildContext context, List<String> urls, {int initial = 0}) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: AppMotion.normal,
      reverseTransitionDuration: AppMotion.fast,
      pageBuilder: (_, _, _) => _PhotoViewer(urls: urls, initial: initial),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.urls, required this.initial});

  final List<String> urls;
  final int initial;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final PageController _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: Colors.black,
        child: Stack(
          children: [
            PageView.builder(
              controller: _pages,
              itemCount: widget.urls.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: NetImage(url: widget.urls[i], fit: BoxFit.contain, background: Colors.black),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    if (widget.urls.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          context.t('app.flow.order.photoOf', {'n': _index + 1, 'total': widget.urls.length}),
                          style: AppText.text(size: 14, weight: FontWeight.w500, color: Colors.white),
                        ),
                      ),
                    const Spacer(),
                    Material(
                      color: Colors.white.withValues(alpha: 0.14),
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: context.t('common.close'),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(LucideIcons.x, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// До 3 перекрывающихся кружков-превью товаров заказа (или значок записки).
class OrderPreviewCircles extends StatelessWidget {
  const OrderPreviewCircles({super.key, required this.urls, this.size = 44});

  final List<String> urls;
  final double size;

  @override
  Widget build(BuildContext context) {
    final shown = urls.take(3).toList();
    if (shown.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: AppColors.surface2, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Icon3D(Art.note, size: size * 0.72),
      );
    }
    final overlap = size * 0.3;
    return SizedBox(
      width: size + (shown.length - 1) * (size - overlap),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * (size - overlap),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surface2,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.all(4),
                child: NetImage(url: shown[i], fit: BoxFit.contain, background: AppColors.surface2, placeholderIconSize: 16),
              ),
            ),
        ],
      ),
    );
  }
}

/// Лаписный баннер ожидания: срок ответа, что происходит и «Написать в чат», если оператор задерживается.
class WaitingBanner extends StatelessWidget {
  const WaitingBanner({super.key, required this.title, required this.text, this.titleKey, this.spinner = true, this.onWriteChat});

  final String title;
  final String text;

  /// Крутилка (заказ подбирают прямо сейчас) или спокойные часы (заявка ждёт звонка).
  final bool spinner;
  final Key? titleKey;
  final VoidCallback? onWriteChat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.lapis, borderRadius: BorderRadius.circular(AppRadii.card)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (spinner)
            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
          else
            const BrandIcon(LucideIcons.clock, size: 24, color: Colors.white),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty) ...[
                  Text(title, key: titleKey, style: AppText.cardTitle.copyWith(color: Colors.white)),
                  const SizedBox(height: 4),
                ],
                Text(text, style: AppText.text(size: 15, color: Colors.white.withValues(alpha: 0.9), height: 1.4)),
                if (onWriteChat != null) ...[
                  const SizedBox(height: 12),
                  AppButton(
                    key: const ValueKey('order-write-chat'),
                    label: context.t('order.writeChat'),
                    icon: LucideIcons.messagesSquare,
                    variant: AppButtonVariant.outline,
                    size: AppButtonSize.md,
                    onPressed: onWriteChat,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Заказ или заявка отменены: спокойный блок без красного крестика. [reason] — только если отменил не сам клиент.
class CancelledBox extends StatelessWidget {
  const CancelledBox({super.key, required this.title, this.reason, this.action});

  final String title;
  final String? reason;

  /// Кнопка под текстом: «Оставить новую заявку».
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final why = (reason ?? '').trim();
    return Container(
      key: const ValueKey('cancelled-box'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.cardTitle),
          if (why.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(context.t('order.cancelReason', {'v': why}), style: AppText.text(size: 14.5, color: AppColors.ink2, height: 1.4)),
          ],
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

/// Карточка-контейнер секции с заголовком (без вложенных карточек).
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, required this.child, this.padding = const EdgeInsets.all(16)});

  final String? title;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[Text(title!, style: AppText.sectionTitle), const SizedBox(height: 10)],
          child,
        ],
      ),
    );
  }
}
