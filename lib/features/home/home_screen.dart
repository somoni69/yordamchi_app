import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/api/session.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/order.dart';
import '../../data/models/product.dart';
import '../../data/models/section.dart';
import '../../data/models/settings.dart';
import '../../data/repositories/catalog_repo.dart';
import '../../data/repositories/settings_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import '../cart/cart_controller.dart';
import '../orders/delivery_time.dart';
import '../orders/orders_providers.dart';
import '../orders/repeat_order.dart';
import '../profile/profile_widgets.dart';
import 'list_draft.dart';
import 'list_note.dart';

/// Главная: заказ в работе, поле «Что вам привезти?», «Повторить прошлый заказ»; новому посетителю — «Как это работает».
/// Ниже витрина: поиск, разделы, категории, акции, популярное, баннер, новинки.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.initialAdd});

  /// Слово, перенесённое из пустого поиска (`/?add=…`).
  final String? initialAdd;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(bannersProvider);
    ref.invalidate(sectionsProvider);
    ref.invalidate(promotionsProvider);
    ref.invalidate(newProductsProvider);
    ref.invalidate(popularProductsProvider);
    ref.invalidate(categoriesProvider);
    ref.invalidate(publicSettingsProvider);
    ref.invalidate(myOrdersProvider);
    try {
      await ref.read(promotionsProvider.future);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    // «Повторить»: товары легли в поле списка — показываем его.
    ref.listen<RepeatOf?>(listDraftProvider.select((d) => d.repeatOf), (_, next) {
      if (next != null && _scroll.hasClients) _scroll.jumpTo(0);
    });
    final settings = ref.watch(publicSettingsProvider).value;
    final known = ref.watch(sessionProvider.select((p) => p?.onboarded ?? false));
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: AppSpacing.page,
        title: const Row(
          children: [
            LogoMark(size: 36),
            SizedBox(width: 10),
            Flexible(
              child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Wordmark()),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.lapis,
        onRefresh: _refresh,
        child: ListView(
          controller: _scroll,
          padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            const _CurrentOrderCard(),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 0),
              child: _Hero(settings: settings, initialAdd: widget.initialAdd, known: known),
            ),
            const _RepeatLastCard(),
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 0),
              child: known ? _TrustRow(deliveryFee: settings?.deliveryFee) : _HowItWorksCard(deliveryFee: settings?.deliveryFee),
            ),
            const SizedBox(height: 18),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: _CatalogSearchField(),
            ),
            const _SectionsSection(),
            const _CategoriesSection(),
            const _PromotionsSection(),
            const _PopularProductsSection(),
            const SizedBox(height: 16),
            _BannersSection(intervalSec: settings?.bannerIntervalSec ?? 5),
            const _NewProductsSection(),
          ],
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.settings, required this.known, this.initialAdd});

  final PublicSettings? settings;

  /// Постоянный клиент (есть имя, телефон и адрес). Новому посетителю комментарий не показываем, чтобы не отвлекать.
  final bool known;
  final String? initialAdd;

  @override
  Widget build(BuildContext context) {
    final work = settings?.work;
    final offHours = work != null && !work.isOpen;
    String when = '';
    if (offHours) {
      when = context.t('chat.opens.${work.opensDay ?? 'later'}', {'time': work.opensAt ?? ''}).trim();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.t('start.title'), style: AppText.pageTitle),
        if (offHours) ...[
          const SizedBox(height: 14),
          InfoBox.amber(icon: LucideIcons.moon, text: context.t('app.flow.home.offHours', {'when': when})),
        ],
        const SizedBox(height: 10),
        ListNote(
          sendViaChat: true,
          initialAdd: initialAdd,
          submitLabel: context.t('start.send'),
          showCommentButton: known,
        ),
      ],
    );
  }
}

class _TrustRow extends StatelessWidget {
  const _TrustRow({this.deliveryFee});

