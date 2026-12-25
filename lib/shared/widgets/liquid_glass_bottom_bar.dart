import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'app_button.dart';
import 'icon3d.dart';

/// Токены плавающей навигации Liquid Glass (Apple VisionOS / iOS 26+),
/// адаптированные под тёплую «бумажную» палитру Ёрдамчи.тч.
///
/// Реализовано на чистом Flutter SDK (`dart:ui`, `flutter/physics.dart`,
/// `CustomClipper`, `Matrix4`) — без сторонних GLSL-шейдеров и без тяжёлого
/// полноэкранного `BackdropFilter`, который просаживает FPS на Mali/Adreno.
abstract final class LiquidGlassTokens {
  /// Полупрозрачная кристально-белая поверхность капсулы (~91% непрозрачности).
  static const Color surfaceLight = Color(0xE8FFFFFF);

  /// Зеркальная фаска по периметру капсулы — читается и на бумаге, и на белых карточках.
  static LinearGradient specularBorder({double lightAngle = -0.7, bool solid = false}) {
    if (solid) {
      return const LinearGradient(colors: [AppColors.lineStrong, AppColors.lineStrong]);
    }
    return LinearGradient(
      begin: Alignment(lightAngle, -1.0),
      end: Alignment(-lightAngle, 1.0),
      colors: [
        Colors.white.withValues(alpha: 0.96),
        AppColors.lineStrong.withValues(alpha: 0.42),
        AppColors.ink.withValues(alpha: 0.06),
        Colors.white.withValues(alpha: 0.72),
      ],
      stops: const [0.0, 0.35, 0.70, 1.0],
    );
  }

  /// Двухслойная парящая тень капсулы в палитре `ink` + `lapis`.
  static List<BoxShadow> floatingShadow() => [
    BoxShadow(
      color: AppColors.ink.withValues(alpha: 0.08),
      blurRadius: 22.0,
      offset: const Offset(0, 8),
    ),
    BoxShadow(
      color: AppColors.lapis.withValues(alpha: 0.09),
      blurRadius: 14.0,
      offset: const Offset(0, 3),
    ),
  ];

  /// Accessibility fallback: при высоком контрасте или экранном дикторе
  /// прозрачность и оптика отключаются в пользу сплошной поверхности.
  static bool shouldReduceTransparency(BuildContext context) {
    final media = MediaQuery.of(context);
    return media.highContrast || media.accessibleNavigation;
  }

  /// Проверка настройки отключения анимаций.
  static bool shouldReduceMotion(BuildContext context) {
    return MediaQuery.maybeDisableAnimationsOf(context) ??
        WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
  }
}

/// Дескриптор вкладки плавающей навигации Liquid Glass.
class LiquidGlassNavItem {
  const LiquidGlassNavItem({
    required this.icon,
    required this.label,
    this.badgeCount = 0,
    this.semanticLabel,
  });

  /// Имя фирменной 3D-иконки из `Art`.
  final String icon;

  /// Короткая подпись под иконкой.
  final String label;

  /// Необязательный счётчик (непрочитанные сообщения / товары в корзине).
  final int badgeCount;

  /// Полная подпись для скринридера (по умолчанию — [label]).
  final String? semanticLabel;
}

