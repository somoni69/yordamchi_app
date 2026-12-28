import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/product.dart';
import '../../data/repositories/catalog_repo.dart';
import '../../router.dart';
import '../../shared/widgets/widgets.dart';
import 'catalog_widgets.dart';

/// Экран акций `/promo`: все активные акции (на товары и категории) с датой окончания и переходом к товарам.
class PromoScreen extends ConsumerWidget {
  const PromoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(promotionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('nav.promotions')),
        actions: const [CartActionButton()],
      ),
      body: AsyncValueView<List<PromoItem>>(
        value: value,
        onRetry: () => ref.invalidate(promotionsProvider),
        data: (promos) {
          if (promos.isEmpty) {
            return RefreshIndicator(
              color: AppColors.lapis,
              onRefresh: () => ref.refresh(promotionsProvider.future),
              child: LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: Center(
                      child: EmptyState(
                        icon: LucideIcons.percent,
                        title: context.t('promo.empty'),
                        text: context.t('promo.emptyText'),
                        actions: [
                          AppButton(
                            label: context.t('cart.toCatalog'),
                            size: AppButtonSize.md,
                            variant: AppButtonVariant.soft,
                            onPressed: () => context.go(AppRoutes.catalog),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          return RefreshIndicator(
            color: AppColors.lapis,
            onRefresh: () => ref.refresh(promotionsProvider.future),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(AppSpacing.page, 16, AppSpacing.page, 32),
              children: [
                Text(context.t('promo.title'), style: AppText.pageTitle),
                const SizedBox(height: 6),
                Text(context.t('promo.lead'), style: AppText.bodySm),
                const SizedBox(height: 16),
                for (var i = 0; i < promos.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  _PromoCard(promo: promos[i]),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.promo});

  final PromoItem promo;

  String _describe(BuildContext context, String lang) {
    final v = promo.discountType == 'PERCENT' ? formatNumber(promo.discountValue, maxFraction: 0) : money(promo.discountValue, lang);
    final kind = promo.discountType == 'PERCENT' ? 'percent' : 'fixed';
    if (promo.product != null) {
      return context.t('promo.${kind}Product', {'v': v, 'name': promo.product!.name});
    }
    return context.t('promo.${kind}Category', {'v': v, 'name': promo.category?.name ?? ''});
  }

  String _badgeLabel(String lang) {
    if (promo.discountType == 'PERCENT') {
      return '−${formatNumber(promo.discountValue, maxFraction: 0)}%';
    }
    return '−${money(promo.discountValue, lang)}';
  }

  void _open(BuildContext context) {
    if (promo.product != null) {
      context.push(AppRoutes.product(promo.product!.slug));
    } else if ((promo.category?.slug ?? '').isNotEmpty) {
      context.go(AppRoutes.category(promo.category!.slug));
    } else {
      context.go('${AppRoutes.catalog}?promo=1');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.lang.code;
    final img = promo.product?.thumb ?? promo.product?.image;
    final until = promo.endsAt == null ? '' : context.t('promo.until', {'date': dateUntil(promo.endsAt, lang)});
    return AppCard(
      onTap: () => _open(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              AppBadge(label: _badgeLabel(lang), tone: BadgeTone.apricot),
              if (until.isNotEmpty) Text(until, style: tabular(AppText.caption)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(promo.title, style: AppText.cardTitle),
                    const SizedBox(height: 4),
                    Text(_describe(context, lang), style: AppText.bodySm),
                  ],
                ),
              ),
              if (img != null && img.isNotEmpty) ...[
                const SizedBox(width: 12),
                SizedBox(width: 68, height: 68, child: ImagePlate(url: img, padding: 6, radius: AppRadii.thumb)),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              label: context.t('promo.toProducts'),
              trailingIcon: LucideIcons.arrowRight,
              variant: AppButtonVariant.soft,
              size: AppButtonSize.sm,
              onPressed: () => _open(context),
            ),
          ),
        ],
      ),
    );
  }
}
