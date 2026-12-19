import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'icon3d.dart';

/// Ключи иконок разделов (`SECTION_ICONS` в API и админке) → Lucide.
const Map<String, IconData> _sectionIcons = {
  'shopping-basket': LucideIcons.shoppingBasket,
  'brick-wall': LucideIcons.brickWall,
  'wrench': LucideIcons.wrench,
  'map-pin': LucideIcons.mapPin,
  'hammer': LucideIcons.hammer,
  'paint-roller': LucideIcons.paintRoller,
  'zap': LucideIcons.zap,
  'droplets': LucideIcons.droplets,
  'sofa': LucideIcons.sofa,
  'shirt': LucideIcons.shirt,
  'pill': LucideIcons.pill,
  'car': LucideIcons.car,
  'baby': LucideIcons.baby,
  'dog': LucideIcons.dog,
  'flower': LucideIcons.flower,
  'gift': LucideIcons.gift,
  'book-open': LucideIcons.bookOpen,
  'laptop': LucideIcons.laptop,
  'house': LucideIcons.house,
  'sparkles': LucideIcons.sparkles,
  'truck': LucideIcons.truck,
  'utensils': LucideIcons.utensils,
  'package': LucideIcons.package,
  'heart': LucideIcons.heart,
};

/// Иконка раздела по строковому ключу; неизвестный ключ → `LucideIcons.layoutGrid`.
IconData sectionIconData(String? key) => (key != null ? _sectionIcons[key] : null) ?? LucideIcons.layoutGrid;

/// Иконка раздела в круглой подложке: если у глифа есть фирменная 3D-пара — рисует её,
/// иначе линейную Lucide в мягком кружке по токенам.
class SectionIconBadge extends StatelessWidget {
  const SectionIconBadge({
    super.key,
    required this.iconKey,
    this.size = 44,
    this.bg = AppColors.lapisSoft,
    this.fg = AppColors.lapis,
  });

  final String? iconKey;
  final double size;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    final icon = sectionIconData(iconKey);
    final art = Art.forIcon(icon);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: art != null ? Icon3D(art, size: size * 0.78) : Icon(icon, size: size * 0.5, color: fg),
    );
  }
}

/// Заголовок группы позиций одного раздела (в корзине, подборке, заказе).
class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, this.iconKey, required this.name});

  final String? iconKey;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SectionIconBadge(iconKey: iconKey, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.cardTitle),
        ),
      ],
    );
  }
}
