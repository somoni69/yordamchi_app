import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/audio/voice_service.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/features/chat/chat_screen.dart';

import 'package:yordamchi/features/orders/orders_providers.dart';

import 'account_test_utils.dart';

/// Как настоящий сервис: разрешение и старт занимают время, а после [dispose] записи нет.
class _SlowRecorder extends VoiceRecorderService {
  bool disposed = false;
  bool recording = false;

  @override
  Future<VoiceStartStatus> start() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (disposed) return VoiceStartStatus.failed;
    recording = true;
    return VoiceStartStatus.started;
  }

  @override
  Future<String?> stop() async => recording && !disposed ? 'no-such-dir/voice.m4a' : null;

  @override
  Future<void> cancel() async => recording = false;

  @override
  void dispose() => disposed = true;
}

/// Сервис записи живёт, пока открыт экран: иначе он удаляется, пока ждём разрешение на микрофон, и голос не записать.
void main() {
  late List<_SlowRecorder> made;
  setUp(() => made = []);

  final lifetime = voiceRecorderProvider.overrideWith((ref) {
    final r = _SlowRecorder();
    made.add(r);
    ref.onDispose(r.dispose);
    return r;
  });
  final noChat = chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty());

  Future<void> hold(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  testWidgets('list: the record starts, goes on and is kept after "Done"', (tester) async {
    useNarrowPhone(tester, height: 1400);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson({...sampleCustomer, 'onboarded': true}), session: true);
    await tester.pumpWidget(
      env.homeApp(
        overrides: [
          lifetime,
          noChat,
          chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true))),
          myOrdersProvider.overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final mic = find.byKey(const ValueKey('list-note-voice'));
    await tester.ensureVisible(mic);
    await tester.tap(mic);
    await hold(tester);
    expect(find.text('Готово'), findsOneWidget);
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('list-note-recorded')), findsOneWidget);
    expect(made, hasLength(1));
    expect(made.single.disposed, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
    expect(made.single.disposed, isTrue, reason: 'экран закрыт — микрофон свободен');
  });

  testWidgets('chat: the record starts and goes on', (tester) async {
    useNarrowPhone(tester, height: 900);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    await tester.pumpWidget(
      env.app(
        const ChatScreen(isRootTab: true),
        overrides: [lifetime, noChat, chatRepoProvider.overrideWithValue(FakeChatRepo(env.store, const ChatState(started: true)))],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-voice-btn')));
    await hold(tester);
    expect(find.byKey(const ValueKey('voice-send-btn')), findsOneWidget);
    expect(made, hasLength(1));
    expect(made.single.disposed, isFalse);
  });
}