/// Плавающий Bottom App Bar в стиле Liquid Glass (по архитектуре Payk / `/liquid-glass-flutter`):
/// - **Magic-Lens Double Rendering**: внешний слой вырезан через `PathOperation.difference`,
///   внутренний увеличен (`1.28x`) от оптического центра капли через `Matrix4`.
/// - **Spring Physics & Scrubbing**: `SpringSimulation` (`mass: 1, stiffness: 380, damping: 26`),
///   непрерывное перетаскивание пальцем с rubber-band сопротивлением на краях и отложенным
///   переключением вкладки при отпускании.
/// - **Fluid Droplet Dynamics**: squash & stretch по скорости и вертикальный выход капли
///   (`78 dp` поверх `68 dp`), зеркальный кант, световой блик и мягкая дисперсия краёв.
/// - **Фирменный стиль Ёрдамчи.тч**: `Icon3D`, подписи Inter, `CountBadge`, `lapis`/`lapisSoft`.
/// - **A11y & 120 FPS**: solid fallback при `highContrast`/`accessibleNavigation`, уважение
///   `disableAnimations`, `RepaintBoundary` вокруг статичных слоёв и линзы, без `Opacity`
///   saveLayer и без `BackdropFilter`.
class LiquidGlassBottomBar extends StatefulWidget {
  const LiquidGlassBottomBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  }) : assert(items.length >= 2, 'LiquidGlassBottomBar requires at least 2 items.');

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<LiquidGlassNavItem> items;

  static const double barHeight = 68.0;
  static const double maxBarWidth = 380.0;
  static const double _trackHorizontalInset = 6.0;
  static const double _restingDropletHeight = 56.0;
  static const double _liftedDropletHeight = 78.0;

  static const Key lensKey = ValueKey('liquid-glass-lens');
  static const Key restingPillKey = ValueKey('liquid-glass-resting-pill');

  @override
  State<LiquidGlassBottomBar> createState() => _LiquidGlassBottomBarState();
}

class _LiquidGlassBottomBarState extends State<LiquidGlassBottomBar> with TickerProviderStateMixin {
  /// Непрерывная координата линзы (`0.0 .. items.length - 1.0`).
  late final AnimationController _positionController;

  /// Прогресс подъёма капли (`0.0` — спокойная капсула, `1.0` — объёмная линза).
  late final AnimationController _liftController;

  /// Объединённый слушатель анимаций (создаётся один раз в `initState`).
  late final Listenable _barAnimation;

  bool _isDragging = false;
  double _dragVelocityX = 0.0;
  double _lastDragX = 0.0;
  int _lastScrubSlot = 0;
  int _targetIndex = 0;
  int _springGeneration = 0;
  DateTime _lastDragTime = DateTime.now();

  static const SpringDescription _spring = SpringDescription(
    mass: 1.0,
    stiffness: 380.0,
    damping: 26.0,
  );

  int get _clampedCurrentIndex => widget.currentIndex.clamp(0, widget.items.length - 1);

  @override
  void initState() {
    super.initState();
    _targetIndex = _clampedCurrentIndex;
    _lastScrubSlot = _targetIndex;
    _positionController = AnimationController.unbounded(vsync: this, value: _targetIndex.toDouble());
    _liftController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _barAnimation = Listenable.merge([_positionController, _liftController]);
  }

  @override
  void didUpdateWidget(covariant LiquidGlassBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final maxIndex = (widget.items.length - 1).toDouble();
    final target = _clampedCurrentIndex;
    if (_positionController.value > maxIndex) {
      _positionController.value = target.toDouble();
    }
    if (widget.currentIndex != oldWidget.currentIndex && !_isDragging) {
      _lastScrubSlot = target;
      // Не перезапускаем пружину, если она уже летит к этой же вкладке
      // (после _selectTab или _onHorizontalDragEnd), чтобы не обрывать подъём капли.
      if (_targetIndex != target || (!_positionController.isAnimating && (_positionController.value - target).abs() > 0.001)) {
        _springToTab(target);
      }
    }
  }

  @override
  void dispose() {
    _positionController.dispose();
    _liftController.dispose();
    super.dispose();
  }

  void _springToTab(int targetIndex, {double velocity = 0.0}) {
    final clamped = targetIndex.clamp(0, widget.items.length - 1);
    _targetIndex = clamped;
    final target = clamped.toDouble();
    final gen = ++_springGeneration;

    if (LiquidGlassTokens.shouldReduceMotion(context)) {
      _positionController.stop();
      _positionController.value = target;
      _liftController.value = 0.0;
      _dragVelocityX = 0.0;
      return;
    }

    final from = _positionController.value;
    if ((from - target).abs() < 0.001 && velocity.abs() < 0.05) {
      _positionController.value = target;
      _liftController.reverse();
      return;
    }

    final simulation = SpringSimulation(_spring, from, target, velocity);
    _liftController.forward();
    _positionController.animateWith(simulation).whenCompleteOrCancel(() {
      if (gen == _springGeneration && !_isDragging && mounted) {
        _dragVelocityX = 0.0;
        _liftController.reverse();
      }
    });
  }

