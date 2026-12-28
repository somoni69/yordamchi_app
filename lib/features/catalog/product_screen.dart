import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../cart/cart_controller.dart';
import 'catalog_widgets.dart';

/// Карточка товара /product/:slug: галерея, цена, наличие, описание, похожие, липкая панель «В корзину».
class ProductScreen extends ConsumerWidget {
  const ProductScreen({super.key, required this.slug});

  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(productProvider(slug));
    final p = value.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(p?.category?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: const [CartActionButton()],
      ),
      body: AsyncValueView<Product>(
        value: value,
        onRetry: () => ref.invalidate(productProvider(slug)),
        error: (e) => Center(
          child: e is ApiException && e.isNotFound
              ? EmptyState(
                  icon: LucideIcons.packageX,
                  title: context.t('app.shop.productNotFound'),
                  text: context.t('app.shop.productNotFoundText'),
                  actions: [AppButton(label: context.t('cart.toCatalog'), onPressed: () => context.go(AppRoutes.catalog))],
                )
              : ErrorView(error: e, onRetry: () => ref.invalidate(productProvider(slug))),
        ),
        data: (p) => _ProductBody(product: p, onRefresh: () => ref.refresh(productProvider(slug).future)),
      ),
      bottomNavigationBar: p == null ? null : _AddBar(product: p),
    );
  }
}

class _ProductBody extends ConsumerWidget {
  const _ProductBody({required this.product, required this.onRefresh});

  final Product product;
  final Future<Object?> Function() onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    final lang = context.lang.code;
    final unit = unitLabel(p.unit, lang);
    final fee = ref.watch(publicSettingsProvider).value?.deliveryFee;
    final desc = p.description?.trim() ?? '';

    final crumbs = <(String, VoidCallback)>[
      (context.t('catalog.title'), () => context.go(AppRoutes.catalog)),
      for (final b in p.breadcrumbs) (b.name, () => context.push(AppRoutes.category(b.slug))),
    ];

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.lapis,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _Gallery(product: p),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (crumbs.length > 1)
                  Semantics(
                    container: true,
                    label: context.t('catalog.breadcrumbs'),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (var i = 0; i < crumbs.length; i++) ...[
                          if (i > 0)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 2),
                              child: Icon(LucideIcons.chevronRight, size: 14, color: AppColors.ink3),
                            ),
                          InkWell(
                            onTap: crumbs[i].$2,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                              child: Text(crumbs[i].$1, style: AppText.text(size: 13.5, color: AppColors.ink3)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                Text(keepUnits(p.name), style: AppText.pageTitle),
                const SizedBox(height: 10),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 6,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: money(p.price, lang),
                            style: tabular(AppText.display(size: 30, weight: FontWeight.w700, height: 1.1)),
                          ),
                          TextSpan(
                            text: ' / $unit',
                            style: AppText.text(size: 16, color: AppColors.ink3),
                          ),
                        ],
                      ),
                    ),
                    if (p.hasDiscount) Text(money(p.oldPrice, lang), style: AppText.oldPrice.copyWith(fontSize: 16)),
                    if ((p.discountPercent ?? 0) > 0) AppBadge(label: '−${p.discountPercent}%', tone: BadgeTone.apricot),
                  ],
                ),
                if ((p.brand ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${context.t('product.brand')}: ${p.brand!.trim()}',
                    style: AppText.text(size: 14.5, weight: FontWeight.w500, color: AppColors.ink2),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    p.inStock
                        ? AppBadge(label: context.t('product.inStock'), tone: BadgeTone.leaf, icon: LucideIcons.check)
                        : AppBadge(label: context.t('product.outOfStock'), tone: BadgeTone.pomegranate),
                    if (p.isWeighted) AppBadge(label: context.t('product.weighted'), tone: BadgeTone.amber, icon: LucideIcons.scale),
                  ],
                ),
                if (!p.inStock) ...[
                  const SizedBox(height: 14),
                  InfoBox(text: context.t('product.outOfStockLong'), bg: AppColors.surface2, fg: AppColors.ink2, icon: LucideIcons.info),
                ],
                if (p.isWeighted) ...[
                  const SizedBox(height: 14),
                  Text(context.t('product.weightedHint'), style: AppText.text(size: 14.5, color: AppColors.ink2, height: 1.5)),
                ],
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(context.t('app.shop.description'), style: AppText.sectionTitle),
                  const SizedBox(height: 6),
                  Text(desc, style: AppText.text(size: 15.5, color: AppColors.ink2, height: 1.55)),
                ],
                const SizedBox(height: 20),
                if (p.isTruckDelivery)
                  InfoBox.amber(icon: LucideIcons.truck, text: context.t('product.truckNote'))
                else
                  AppCard(
                    onTap: () => context.push(AppRoutes.info('delivery')),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon3D(Art.truck, size: 32),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: context.t('product.deliveryNote', {'fee': fee == null ? '' : money(fee, lang)})),
                                const TextSpan(text: ' '),
                                TextSpan(
                                  text: context.t('product.deliveryMore'),
                                  style: const TextStyle(color: AppColors.lapis, fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                            style: AppText.text(size: 14.5, color: AppColors.ink2, height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (p.similar.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
              child: Text(context.t('product.similar'), style: AppText.sectionTitle),
            ),
            _SimilarList(products: p.similar),
          ],
        ],
      ),
    );
  }
}