  final double? deliveryFee;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Art.cash, context.t('hero.trustPay')),
      (
        Art.truck,
        deliveryFee != null
            ? context.t('hero.trustDelivery', {'fee': money(deliveryFee, context.lang.code)})
            : context.t('hero.trustDeliveryNoFee'),
      ),
      (Art.shieldCheck, context.t('hero.trustCheck')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (icon, text) in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon3D(icon, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(text, style: AppText.text(size: 14.5, weight: FontWeight.w500)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Поле-ссылка «Найти продукты» → каталог.
class _CatalogSearchField extends StatelessWidget {
  const _CatalogSearchField();

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.pill);
    return Semantics(
      button: true,
      label: context.t('app.flow.home.searchHint'),
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.lineStrong),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: () => context.go(AppRoutes.catalog),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: 16),
                const Icon(LucideIcons.search, size: 18, color: AppColors.ink3),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.t('search.placeholder'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.text(size: 15, color: AppColors.ink3),
                  ),
                ),
                const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Карточка заказа, который сейчас в работе: номер, сумма и что с ним. Нет такого заказа — ничего.
class _CurrentOrderCard extends ConsumerWidget {
  const _CurrentOrderCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = activeOrdersByUrgency(ref.watch(myOrdersProvider).value ?? const []);
    if (active.isEmpty) return const SizedBox.shrink();
    final o = active.first;
    final check = o.waitsClient;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 12, AppSpacing.page, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: context.t('start.current'),
            child: _HomeActionCard(
              key: const ValueKey('home-current-order'),
              art: o.status == OrderStatus.withCourier ? Art.bike : Art.receipt,
              color: check ? AppColors.apricot : null,
              caption: [
                context.t('order.title', {'n': o.number}),
                if (o.total > 0) money(o.total, context.lang.code),
              ].join(' · '),
              title: context.t(o.extraSent ? 'extra.status' : (check ? 'order.selectionReady' : o.status.i18nKey)),
              footer: DeliveryTimeView(plan: o.delivery, style: DeliveryTimeStyle.small, padding: const EdgeInsets.only(top: 2)),
              onTap: () => context.go(AppRoutes.order(o.id)),
            ),
          ),
          if (active.length > 1)
            AppButton(
              label: context.t('start.moreOrders', {'count': active.length - 1}),
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.sm,
              onPressed: () => context.go(AppRoutes.orders),
            ),
        ],
      ),
    );
  }
}

/// «Повторить прошлый заказ»: последний доставленный. Нажатие ничего не заказывает — товары ложатся в поле списка.
class _RepeatLastCard extends ConsumerStatefulWidget {
  const _RepeatLastCard();

  @override
  ConsumerState<_RepeatLastCard> createState() => _RepeatLastCardState();
}

class _RepeatLastCardState extends ConsumerState<_RepeatLastCard> {
  bool _repeating = false;

  Future<void> _repeat(OrderListItem o) async {
    if (_repeating) return;
    setState(() => _repeating = true);
    await openRepeatInList(context, ref, o.id);
    if (mounted) setState(() => _repeating = false);
  }

  @override
  Widget build(BuildContext context) {
    final o = repeatableOrder(ref.watch(myOrdersProvider).value ?? const []);
    if (o == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 12, AppSpacing.page, 0),
      child: _HomeActionCard(
        key: const ValueKey('home-repeat-last'),
        art: Art.refresh,
        title: context.t('app.account.chat.repeatLast'),
        subtitle: o.title.isEmpty && o.voice ? context.t('order.voiceList') : o.title,
        loading: _repeating,
        onTap: () => _repeat(o),
      ),
    );
  }
}

/// Строка-карточка главной: 3D-иконка, подпись, крупный текст, шеврон.
class _HomeActionCard extends StatelessWidget {
  const _HomeActionCard({
    super.key,
    required this.art,
    required this.title,
    required this.onTap,
    this.caption,
    this.subtitle,
    this.footer,
    this.color,
    this.loading = false,
  });

  final String art;
  final String title;
  final String? caption;
  final String? subtitle;
  final Widget? footer;
  final Color? color;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: loading ? null : onTap,
      child: Row(
        children: [
          Icon3D(art, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (caption != null) ...[
                  Text(caption!, style: tabular(AppText.text(size: 13.5, color: color == null ? AppColors.ink2 : AppColors.ink))),
                  const SizedBox(height: 2),
                ],
                Text(title, style: AppText.cardTitle),
                if ((subtitle ?? '').isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.hint),
                ],
                ?footer,
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (loading)
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
          else
            Icon(LucideIcons.chevronRight, size: 20, color: color == null ? AppColors.ink3 : AppColors.ink),
        ],
      ),
    );
  }
}

Color _parseBannerBg(String raw) {
  final hex = raw.trim().replaceFirst('#', '');
  if (hex.length == 6) {
    final v = int.tryParse('FF$hex', radix: 16);
    if (v != null) return Color(v);
  }
  return AppColors.surface2;
}

