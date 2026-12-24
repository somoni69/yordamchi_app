import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/i18n/fallback_localizations.dart';
import 'core/i18n/i18n.dart';
import 'core/push/push_service.dart';
import 'core/realtime/realtime.dart';
import 'core/theme/app_theme.dart';
import 'data/models/chat.dart';
import 'features/chat/chat_controller.dart';
import 'features/orders/orders_providers.dart';
import 'router.dart';
import 'shared/widgets/toast.dart';

/// После «Отправить» клиент сам переходит в чат или на страницу заказа — ждём, не покажется ли «принят» уже там.
const Duration _acceptedDelay = Duration(milliseconds: 1500);

/// Текст тоста для входящего сообщения чата, пока клиент на другой вкладке.
String chatToastText(ChatMessage m, Translator t) {
  final text = (m.text ?? '').trim();
  if (text.isNotEmpty) return text;
  if (m.meta?.isSelection == true) return t.t('chat.selectionReady');
  if (m.attachments.any((a) => a.isAudio)) return t.t('app.account.chat.voiceFromOperator');
  return t.t('app.account.chat.newMessage');
}

class YordamchiApp extends ConsumerStatefulWidget {
  const YordamchiApp({super.key});

  @override
  ConsumerState<YordamchiApp> createState() => _YordamchiAppState();
}

class _YordamchiAppState extends ConsumerState<YordamchiApp> {
  StreamSubscription<PushMessage>? _pushSub;
  StreamSubscription<ChatMessage>? _chatSub;
  late final RealtimeService _realtime = ref.read(realtimeProvider);
  bool _wasConnected = false;
  Timer? _acceptedTimer;

  /// Связь вернулась: что изменилось в заказах и чате, пока сокета не было, событием уже не придёт.
  void _onConnection() {
    if (!_realtime.connected.value) return;
    if (_wasConnected) {
      ref.invalidate(myOrdersProvider);
      ref.invalidate(chatControllerProvider);
      ref.read(reconnectProvider.notifier).bump();
    }
    _wasConnected = true;
  }

  @override
  void initState() {
    super.initState();
    final router = ref.read(routerProvider);
    final push = ref.read(pushServiceProvider);
    // Тап по push → заказ / чат.
    push.attachRouter((location) => router.push(location));
    // Push на переднем плане — тостом.
    _pushSub = push.foregroundMessages.listen((m) {
      final text = m.body ?? m.title;
      if (text != null && text.isNotEmpty) showGlobalToast(text);
    });
    // Сообщение оператора по сокету, пока клиент на другой вкладке — счётчик + тост (ТЗ v2).
    _realtime.connected.addListener(_onConnection);
    _chatSub = _realtime.chatMessage.listen((m) {
      if (m.isMine || (m.meta?.isRequest == true && m.meta?.isAddress != true)) return;
      if (_inChat(router)) return;
      final meta = m.meta;
      // Отменил сам: ни тоста, ни цифры на «Чате» — в чате останется строка «Вы отменили заказ».
      if (meta?.isCancelledByClient == true) return;
      // Сам подтвердил только что — «Заказ №… подтверждён» уже на экране.
      if (meta?.isConfirmed == true && ref.read(confirmedHereProvider).contains(meta?.orderId)) return;
      // «Список принят» — не ответ оператора: одна строка, без счётчика на «Чате».
      if (meta?.kind == 'autoreply' && (meta?.event ?? '').isNotEmpty && (meta?.orderId ?? '').isNotEmpty) {
        _acceptedTimer?.cancel();
        _acceptedTimer = Timer(_acceptedDelay, () => _showAccepted(router, meta!));
        return;
      }
      ref.read(chatUnreadCountProvider.notifier).increment();
      if (meta?.isConfirmed == true) {
        showGlobalToast(ref.read(translatorProvider).t('order.confirmedLine', {'n': meta?.number ?? ''}), oneLine: true);
        return;
      }
      showGlobalToast(chatToastText(m, ref.read(translatorProvider)));
    });
  }

  static String _path(GoRouter router) {
    final matches = router.routerDelegate.currentConfiguration;
    return matches.isEmpty ? '' : matches.last.matchedLocation;
  }

  /// Открыт чат: вкладка или экран поверх вкладок.
  bool _inChat(GoRouter router) => _path(router) == AppRoutes.chat() || ref.read(chatActiveProvider);

  /// Только если клиент ушёл и из чата, и со страницы этого заказа.
  void _showAccepted(GoRouter router, ChatMeta meta) {
    if (!mounted || _inChat(router) || _path(router) == AppRoutes.order(meta.orderId!)) return;
    final key = meta.event == 'added' ? 'addition.added' : 'chat.listAccepted';
    showGlobalToast(ref.read(translatorProvider).t(key, {'n': meta.number ?? ''}), oneLine: true);
  }

  @override
  void dispose() {
    _acceptedTimer?.cancel();
    _pushSub?.cancel();
    _chatSub?.cancel();
    _realtime.connected.removeListener(_onConnection);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final lang = ref.watch(localeProvider);
    final translator = ref.watch(translatorProvider);
    // Держим живыми фоновые сервисы.
    ref.watch(realtimeProvider);
    ref.watch(pushServiceProvider);

    return MaterialApp.router(
      title: translator.t('brand.name'),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      routerConfig: router,
      scaffoldMessengerKey: rootScaffoldMessengerKey,
      locale: lang.locale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) => TranslatorScope(
        translator: translator,
        lang: lang,
        child: _StatusBarFrame(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}

/// Лаписная полоса под статус-баром (на iOS статус-бар не красится — рисуем сами),
/// ниже — приложение на бумажном фоне без верхнего отступа.
class _StatusBarFrame extends StatelessWidget {
  const _StatusBarFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: appOverlayStyle,
      child: ColoredBox(
        color: AppColors.paper,
        child: Column(
          children: [
            Container(height: top, color: AppColors.lapis),
            Expanded(
              child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
            ),
          ],
        ),
      ),
    );
  }
}