  /// Rubber-band сопротивление при выходе пальца за крайние вкладки.
  double _applyRubberBand(double value, double min, double max) {
    if (value < min) {
      final diff = min - value;
      return min - (1.0 - (1.0 / ((diff * 0.45) + 1.0))) * 0.38;
    }
    if (value > max) {
      final diff = value - max;
      return max + (1.0 - (1.0 / ((diff * 0.45) + 1.0))) * 0.38;
    }
    return value;
  }

  void _selectTab(int targetIndex) {
    final clamped = targetIndex.clamp(0, widget.items.length - 1);
    _dragVelocityX = 0.0;
    if (clamped != widget.currentIndex) {
      HapticFeedback.lightImpact();
    }
    widget.onTap(clamped);
    _springToTab(clamped);
  }

  int _indexFromDx(double dx, double tabWidth) {
    final local = dx - LiquidGlassBottomBar._trackHorizontalInset;
    return (local / tabWidth).floor().clamp(0, widget.items.length - 1);
  }

  void _onTapDown(TapDownDetails details) {
    if (_isDragging || LiquidGlassTokens.shouldReduceMotion(context)) return;
    _liftController.animateTo(0.32, duration: const Duration(milliseconds: 80), curve: AppMotion.curve);
  }

  void _onTapCancel() {
    if (!_isDragging && mounted) {
      _liftController.reverse();
    }
  }

  void _onTapUp(TapUpDetails details, double tabWidth) {
    _selectTab(_indexFromDx(details.localPosition.dx, tabWidth));
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _isDragging = true;
    ++_springGeneration;
    _lastDragX = details.localPosition.dx;
    _lastDragTime = DateTime.now();
    _dragVelocityX = 0.0;
    _lastScrubSlot = _positionController.value.round().clamp(0, widget.items.length - 1);
    _positionController.stop();
    if (!LiquidGlassTokens.shouldReduceMotion(context)) {
      _liftController.forward();
    }
    HapticFeedback.selectionClick();
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details, double tabWidth) {
    final now = DateTime.now();
    final dt = now.difference(_lastDragTime).inMicroseconds / 1000000.0;
    final dx = details.localPosition.dx - _lastDragX;

    if (dt > 0.001) {
      final instantVelocity = dx / dt;
      _dragVelocityX = ui.lerpDouble(_dragVelocityX, instantVelocity, 0.35) ?? 0.0;
    }

    _lastDragX = details.localPosition.dx;
    _lastDragTime = now;

    final trackDx = details.localPosition.dx - LiquidGlassBottomBar._trackHorizontalInset;
    final rawIndex = (trackDx / tabWidth) - 0.5;
    final maxIndex = (widget.items.length - 1).toDouble();
    final clamped = _applyRubberBand(rawIndex, 0.0, maxIndex);
    _positionController.value = clamped;

    final hoveredSlot = clamped.round().clamp(0, widget.items.length - 1);
    if (hoveredSlot != _lastScrubSlot) {
      _lastScrubSlot = hoveredSlot;
      HapticFeedback.selectionClick();
    }
  }

  void _onHorizontalDragEnd(DragEndDetails details, double tabWidth) {
    _isDragging = false;
    final maxIndex = widget.items.length - 1;
    final velocityInTabs = details.velocity.pixelsPerSecond.dx / tabWidth;

    final int targetIndex;
    if (velocityInTabs.abs() > 1.2) {
      targetIndex = (_positionController.value + velocityInTabs.sign * 0.4).round().clamp(0, maxIndex);
    } else {
      targetIndex = _positionController.value.round().clamp(0, maxIndex);
    }

    _dragVelocityX = 0.0;
    if (targetIndex != widget.currentIndex) {
      HapticFeedback.mediumImpact();
      widget.onTap(targetIndex);
    }
    _springToTab(targetIndex, velocity: velocityInTabs);
  }

