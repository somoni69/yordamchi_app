import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Место внизу списка под закреплённую полосу [ActionBarHost].
const double kActionBarHeight = 73;

/// Главная кнопка экрана всегда на виду: уехала за край (или под клавиатуру) — [bar] с ней закреплён над нижним меню.
/// На экране всегда ровно одна из двух кнопок. [target] — ключ обычной кнопки внутри [child].
class ActionBarHost extends StatefulWidget {
  const ActionBarHost({super.key, required this.target, required this.bar, required this.child, this.show = true});

  final GlobalKey target;

  /// Полоса нужна: в списке что-то есть.
  final bool show;
  final Widget bar;
  final Widget child;

  @override
  State<ActionBarHost> createState() => _ActionBarHostState();
}

class _ActionBarHostState extends State<ActionBarHost> {
  bool _seen = true;
  bool _scheduled = false;

  void _later() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _measure();
    });
  }

  void _measure() {
    final button = widget.target.currentContext?.findRenderObject();
    final host = context.findRenderObject();
    if (button is! RenderBox || host is! RenderBox || !button.attached || !button.hasSize || !host.hasSize) return;
    final top = button.localToGlobal(Offset.zero, ancestor: host).dy;
    // нижнее меню и клавиатура закрывают низ на padding.bottom
    final bottom = host.size.height - MediaQuery.paddingOf(context).bottom;
    final seen = top >= -1 && top + button.size.height <= bottom + 1;
    if (seen != _seen) setState(() => _seen = seen);
  }

  @override
  Widget build(BuildContext context) {
    MediaQuery.paddingOf(context); // открылась клавиатура — измеряем заново
    _later();
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _later();
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (_) {
          _later();
          return false;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (widget.show && !_seen)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: DecoratedBox(
                  key: const ValueKey('action-bar'),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(top: BorderSide(color: AppColors.line)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(AppSpacing.page, 10, AppSpacing.page, 10 + MediaQuery.paddingOf(context).bottom),
                    child: widget.bar,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