/// Переход по ссылке баннера: внутренний путь приложения или внешний https.
void openBannerLink(BuildContext context, String? rawLink) {
  final link = (rawLink ?? '').trim();
  if (link.isEmpty) return;
  if (link.startsWith('https://') || link.startsWith('http://')) {
    StoreLinks.open(context, Uri.tryParse(link));
    return;
  }
  final normalized = link.startsWith('/') ? link : '/$link';
  final uri = Uri.tryParse(normalized);
  if (uri == null) return;
  final path = uri.path;
  if (path == AppRoutes.promo) {
    context.push(AppRoutes.promo);
  } else if (path.startsWith('/section/') || path.startsWith('/info/') || path.startsWith('/product/') || path.startsWith('/s/') || path.startsWith('/requests/')) {
    context.push(normalized);
  } else if (path == AppRoutes.catalog || path.startsWith('/catalog/')) {
    context.go(normalized);
  } else if (path == AppRoutes.home || path == AppRoutes.blank || path == AppRoutes.cart || path == AppRoutes.orders || path == AppRoutes.requests || path == AppRoutes.profile) {
    context.go(normalized);
  }
}

/// Рекламный баннер вверху главной: 3:2 (`imageMobileUrl ?? imageUrl`), автопрокрутка по кругу,
/// свайп, точки-индикаторы. Один баннер — без прокрутки и точек; нет баннеров — скрыт.
class _BannersSection extends ConsumerStatefulWidget {
  const _BannersSection({this.intervalSec = 5});

  final int intervalSec;

  @override
  ConsumerState<_BannersSection> createState() => _BannersSectionState();
}

