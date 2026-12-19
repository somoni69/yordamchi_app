import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/i18n/fallback_localizations.dart';
import 'core/i18n/i18n.dart';
import 'core/push/push_service.dart';
import 'core/realtime/realtime.dart';
import 'core/theme/app_theme.dart';
import 'data/models/chat.dart';
import 'features/chat/chat_controller.dart';
import 'router.dart';
import 'shared/widgets/toast.dart';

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
    _chatSub = ref.read(realtimeProvider).chatMessage.listen((m) {
      if (m.isMine || (m.meta?.isRequest == true && m.meta?.isAddress != true)) return;
      if (ref.read(chatActiveProvider)) return;
      ref.read(chatUnreadCountProvider.notifier).increment();
      showGlobalToast(chatToastText(m, ref.read(translatorProvider)));
    });
  }

  @override
  void dispose() {
    _pushSub?.cancel();
    _chatSub?.cancel();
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
