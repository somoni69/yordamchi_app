import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'icon3d.dart';

enum AppButtonVariant { primary, accent, secondary, outline, ghost, soft, danger, link }

enum AppButtonSize { sm, md, lg }

/// Залитые кнопки (лазурит/абрикос): объёмная иконка на них теряется, поэтому её кладём
/// на светлый кружок-«наклейку».
bool _filled(AppButtonVariant v) => v == AppButtonVariant.primary || v == AppButtonVariant.accent;

/// Иконка кнопки: фирменная объёмная, если есть пара; иначе линейная цвета текста.
/// Место в разметке всегда [size] — кнопки одного размера одинаковой высоты с иконкой и без.
Widget _buttonIcon(IconData icon, AppButtonVariant v, double size, Color fg, {bool muted = false}) {
  final art = Art.forIcon(icon);
  if (art == null) return Icon(icon, size: size, color: fg);
  if (!_filled(v)) return BrandIcon(icon, size: size, color: fg, muted: muted);
  final disc = size + 8;
  return SizedBox.square(
    dimension: size,
    child: OverflowBox(
      minWidth: disc,
      maxWidth: disc,
      minHeight: disc,
      maxHeight: disc,
      child: DecoratedBox(
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.94), shape: BoxShape.circle),
        child: Center(
          child: Icon3D(art, size: disc + 2, muted: muted),
        ),
      ),
    ),
  );
}

class _Spec {
  const _Spec(this.height, this.padH, this.text, this.icon);
  final double height;
  final double padH;
  final double text;
  final double icon;
}

const _sizes = {
  AppButtonSize.sm: _Spec(36, 14, 13.5, 16),
  AppButtonSize.md: _Spec(44, 20, 15, 18),
  AppButtonSize.lg: _Spec(52, 24, 16, 20),
};

class _Colors {
  const _Colors(this.bg, this.fg, {this.border, this.shadow});
  final Color bg;
  final Color fg;
  final Color? border;
  final List<BoxShadow>? shadow;
}

_Colors _colorsFor(AppButtonVariant v) => switch (v) {
  AppButtonVariant.primary => const _Colors(AppColors.lapis, Colors.white, shadow: AppShadows.primaryButton),
  AppButtonVariant.accent => const _Colors(AppColors.apricot, AppColors.ink, shadow: AppShadows.accentButton),
  AppButtonVariant.secondary => const _Colors(AppColors.surface2, AppColors.ink),
  AppButtonVariant.outline => const _Colors(AppColors.surface, AppColors.ink, border: AppColors.lineStrong),
  AppButtonVariant.ghost => const _Colors(Colors.transparent, AppColors.ink2),
  AppButtonVariant.soft => const _Colors(AppColors.lapisSoft, AppColors.lapis),
  AppButtonVariant.danger => const _Colors(AppColors.pomegranateSoft, AppColors.pomegranate),
  AppButtonVariant.link => const _Colors(Colors.transparent, AppColors.lapis),
};

