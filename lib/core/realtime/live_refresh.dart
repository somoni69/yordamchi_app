import 'dart:async';

import 'package:flutter/widgets.dart';

/// Живое соединение на телефоне может замолчать незаметно: открытый экран сверяется с сервером сам.
const Duration kLiveRefreshEvery = Duration(seconds: 20);

/// Экран, который обновляется сам: раз в [kLiveRefreshEvery] и сразу после возврата в приложение.
/// Скрытая вкладка и свёрнутое приложение сервер не опрашивают.
mixin LiveRefresh<T extends StatefulWidget> on State<T> {
  Timer? _liveTimer;
  late final AppLifecycleListener _lifecycle;

  /// Тихо перечитать данные экрана.
  void liveRefresh();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _tick);
    _liveTimer = Timer.periodic(kLiveRefreshEvery, (_) => _tick());
  }

  void _tick() {
    if (!mounted || !TickerMode.valuesOf(context).enabled) return;
    final app = WidgetsBinding.instance.lifecycleState;
    if (app == null || app == AppLifecycleState.resumed) liveRefresh();
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }
}
