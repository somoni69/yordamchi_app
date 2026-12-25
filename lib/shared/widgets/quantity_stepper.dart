import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/format.dart';
import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';

double _round3(double v) => (v * 1000).roundToDouble() / 1000;

enum StepperSize { sm, md }

/// Степпер количества: пилюля с круглыми кнопками, значение 600 tabular + единица (ink3).
/// Удержание — ускоренный повтор. На минимуме при [onRemove] минус становится гранатовой корзиной.
/// Весовой товар: step 0.5 и запятая («1,5»).
class QuantityStepper extends StatefulWidget {
  const QuantityStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 999,
    this.step = 1,
    this.suffix,
    this.size = StepperSize.md,
    this.onRemove,
    this.disabled = false,
    this.expand = false,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final double step;

  /// Единица после числа, напр. «кг».
  final String? suffix;
  final StepperSize size;

  /// Вызывается вместо уменьшения ниже минимума.
  final VoidCallback? onRemove;
  final bool disabled;

  /// Растянуть по ширине (в карточке товара).
  final bool expand;

  @override
  State<QuantityStepper> createState() => _QuantityStepperState();
}

class _QuantityStepperState extends State<QuantityStepper> {
  static const _holdDelay = Duration(milliseconds: 400);
  static const _holdInterval = Duration(milliseconds: 90);

  late double _value = widget.value;
  int _dir = 1;
  bool _flash = false;
  Timer? _delay;
  Timer? _repeat;
  Offset? _downAt;

  @override
  void didUpdateWidget(QuantityStepper old) {
    super.didUpdateWidget(old);
    // не сохранилось — родитель вернул прежнее число, показываем его
    _value = widget.value;
    // отключили посреди удержания (заказ подтверждается) — число больше не растёт
    if (widget.disabled) _stop();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  void _stop() {
    _delay?.cancel();
    _repeat?.cancel();
    _delay = _repeat = null;
    _downAt = null;
  }

  bool _stepBy(double delta) {
    final next = _round3((_value + delta).clamp(widget.min, widget.max).toDouble());
    if (next == _value) {
      setState(() => _flash = true);
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) setState(() => _flash = false);
      });
      return false;
    }
    setState(() {
      _value = next;
      _dir = delta > 0 ? 1 : -1;
    });
    HapticFeedback.selectionClick();
    widget.onChanged(next);
    return true;
  }

  /// Палец ушёл с кнопки: это прокрутка, а не удержание.
  void _moved(PointerMoveEvent e) {
    if (_downAt != null && (e.position - _downAt!).distance > kTouchSlop) _stop();
  }

  void _start(double delta, Offset at) {
    if (widget.disabled) return;
    _stop();
    _downAt = at;
    // Удаление — не по касанию, а по завершённому тапу (см. onTap кнопки): иначе степпер исчезает
    // под пальцем, и отпускание засчитывается тапом по карточке товара — открывается товар.
    if (delta < 0 && widget.onRemove != null && _value - widget.step < widget.min - 1e-9) return;
    if (!_stepBy(delta)) return;
    _delay = Timer(_holdDelay, () {
      _repeat = Timer.periodic(_holdInterval, (_) {
        final app = WidgetsBinding.instance.lifecycleState;
        final active = app == null || app == AppLifecycleState.resumed;
        if (!mounted || !active || !_stepBy(delta)) _stop();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final sm = widget.size == StepperSize.sm;
    final box = sm ? 36.0 : 44.0;
    final icon = sm ? 15.0 : 17.0;
    final atMinRemove = widget.onRemove != null && _value - widget.step < widget.min - 1e-9;
    final valueStyle = tabular(
      AppText.text(size: sm ? 14 : 15, weight: FontWeight.w600, color: _flash ? AppColors.pomegranate : AppColors.ink),
    );

    // Кнопки «−», «+», корзина — одинаковые кружки внутри пилюли, отличаются только тоном:
    // «−» нейтральный, «+» лазурит, удаление — гранат.
    final disc = box - 8;
    Widget button({
      required IconData glyph,
      required double delta,
      required String label,
      required Color fg,
      required Color bg,
      bool dim = false,
      bool remove = false,
    }) {
      return Semantics(
        button: true,
        label: label,
        child: Listener(
          onPointerDown: (e) => _start(delta, e.position),
          onPointerMove: _moved,
          onPointerUp: (_) => _stop(),
          onPointerCancel: (_) => _stop(),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              // Тап всегда «съедает» кнопка, чтобы он не ушёл карточке под ней.
              onTap: remove ? (widget.disabled ? null : widget.onRemove) : () {},
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: box,
                height: box,
                child: Center(
                  child: Container(
                    width: disc,
                    height: disc,
                    decoration: BoxDecoration(color: dim ? AppColors.surface2 : bg, shape: BoxShape.circle),
                    child: Icon(glyph, size: icon, color: dim ? AppColors.ink3 : fg),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final value = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        AnimatedSwitcher(
          duration: MediaQuery.of(context).disableAnimations ? Duration.zero : AppMotion.normal,
          switchInCurve: AppMotion.curve,
          transitionBuilder: (child, anim) {
            final incoming = child.key == ValueKey(_value);
            final begin = Offset(0, (incoming ? 0.5 : -0.5) * _dir);
            return ClipRect(
              child: SlideTransition(
                position: Tween<Offset>(begin: begin, end: Offset.zero).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
            );
          },
          child: Text(num3(_value), key: ValueKey(_value), style: valueStyle),
        ),
        if (widget.suffix != null) ...[
          const SizedBox(width: 4),
          Text(
            widget.suffix!,
            style: AppText.text(size: sm ? 12 : 13, color: AppColors.ink3),
          ),
        ],
      ],
    );

    return Semantics(
      label: context.t('stepper.label'),
      value: '${num3(_value)} ${widget.suffix ?? ''}',
      child: Opacity(
        opacity: widget.disabled ? 0.5 : 1,
        child: IgnorePointer(
          ignoring: widget.disabled,
          child: Container(
            height: box,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (atMinRemove)
                  button(
                    glyph: LucideIcons.trash2,
                    delta: -widget.step,
                    label: context.t('stepper.remove'),
                    fg: AppColors.pomegranate,
                    bg: AppColors.pomegranateSoft,
                    remove: true,
                  )
                else
                  button(
                    glyph: LucideIcons.minus,
                    delta: -widget.step,
                    label: context.t('stepper.decrease'),
                    fg: AppColors.ink,
                    bg: AppColors.surface2,
                  ),
                if (widget.expand)
                  // узкая карточка: «13,5 кг» ужимается, а «+» остаётся внутри
                  Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: value)))
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(minWidth: sm ? 40 : 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Center(child: value),
                    ),
                  ),
                button(
                  glyph: LucideIcons.plus,
                  delta: widget.step,
                  label: context.t('stepper.increase'),
                  fg: AppColors.lapis,
                  bg: AppColors.lapisSoft,
                  dim: _value >= widget.max,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