/// Кнопка по дизайн-токенам: радиус 14, вес 600, иконка с отступом 8, disabled 50%, спиннер при загрузке.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.size = AppButtonSize.md,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final AppButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool loading;

  /// Растянуть на всю ширину.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final spec = _sizes[size]!;
    final c = _colorsFor(variant);
    final enabled = onPressed != null && !loading;
    final isLink = variant == AppButtonVariant.link;
    final textStyle = AppText.text(size: spec.text, weight: isLink ? FontWeight.w500 : FontWeight.w600, color: c.fg, height: 1.2);

    final children = <Widget>[
      if (loading)
        SizedBox(
          width: spec.icon,
          height: spec.icon,
          child: CircularProgressIndicator(strokeWidth: 2, color: c.fg),
        )
      else if (icon != null)
        _buttonIcon(icon!, variant, spec.icon, c.fg),
      if (loading || icon != null) SizedBox(width: icon != null && _filled(variant) && Art.forIcon(icon!) != null ? 12 : 10),
      Flexible(
        // Кнопка на всю ширину переносит длинную подпись («Новый заказ, доставка ещё 15 сом.») на вторую строку.
        child: Text(label, style: textStyle, textAlign: TextAlign.center, maxLines: expand ? 2 : 1, overflow: TextOverflow.ellipsis),
      ),
      if (trailingIcon != null) ...[const SizedBox(width: 8), Icon(trailingIcon, size: spec.icon, color: c.fg)],
    ];

    final radius = BorderRadius.circular(AppRadii.button);
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: isLink ? 0 : spec.height, minWidth: isLink ? 0 : spec.height),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: isLink ? 4 : spec.padH, vertical: isLink ? 6 : (expand ? 4 : 0)),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: children,
        ),
      ),
    );

    content = Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: radius,
          border: c.border == null ? null : Border.all(color: c.border!),
        ),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: radius,
          splashColor: c.fg.withValues(alpha: 0.10),
          highlightColor: c.fg.withValues(alpha: 0.06),
          child: content,
        ),
      ),
    );

    content = PressScale(enabled: enabled, child: content);

    // Тень — снаружи Material: внутри неё Ink-тень обрезалась прямоугольником (светлый «ореол»).
    if (enabled && c.shadow != null) {
      content = DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: c.shadow),
        child: content,
      );
    }

    return Semantics(
      button: true,
      enabled: enabled,
      child: AnimatedOpacity(
        duration: AppMotion.fast,
        opacity: onPressed == null && !loading ? 0.5 : 1,
        child: expand ? SizedBox(width: double.infinity, child: content) : content,
      ),
    );
  }
}

/// Ширина кнопок-действий в пустых/итоговых экранах: все одинаковые, независимо от текста.
const double kActionButtonWidth = 280;

/// Столбик кнопок одинаковой ширины ([kActionButtonWidth], на узком экране — по ширине экрана).
class ButtonStack extends StatelessWidget {
  const ButtonStack({super.key, required this.children, this.gap = 10});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    // Без LayoutBuilder: столбик стоит и внутри SliverFillRemaining, которому нужна собственная высота содержимого.
    return SizedBox(
      width: kActionButtonWidth,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
        ],
      ),
    );
  }
}

/// Круглая иконка-кнопка 44×44 (sm: 36×36, радиус 12) с необязательным счётчиком.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.variant = AppButtonVariant.ghost,
    this.small = false,
    this.badgeCount,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final AppButtonVariant variant;
  final bool small;

  /// Апрельковый счётчик в углу (как у корзины в шапке); null/0 — не показывать.
  final int? badgeCount;

  @override
  Widget build(BuildContext context) {
    final c = _colorsFor(variant);
    final size = small ? 36.0 : 44.0;
    final radius = small ? BorderRadius.circular(12) : BorderRadius.circular(size / 2);
    Widget btn = Material(
      color: Colors.transparent,
      child: Ink(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: c.bg,
          borderRadius: radius,
          border: c.border == null ? null : Border.all(color: c.border!),
        ),
        child: InkWell(
          onTap: onPressed,
          borderRadius: radius,
          child: Center(child: _buttonIcon(icon, variant, small ? 18 : 22, c.fg, muted: onPressed == null)),
        ),
      ),
    );
    if ((badgeCount ?? 0) > 0) {
      btn = Stack(
        clipBehavior: Clip.none,
        children: [
          btn,
          Positioned(top: -4, right: -4, child: CountBadge(count: badgeCount!)),
        ],
      );
    }
    btn = PressScale(enabled: onPressed != null, child: btn);
    if (tooltip != null) btn = Tooltip(message: tooltip!, child: btn);
    return Semantics(button: true, label: tooltip, child: btn);
  }
}

/// Счётчик (корзина): апрельковый, мин. 20, 11.5/700, обводка 2px цвета фона.
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, this.ringColor = AppColors.paper});

  final int count;
  final Color ringColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: AppColors.apricot,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: ringColor, width: 2),
      ),
      alignment: Alignment.center,
      child: Text(count > 99 ? '99+' : '$count', style: AppText.counter),
    );
  }
}

/// Тактильный отклик: при нажатии кнопка чуть «вдавливается» (0.97) и отпружинивает.
/// Только трансформ (без перекладки и перерисовки соседей) — дёшево даже в списках.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true, this.scale = 0.97});

  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? const Duration(milliseconds: 90) : AppMotion.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}