class _BannersSectionState extends ConsumerState<_BannersSection> {
  final _page = PageController();
  Timer? _timer;
  int _index = 0;
  int _count = 0;
  bool _dragging = false;

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  void _syncTimer(int count, bool disableAnimations) {
    final sec = widget.intervalSec.clamp(2, 30);
    if (count <= 1 || disableAnimations || _dragging) {
      _timer?.cancel();
      _timer = null;
      _count = count;
      return;
    }
    if (_timer != null && _count == count) return;
    _count = count;
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: sec), (_) {
      if (!mounted || !_page.hasClients || _dragging || _count <= 1) return;
      final next = (_index + 1) % _count;
      _page.animateToPage(next, duration: AppMotion.slow, curve: AppMotion.curve);
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(bannersProvider).value ?? const <BannerItem>[];
    final banners = [
      for (final b in all)
        if ((b.displayImage ?? '').isNotEmpty || b.hasOverlayText) b,
    ];
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    _syncTimer(banners.length, disableAnimations);
    if (banners.isEmpty) return const SizedBox.shrink();
    final active = _index < banners.length ? _index : 0;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (banners.length == 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AspectRatio(
                aspectRatio: 3 / 2,
                child: _BannerCard(banner: banners.first),
              ),
            )
          else
            NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollStartNotification && n.dragDetails != null) {
                  _dragging = true;
                  _timer?.cancel();
                  _timer = null;
                } else if (n is ScrollEndNotification && _dragging) {
                  _dragging = false;
                  _syncTimer(banners.length, disableAnimations);
                }
                return false;
              },
              child: AspectRatio(
                aspectRatio: 3 / 2,
                child: PageView.builder(
                  controller: _page,
                  itemCount: banners.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
                    child: _BannerCard(banner: banners[i], index: i, total: banners.length),
                  ),
                ),
              ),
            ),
          if (banners.length > 1) ...[
            const SizedBox(height: 10),
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < banners.length; i++)
                    AnimatedContainer(
                      duration: AppMotion.normal,
                      curve: AppMotion.curve,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == active ? 18 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == active ? AppColors.lapis : AppColors.lineStrong,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({required this.banner, this.index, this.total});

  final BannerItem banner;
  final int? index;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final bg = _parseBannerBg(banner.bg);
    final img = banner.displayImage;
    final hasImg = (img ?? '').isNotEmpty;
    final overlay = banner.hasOverlayText;
    final dark = bg.computeLuminance() < 0.45;
    final titleColor = dark ? Colors.white : AppColors.ink;
    final subColor = dark ? Colors.white.withValues(alpha: 0.86) : AppColors.ink2;
    final hasLink = (banner.link ?? '').trim().isNotEmpty;
    final radius = BorderRadius.circular(AppRadii.card);
    final label = banner.semanticLabel.isNotEmpty
        ? banner.semanticLabel
        : (index != null && total != null ? context.t('banner.slide', {'n': index! + 1, 'total': total}) : context.t('home.banners'));
    return Semantics(
      button: hasLink,
      image: hasImg,
      label: label,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: hasLink ? () => openBannerLink(context, banner.link) : null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImg) NetImage(url: img, fit: BoxFit.cover, background: Colors.transparent, placeholderIconSize: 28),
              if (overlay) ...[
                if (hasImg)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [bg, bg.withValues(alpha: 0.92), bg.withValues(alpha: 0)],
                          stops: const [0, 0.46, 0.85],
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: hasImg ? 0.66 : 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          banner.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.sectionTitle.copyWith(color: titleColor),
                        ),
                        if ((banner.subtitle ?? '').trim().isNotEmpty)
                          Text(
                            banner.subtitle!.trim(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.text(size: 13.5, weight: FontWeight.w500, color: subColor, height: 1.3),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Плитки разделов на главной (2 колонки, без горизонтального скролла):
/// иконка, название, подпись. Порядок и видимость приходят из админки (`GET /catalog/sections`).
class _SectionsSection extends ConsumerWidget {
  const _SectionsSection();

  static const _tones = [
    (AppColors.lapisSoft, AppColors.lapis),
    (AppColors.apricotSoft, AppColors.handnote),
    (AppColors.leafSoft, AppColors.leaf),
    (AppColors.amberSoft, AppColors.amber),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = ref.watch(sectionsProvider).value ?? const <AppSection>[];
    if (sections.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < sections.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 10));
      final a = sections[i];
      final b = i + 1 < sections.length ? sections[i + 1] : null;
      final toneA = _tones[i % _tones.length];
      final toneB = _tones[(i + 1) % _tones.length];
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _SectionTile(section: a, bg: toneA.$1, fg: toneA.$2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: b == null ? const SizedBox.shrink() : _SectionTile(section: b, bg: toneB.$1, fg: toneB.$2),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({required this.section, required this.bg, required this.fg});

  final AppSection section;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final s = section;
    final sub = (s.subtitle ?? '').trim();
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: () => context.push(AppRoutes.section(s.slug)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionIconBadge(iconKey: s.icon, size: 44, bg: bg, fg: fg),
          const SizedBox(height: 10),
          Text(
            s.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.cardTitle.copyWith(fontSize: 15.5, height: 1.2),
          ),
          if (sub.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(sub, maxLines: 3, overflow: TextOverflow.ellipsis, style: AppText.hint),
          ],
        ],
      ),
    );
  }
}

/// Меньше товаров со скидкой — блок не показываем.
const int _minSale = 4;

class _PromotionsSection extends ConsumerWidget {
  const _PromotionsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promos = ref.watch(promotionsProvider).value ?? const <PromoItem>[];
    final seen = <String>{};
    final products = <Product>[
      for (final p in promos)
        if (p.product != null && p.product!.isActive && seen.add(p.product!.id)) p.product!,
    ];
    // пара товаров — ещё не «скидки»: блок пустовал бы (решение заказчика 23.12.2026)
    if (products.isNotEmpty && products.length < _minSale) return const SizedBox.shrink();
    if (products.isEmpty) {
      if (promos.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.page, 28, AppSpacing.page, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(
              title: context.t('home.promoTitle'),
              subtitle: context.t('home.promoSubtitle'),
              actionLabel: context.t('home.allPromo'),
              onAction: () => context.push(AppRoutes.promo),
            ),
            const SizedBox(height: 12),
            AppCard(
              onTap: () => context.push(AppRoutes.promo),
              child: Row(
                children: [
                  const Icon3D(Art.percent, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(promos.first.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.cardTitle),
                        const SizedBox(height: 2),
                        Text(context.t('promo.lead'), maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.bodySm),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(LucideIcons.chevronRight, size: 20, color: AppColors.ink3),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return _ProductStripSection(
      title: context.t('home.promoTitle'),
      subtitle: context.t('home.promoSubtitle'),
      actionLabel: context.t('home.allPromo'),
      onAction: () => context.push(AppRoutes.promo),
      products: products,
    );
  }
}

class _NewProductsSection extends ConsumerWidget {
  const _NewProductsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(newProductsProvider).value ?? const <Product>[];
    if (products.isEmpty) return const SizedBox.shrink();
    return _ProductStripSection(
      title: context.t('home.newTitle'),
      actionLabel: context.t('home.allCatalog'),
      onAction: () => context.go('${AppRoutes.catalog}?sort=new'),
      products: products,
    );
  }
}

class _PopularProductsSection extends ConsumerWidget {
  const _PopularProductsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(popularProductsProvider).value ?? const <Product>[];
    if (products.isEmpty) return const SizedBox.shrink();
    return _ProductStripSection(
      title: context.t('home.popularTitle'),
      actionLabel: context.t('home.allCatalog'),
      onAction: () => context.go(AppRoutes.catalog),
      products: products,
    );
  }
}

class _ProductStripSection extends StatelessWidget {
  const _ProductStripSection({
    required this.title,
    this.subtitle,
    required this.actionLabel,
    required this.onAction,
    required this.products,
  });

  final String title;
  final String? subtitle;
  final String actionLabel;
  final VoidCallback onAction;
  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: SectionTitle(title: title, subtitle: subtitle, actionLabel: actionLabel, onAction: onAction),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < products.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  SizedBox(
                    width: 164,
                    child: Consumer(
                      builder: (context, ref, _) {
                        final p = products[i];
                        final cart = ref.read(cartProvider.notifier);
                        return ProductCard(
                          product: p,
                          quantity: ref.watch(cartQtyProvider(p.id)),
                          onTap: () => context.go(AppRoutes.product(p.slug)),
                          onAdd: () => cart.add(p),
                          onQuantityChanged: (q) => cart.setQty(p.id, q),
                          onRemove: () => cart.remove(p.id),
                        );
                      },
                    ),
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

class _CategoriesSection extends ConsumerWidget {
  const _CategoriesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(categoriesProvider);
    final cats = (value.value ?? const <Category>[]).where((c) => c.isActive && c.parentId == null).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    Widget body;
    if (value.hasValue) {
      if (cats.isEmpty) return const SizedBox.shrink();
      body = GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: cats.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 80,
        ),
        itemBuilder: (_, i) => _CategoryTile(category: cats[i]),
      );
    } else if (value.hasError) {
      body = ErrorView(error: value.error!, onRetry: () => ref.invalidate(categoriesProvider));
    } else {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.page, 28, AppSpacing.page, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            title: context.t('home.categories'),
            actionLabel: context.t('home.allCatalog'),
            onAction: () => context.go(AppRoutes.catalog),
          ),
          const SizedBox(height: 12),
          body,
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category});

  final Category category;

  @override
  Widget build(BuildContext context) {
    final c = category;
    final radius = BorderRadius.circular(18);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: const BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go(AppRoutes.category(c.slug)),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const RadialGradient(colors: [Color(0xFFFFFFFF), AppColors.surface2], radius: 0.9),
                  borderRadius: BorderRadius.circular(AppRadii.thumb),
                ),
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.all(4),
                child: c.imageUrl == null
                    ? const Center(child: Icon3D(Art.grid, size: 28))
                    : NetImage(url: c.imageUrl, fit: BoxFit.contain, background: Colors.transparent, placeholderIconSize: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.text(size: 14, weight: FontWeight.w600, height: 1.2),
                    ),
                    if (c.productCount > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        context.t('home.productsCount', {'count': c.productCount}),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.text(size: 12, color: AppColors.ink3, height: 1.2),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Как это работает» в 3 шага — под полем списка, только новому посетителю.
class _HowItWorksCard extends StatelessWidget {
  const _HowItWorksCard({this.deliveryFee});

  final double? deliveryFee;

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    return Semantics(
      container: true,
      label: context.t('chat.how.title'),
      child: AppCard(
        key: const ValueKey('home-how-it-works'),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.t('chat.how.title'), style: AppText.cardTitle),
            const SizedBox(height: 8),
            for (var n = 1; n <= 3; n++) ...[
              if (n > 1) const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: AppColors.lapis, shape: BoxShape.circle),
                    child: Text(
                      '$n',
                      style: tabular(AppText.text(size: 12, weight: FontWeight.w700, color: Colors.white, height: 1)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Text(context.t('chat.how.s$n'), style: AppText.bodySm.copyWith(color: AppColors.ink, height: 1.35)),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(
              deliveryFee != null ? context.t('chat.how.note', {'fee': money(deliveryFee, lang)}) : context.t('chat.how.notePay'),
              style: AppText.hint,
            ),
          ],
        ),
      ),
    );
  }
}
