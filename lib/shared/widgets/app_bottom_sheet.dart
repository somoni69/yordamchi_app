import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n.dart';
import '../../core/theme/app_theme.dart';
import 'icon3d.dart';
import 'app_button.dart';

/// Шторка по токенам: surface, верхний радиус 24, грабер 40×6, заголовок Geologica 20/600,
/// описание 14 ink3, затемнение ink 40%, макс. высота 92%. Учитывает клавиатуру.
Future<T?> showAppBottomSheet<T>(
  BuildContext context, {
  String? title,
  String Function(BuildContext)? titleBuilder,
  String? description,
  required WidgetBuilder builder,
  bool isDismissible = true,
  bool showClose = true,
  bool scrollable = true,
  EdgeInsets padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
  bool useRootNavigator = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.scrim,
    elevation: 0,
    builder: (ctx) => _IgnoreSecondTap(
      child: AppBottomSheet(
        title: title,
        titleBuilder: titleBuilder,
        description: description,
        showClose: showClose && isDismissible,
        scrollable: scrollable,
        padding: padding,
        child: Builder(builder: builder),
      ),
    ),
  );
}

/// Кнопку нажали дважды подряд: второе нажатие попадает уже по шторке, которая только выезжает, — закрывает её
/// или жмёт её кнопку. Пока шторка не встала на место, нажатия не замечаем.
class _IgnoreSecondTap extends StatefulWidget {
  const _IgnoreSecondTap({required this.child});

  final Widget child;

  @override
  State<_IgnoreSecondTap> createState() => _IgnoreSecondTapState();
}

class _IgnoreSecondTapState extends State<_IgnoreSecondTap> {
  Animation<double>? _animation;
  bool _opening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.animation;
    if (animation == _animation) return;
    _animation?.removeStatusListener(_onStatus);
    _animation = animation?..addStatusListener(_onStatus);
    _opening = animation?.status == AnimationStatus.forward;
  }

  void _onStatus(AnimationStatus status) {
    final opening = status == AnimationStatus.forward;
    if (opening != _opening) setState(() => _opening = opening);
  }

  @override
  void dispose() {
    _animation?.removeStatusListener(_onStatus);
    super.dispose();
  }

  // PopScope — для нажатия по затемнению: оно закрывает шторку через maybePop
  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !_opening,
    child: AbsorbPointer(absorbing: _opening, child: widget.child),
  );
}

class AppBottomSheet extends StatelessWidget {
  const AppBottomSheet({
    super.key,
    this.title,
    this.titleBuilder,
    this.description,
    required this.child,
    this.showClose = true,
    this.scrollable = true,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
  });

  final String? title;
  final String Function(BuildContext)? titleBuilder;
  final String? description;
  final Widget child;
  final bool showClose;
  final bool scrollable;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final maxH = mq.size.height * 0.92;
    final bottomInset = mq.viewInsets.bottom;
    final resolvedTitle = titleBuilder != null ? titleBuilder!(context) : title;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 8),
        Center(
          child: Container(
            width: 40,
            height: 6,
            decoration: BoxDecoration(color: AppColors.lineStrong, borderRadius: BorderRadius.circular(3)),
          ),
        ),
        if (resolvedTitle != null || showClose)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: resolvedTitle == null ? const SizedBox.shrink() : Text(resolvedTitle, style: AppText.dialogTitle),
                  ),
                ),
                if (showClose)
                  IconButton(
                    tooltip: context.t('common.close'),
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const NavCircleIcon(LucideIcons.x),
                  ),
              ],
            ),
          ),
        if (description != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(description!, style: AppText.text(size: 14, color: AppColors.ink3, height: 1.45)),
          ),
        const SizedBox(height: 12),
      ],
    );

    final body = Padding(
      padding: padding.copyWith(bottom: padding.bottom + mq.padding.bottom),
      child: child,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)),
            boxShadow: AppShadows.pop,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              if (scrollable) Flexible(child: SingleChildScrollView(child: body)) else Flexible(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

/// Подтверждение (очистить корзину, отменить заказ, выйти, удалить) — модальная шторка снизу:
/// объёмная иконка, заголовок, пояснение и две крупные кнопки (действие сверху, «Отмена» под ним).
/// true — подтвердили; свайп вниз / тап мимо / «Отмена» — false.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? text,
  required String confirmLabel,
  String? cancelLabel,
  bool danger = true,
  IconData? icon,
}) async {
  final glyph = icon ?? (danger ? LucideIcons.trash2 : LucideIcons.circleAlert);
  final art = Art.forIcon(glyph);
  final result = await showAppBottomSheet<bool>(
    context,
    showClose: false,
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (art != null) Center(child: Icon3D(art, size: 72)),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: AppText.dialogTitle),
        if (text != null) ...[
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppText.text(size: 15, color: AppColors.ink2, height: 1.45),
          ),
        ],
        const SizedBox(height: 20),
        AppButton(
          label: confirmLabel,
          variant: danger ? AppButtonVariant.danger : AppButtonVariant.primary,
          size: AppButtonSize.lg,
          expand: true,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
        const SizedBox(height: 10),
        AppButton(
          label: cancelLabel ?? ctx.t('common.cancel'),
          variant: AppButtonVariant.secondary,
          size: AppButtonSize.lg,
          expand: true,
          onPressed: () => Navigator.of(ctx).pop(false),
        ),
      ],
    ),
  );
  return result ?? false;
}