  void _onHorizontalDragCancel() {
    _isDragging = false;
    _dragVelocityX = 0.0;
    _springToTab(_clampedCurrentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final solid = LiquidGlassTokens.shouldReduceTransparency(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomPadding = bottomInset > 0 ? bottomInset : 12.0;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final capsuleWidth = (screenWidth - 24.0).clamp(260.0, LiquidGlassBottomBar.maxBarWidth);
    final trackWidth = capsuleWidth - LiquidGlassBottomBar._trackHorizontalInset * 2;
    final tabWidth = trackWidth / widget.items.length;

    const barHeight = LiquidGlassBottomBar.barHeight;
    const barRadius = barHeight / 2.0;

    final glassCapsule = Positioned.fill(
      child: RepaintBoundary(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(barRadius),
            boxShadow: solid ? null : LiquidGlassTokens.floatingShadow(),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(barRadius),
              gradient: LiquidGlassTokens.specularBorder(solid: solid),
            ),
            child: Padding(
              padding: const EdgeInsets.all(1.2),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: solid ? AppColors.surface : LiquidGlassTokens.surfaceLight,
                  borderRadius: BorderRadius.circular(barRadius - 1.2),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final outerRow = RepaintBoundary(
      child: _buildItemsRow(
        context,
        tabWidth: tabWidth,
        isMagnified: false,
        highlightIndex: _clampedCurrentIndex,
      ),
    );
    final innerRow = RepaintBoundary(
      child: _buildItemsRow(
        context,
        tabWidth: tabWidth,
        isMagnified: true,
      ),
    );
    final semanticsOverlay = Positioned.fill(
      child: _buildSemanticsOverlay(tabWidth: tabWidth),
    );

    // Сохраняем лаписный статус-бар из `appOverlayStyle`, делая прозрачной только нижнюю системную панель.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appOverlayStyle.copyWith(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1.0,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomPadding),
          child: SizedBox(
            width: capsuleWidth,
            height: barHeight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: _onTapDown,
              onTapCancel: _onTapCancel,
              onTapUp: (details) => _onTapUp(details, tabWidth),
              onHorizontalDragStart: _onHorizontalDragStart,
              onHorizontalDragUpdate: (details) => _onHorizontalDragUpdate(details, tabWidth),
              onHorizontalDragEnd: (details) => _onHorizontalDragEnd(details, tabWidth),
              onHorizontalDragCancel: _onHorizontalDragCancel,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  glassCapsule,
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _barAnimation,
                      builder: (context, _) => _buildMovingLayers(
                        capsuleWidth: capsuleWidth,
                        tabWidth: tabWidth,
                        solid: solid,
                        outerRow: outerRow,
                        innerRow: innerRow,
                      ),
                    ),
                  ),
                  semanticsOverlay,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMovingLayers({
    required double capsuleWidth,
    required double tabWidth,
    required bool solid,
    required Widget outerRow,
    required Widget innerRow,
  }) {
    const barHeight = LiquidGlassBottomBar.barHeight;
    const inset = LiquidGlassBottomBar._trackHorizontalInset;

    final pos = _positionController.value;
    final lift = solid ? 0.0 : _liftController.value;
    final speed = _isDragging ? _dragVelocityX.abs() : (_positionController.velocity * tabWidth).abs();

    final dropletCenterX = inset + (pos + 0.5) * tabWidth;
    const dropletCenterY = barHeight / 2.0;

    final baseWidth = (tabWidth - 4.0).clamp(48.0, 74.0);
    final stretchX = (speed * 0.030).clamp(0.0, 22.0) * lift;
    final squashY = (speed * 0.012).clamp(0.0, 7.0) * lift;

    final dropletWidth = baseWidth + (20.0 * lift) + stretchX;
    final dropletHeight =
        ui.lerpDouble(LiquidGlassBottomBar._restingDropletHeight, LiquidGlassBottomBar._liftedDropletHeight, lift)! - squashY;
    final dropletRadius = dropletHeight / 2.0;

    final dropletRect = Rect.fromCenter(
      center: Offset(dropletCenterX, dropletCenterY),
      width: dropletWidth,
      height: dropletHeight,
    );
    final dropletRRect = RRect.fromRectAndRadius(dropletRect, Radius.circular(dropletRadius));

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // 1. Спокойная активная подложка (плавно растворяется при подъёме линзы).
        if (lift < 0.99)
          Positioned.fromRect(
            rect: dropletRect,
            child: DecoratedBox(
              key: LiquidGlassBottomBar.restingPillKey,
              decoration: BoxDecoration(
                color: AppColors.lapisSoft.withValues(alpha: (1.0 - lift).clamp(0.0, 1.0)),
                borderRadius: BorderRadius.circular(dropletRadius),
                border: Border.all(
                  color: (solid ? AppColors.line : Colors.white).withValues(alpha: (solid ? 1.0 : 0.92) * (1.0 - lift).clamp(0.0, 1.0)),
                  width: 1.0,
                ),
              ),
            ),
          ),

        // 2. Внешний слой вкладок — вырезан по форме линзы через PathOperation.difference.
        Positioned.fill(
          child: ExcludeSemantics(
            child: ClipPath(
              clipper: _HoleCutoutClipper(dropletRRect),
              child: outerRow,
            ),
          ),
        ),

        // 3. Объёмная оптическая линза Liquid Glass с увеличением 1.28x.
        Positioned.fromRect(
          rect: dropletRect,
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: _buildDropletLens(
                dropletRRect: dropletRRect,
                dropletWidth: dropletWidth,
                dropletHeight: dropletHeight,
                lift: lift,
                solid: solid,
                capsuleWidth: capsuleWidth,
                centerX: dropletCenterX,
                centerY: dropletCenterY,
                innerRow: innerRow,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDropletLens({
    required RRect dropletRRect,
    required double dropletWidth,
    required double dropletHeight,
    required double lift,
    required bool solid,
    required double capsuleWidth,
    required double centerX,
    required double centerY,
    required Widget innerRow,
  }) {
    const barHeight = LiquidGlassBottomBar.barHeight;
    final radius = dropletHeight / 2.0;
    final scale = ui.lerpDouble(1.0, 1.28, lift)!;
    final pivot = FractionalOffset(
      (centerX / capsuleWidth).clamp(0.0, 1.0),
      (centerY / barHeight).clamp(0.0, 1.0),
    );
    final isScaled = (scale - 1.0).abs() > 0.001;

    return DecoratedBox(
      key: LiquidGlassBottomBar.lensKey,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: !solid && lift > 0.05
            ? [
                BoxShadow(
                  color: AppColors.lapis.withValues(alpha: 0.18 * lift),
                  blurRadius: 18.0 * lift,
                  spreadRadius: -2.0,
                  offset: Offset(0, 6.0 * lift),
                ),
                BoxShadow(
                  color: AppColors.ink.withValues(alpha: 0.10 * lift),
                  blurRadius: 12.0 * lift,
                  offset: Offset(0, 4.0 * lift),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Мягкий стеклянный градиент тела линзы при подъёме.
            if (!solid && lift > 0.02)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.78 * lift),
                      Colors.white.withValues(alpha: 0.38 * lift),
                    ],
                  ),
                ),
              ),

            // Увеличенный внутренний слой вкладок (выровнен в системе координат капсулы).
            Positioned(
              left: -dropletRRect.left,
              top: -dropletRRect.top,
              width: capsuleWidth,
              height: barHeight,
              child: isScaled
                  ? Transform(
                      alignment: pivot,
                      transform: Matrix4.diagonal3Values(scale, scale, 1.0),
                      child: innerRow,
                    )
                  : innerRow,
            ),

            // Мягкая оптическая дисперсия на боковых гранях линзы (вместо тяжёлого дублирования 3D-SVG).
            if (!solid && lift > 0.1)
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      AppColors.atlasBlue.withValues(alpha: 0.20 * lift),
                      Colors.transparent,
                      Colors.transparent,
                      AppColors.apricot.withValues(alpha: 0.18 * lift),
                    ],
                    stops: const [0.0, 0.22, 0.78, 1.0],
                  ),
                ),
              ),

            // Зеркальный кант и градиент отражения линзы (Specular Bevel).
            if (!solid && lift > 0.05)
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.88 * lift),
                    width: 1.2,
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.56 * lift),
                      Colors.transparent,
                      Colors.white.withValues(alpha: 0.22 * lift),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),

            // Верхний световой блик (Specular Gloss Line).
            if (!solid && lift > 0.1)
              Positioned(
                top: 3.0,
                left: dropletWidth * 0.18,
                right: dropletWidth * 0.18,
                height: 2.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(1.0),
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.0),
                        Colors.white.withValues(alpha: 0.88 * lift),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemsRow(
    BuildContext context, {
    required double tabWidth,
    required bool isMagnified,
    int? highlightIndex,
  }) {
    final textScaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LiquidGlassBottomBar._trackHorizontalInset),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < widget.items.length; i++)
            SizedBox(
              width: tabWidth,
              height: LiquidGlassBottomBar.barHeight,
              child: _buildItemCell(
                item: widget.items[i],
                active: isMagnified || i == highlightIndex,
                isMagnified: isMagnified,
                textScaler: textScaler,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildItemCell({
    required LiquidGlassNavItem item,
    required bool active,
    required bool isMagnified,
    required TextScaler textScaler,
  }) {
    final labelStyle = AppText.text(
      size: 11,
      weight: active ? FontWeight.w600 : FontWeight.w500,
      color: active ? AppColors.lapis : AppColors.ink3,
      height: 1.1,
    );

    Widget icon = Icon3D(item.icon, size: 26, muted: !active);
    if (item.badgeCount > 0) {
      icon = Stack(
        clipBehavior: Clip.none,
        children: [
          icon,
          Positioned(
            top: -5,
            right: -10,
            child: CountBadge(count: item.badgeCount, ringColor: AppColors.surface),
          ),
        ],
      );
    }

    // Внутренний слой линзы рисует подпись через `RichText`, чтобы в дереве виджетов
    // оставалась ровно одна копия `Text` на вкладку (без дублей для `find.text`).
    final labelWidget = isMagnified
        ? RichText(
            text: TextSpan(text: item.label, style: labelStyle),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: textScaler,
          )
        : Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: textScaler,
            style: labelStyle,
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          const SizedBox(height: 2),
          labelWidget,
        ],
      ),
    );
  }

  Widget _buildSemanticsOverlay({required double tabWidth}) {
    final activeIndex = _clampedCurrentIndex;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LiquidGlassBottomBar._trackHorizontalInset),
      child: Row(
        children: [
          for (var i = 0; i < widget.items.length; i++)
            SizedBox(
              width: tabWidth,
              height: LiquidGlassBottomBar.barHeight,
              child: Semantics(
                label: widget.items[i].semanticLabel ?? widget.items[i].label,
                selected: i == activeIndex,
                button: true,
                onTap: () => _selectTab(i),
                child: const SizedBox.expand(),
              ),
            ),
        ],
      ),
    );
  }
}

/// Маска выреза линзы через [PathOperation.difference],
/// исключающая двоение иконок и подписей под увеличительной каплей.
class _HoleCutoutClipper extends CustomClipper<Path> {
  const _HoleCutoutClipper(this.holeRRect);

  final RRect holeRRect;

  @override
  Path getClip(Size size) {
    final fullPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final holePath = Path()..addRRect(holeRRect);
    return Path.combine(PathOperation.difference, fullPath, holePath);
  }

  @override
  bool shouldReclip(covariant _HoleCutoutClipper oldClipper) {
    return oldClipper.holeRRect != holeRRect;
  }
}