/// Похожие товары — горизонтальная лента карточек.
class _SimilarList extends StatelessWidget {
  const _SimilarList({required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    const width = 160.0;
    return SizedBox(
      height: productCardExtent(context, width),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: products.length,
        separatorBuilder: (_, _) => const SizedBox(width: kGridGap),
        itemBuilder: (_, i) => SizedBox(
          width: width,
          child: CartProductCard(product: products[i]),
        ),
      ),
    );
  }
}

List<String> _imageUrls(Product p) {
  final urls = [
    for (final i in p.images)
      if (i.url.isNotEmpty) i.url,
  ];
  if (urls.isEmpty && (p.image ?? p.thumb) != null) urls.add((p.image ?? p.thumb)!);
  return urls;
}

/// Галерея: PageView + точки, тап — полноэкранный просмотр с зумом.
class _Gallery extends StatefulWidget {
  const _Gallery({required this.product});

  final Product product;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final urls = _imageUrls(p);
    final discount = p.discountPercent ?? 0;

    // Не выше 35% экрана: название и цена видны без прокрутки.
    final maxHeight = MediaQuery.sizeOf(context).height * 0.35;
    return LayoutBuilder(
      builder: (context, box) => SizedBox(
        height: math.min(box.maxWidth, maxHeight),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: const RadialGradient(colors: [Color(0xFFFFFFFF), AppColors.surface2], radius: 0.9),
              border: Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(28),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (urls.isEmpty)
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.imageOff, size: 48, color: AppColors.ink3),
                        const SizedBox(height: 8),
                        Text(context.t('product.noPhoto'), style: AppText.hint),
                      ],
                    ),
                  )
                else
                  PageView.builder(
                    controller: _page,
                    itemCount: urls.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) => Semantics(
                      image: true,
                      button: true,
                      label: '${p.name} — ${context.t('app.shop.photoOf', {'n': i + 1, 'total': urls.length})}',
                      child: GestureDetector(
                        onTap: () => _openFullscreen(context, urls, i, p.name),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: NetImage(url: urls[i], fit: BoxFit.contain, background: Colors.transparent, placeholderIconSize: 40),
                        ),
                      ),
                    ),
                  ),
                if (discount > 0)
                  Positioned(
                    top: 14,
                    left: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.apricot, borderRadius: BorderRadius.circular(AppRadii.pill)),
                      child: Text('−$discount%', style: tabular(AppText.text(size: 15, weight: FontWeight.w700))),
                    ),
                  ),
                if (urls.length > 1)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 12,
                    child: ExcludeSemantics(
                      child: _Dots(count: urls.length, index: _index),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openFullscreen(BuildContext context, List<String> urls, int initial, String name) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: false,
        pageBuilder: (_, _, _) => _FullscreenGallery(urls: urls, initial: initial, title: name),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: AppMotion.normal,
            curve: AppMotion.curve,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == index ? 18 : 6,
            height: 6,
            decoration: BoxDecoration(color: i == index ? AppColors.lapis : AppColors.lineStrong, borderRadius: BorderRadius.circular(3)),
          ),
      ],
    );
  }
}

/// Полноэкранный просмотр фото с зумом (InteractiveViewer) и листанием.
class _FullscreenGallery extends StatefulWidget {
  const _FullscreenGallery({required this.urls, required this.initial, required this.title});

  final List<String> urls;
  final int initial;
  final String title;

  @override
  State<_FullscreenGallery> createState() => _FullscreenGalleryState();
}

class _FullscreenGalleryState extends State<_FullscreenGallery> {
  late final _page = PageController(initialPage: widget.initial);
  late int _index = widget.initial;
  bool _zoomed = false;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Material(
      color: AppColors.surface,
      child: Semantics(
        label: widget.title,
        child: Stack(
          children: [
            PageView.builder(
              controller: _page,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
              itemCount: widget.urls.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => _ZoomableImage(
                url: widget.urls[i],
                onZoomChanged: (z) {
                  if (z != _zoomed) setState(() => _zoomed = z);
                },
              ),
            ),
            Positioned(
              top: top + 8,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  AppIconButton(
                    icon: LucideIcons.x,
                    tooltip: context.t('common.close'),
                    variant: AppButtonVariant.secondary,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  if (widget.urls.length > 1)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(AppRadii.pill)),
                      child: Text(
                        '${_index + 1} / ${widget.urls.length}',
                        style: tabular(AppText.text(size: 13.5, weight: FontWeight.w600, color: AppColors.ink2)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({required this.url, required this.onZoomChanged});

  final String url;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final _transform = TransformationController();
  TapDownDetails? _doubleTap;

  @override
  void initState() {
    super.initState();
    _transform.addListener(() => widget.onZoomChanged(_transform.value.getMaxScaleOnAxis() > 1.01));
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _onDoubleTap() {
    if (_transform.value.getMaxScaleOnAxis() > 1.01) {
      _transform.value = Matrix4.identity();
    } else {
      final pos = _doubleTap?.localPosition ?? Offset.zero;
      const s = 2.5;
      _transform.value = Matrix4.identity()
        ..translateByDouble(-pos.dx * (s - 1), -pos.dy * (s - 1), 0, 1)
        ..scaleByDouble(s, s, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _doubleTap = d,
      onDoubleTap: _onDoubleTap,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: 5,
        child: Center(
          child: NetImage(url: widget.url, fit: BoxFit.contain, background: Colors.transparent, placeholderIconSize: 48),
        ),
      ),
    );
  }
}

/// Липкая нижняя панель: степпер + «В корзину» / «В корзине».
class _AddBar extends ConsumerStatefulWidget {
  const _AddBar({required this.product});

  final Product product;

  @override
  ConsumerState<_AddBar> createState() => _AddBarState();
}

class _AddBarState extends ConsumerState<_AddBar> {
  late double _qty = widget.product.minQty;

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final lang = context.lang.code;
    final unit = unitLabel(p.unit, lang);
    final inCart = ref.watch(cartQtyProvider(p.id));
    final cart = ref.read(cartProvider.notifier);

    Widget content;
    if (!p.inStock) {
      content = AppButton(
        label: context.t('catalog.sendList'),
        icon: LucideIcons.notebookPen,
        variant: AppButtonVariant.outline,
        size: AppButtonSize.lg,
        expand: true,
        // товар уже в поле списка — печатать его второй раз не нужно
        onPressed: () => context.go(AppRoutes.blankAdd(p.name)),
      );
    } else if (inCart > 0) {
      content = _BarRow(
        stepper: (expand) => QuantityStepper(
          value: inCart,
          step: p.step,
          min: p.minQty,
          suffix: unit,
          expand: expand,
          onChanged: (v) => cart.setQty(p.id, v),
          onRemove: () => cart.remove(p.id),
        ),
        button: (icon) => AppButton(
          label: context.t('product.inCart'),
          icon: icon ? LucideIcons.check : null,
          variant: AppButtonVariant.soft,
          expand: true,
          onPressed: () => context.go(AppRoutes.cart),
        ),
      );
    } else {
      content = _BarRow(
        stepper: (expand) => QuantityStepper(
          value: _qty,
          step: p.step,
          min: p.minQty,
          suffix: unit,
          expand: expand,
          onChanged: (v) => setState(() => _qty = v),
        ),
        button: (icon) => AppButton(
          label: context.t('product.toCart'),
          icon: icon ? LucideIcons.shoppingBasket : null,
          expand: true,
          onPressed: () {
            cart.add(p, _qty);
            showToast(context, context.t('app.shop.added'), tone: ToastTone.success);
          },
        ),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: content),
      ),
    );
  }
}

/// Счётчик и кнопка рядом. На узком экране (320) кнопка без значка — надпись видна целиком;
/// совсем узко (280) или крупный шрифт — друг под другом.
class _BarRow extends StatelessWidget {
  const _BarRow({required this.stepper, required this.button});

  final Widget Function(bool expand) stepper;
  final Widget Function(bool icon) button;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 270 * scale) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [stepper(true), const SizedBox(height: 8), button(true)],
          );
        }
        return Row(children: [stepper(false), const SizedBox(width: 10), Expanded(child: button(box.maxWidth >= 320 * scale))]);
      },
    );
  }
}
