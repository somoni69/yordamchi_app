import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/audio/voice_service.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/cart/cart_controller.dart';
import 'package:yordamchi/features/catalog/product_screen.dart';
import 'package:yordamchi/features/chat/chat_widgets.dart';
import 'package:yordamchi/features/chat/voice_tile.dart';
import 'package:yordamchi/shared/widgets/widgets.dart';

import 'account_test_utils.dart';

/// 9-я проверка, задание 32 (№101–105): язык корзины и «Подборки», плеер, узкие экраны.
class _Api extends ApiClient {
  _Api(super.store);

  final List<String> log = [];

  @override
  Future<dynamic> request(
    String method,
    String path, {
    Object? body,
    Map<String, dynamic>? query,
    bool anonymous = false,
    bool requireSession = false,
    CancelToken? cancelToken,
  }) async {
    log.add('$method $path ${query?['lang']}');
    return <String, dynamic>{'id': 'o1', 'status': 'AWAITING_CLIENT'};
  }
}

class _Voice extends VoicePlayerController {
  @override
  VoicePlaybackState build() => const VoicePlaybackState(url: '/a.m4a', playing: true, duration: Duration(seconds: 20));
}

class _Cart extends CartController {
  @override
  List<CartLine> build() => [CartLine(product: _product, quantity: 13.5)];
}

final _product = Product.fromJson({
  'id': 'p1', 'slug': 'p1', 'name': 'Картошка', 'price': 6, 'unit': 'KG', 'isWeighted': true, 'inStock': true, 'isActive': true,
});

void main() {
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      inter.addFont(rootBundle.load('assets/fonts/Inter-$f.ttf'));
    }
    await inter.load();
  });

  test('order check: every answer is asked in the language of the app', () async {
    final env = await TestEnv.create(session: true, lang: 'tg');
    final api = _Api(env.store);
    final repo = ListsRepo(api);
    await repo.setItemQty('t', 'i', 2);
    await repo.removeItem('t', 'i');
    await repo.addItem('t', 'p');
    await repo.confirmSelection('t');
    await repo.cancelSelection('t');
    expect(api.log, hasLength(5));
    expect(api.log.map((l) => l.split(' ').last).toSet(), {api.lang});
  });

  testWidgets('chat: a cart order is shown in the language of the app, old ones as they are', (tester) async {
    useNarrowPhone(tester);
    ChatMessage msg(Map<String, dynamic>? meta) =>
        ChatMessage.fromJson({'id': 'm', 'direction': 'IN', 'author': 'CUSTOMER', 'text': 'Молоко — 2', 'meta': meta, 'createdAt': '2026-12-24T05:00:00Z'});
    final cart = msg({'kind': 'cart', 'texts': {'ru': 'Молоко — 2', 'tg': 'Шир — 2'}});
    for (final (lang, m, text) in [('tg', cart, 'Шир — 2'), ('ru', cart, 'Молоко — 2'), ('tg', msg(null), 'Молоко — 2')]) {
      final env = await TestEnv.create(lang: lang);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(env.app(Scaffold(body: ChatBubble(message: m))));
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('voice: the bar rewinds the record that is playing, and only it', (tester) async {
    final env = await TestEnv.create();
    await tester.pumpWidget(
      env.app(
        const Scaffold(body: Column(children: [VoiceTile(url: '/a.m4a', duration: 20), VoiceTile(url: '/b.m4a', duration: 7)])),
        overrides: [voicePlayerProvider.overrideWith(_Voice.new)],
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final box = ProviderScope.containerOf(tester.element(find.byType(VoiceTile).first));
    expect(find.text('0:07'), findsOneWidget); // длина видна до нажатия
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('voice-bar')).first));
    await tester.pump();
    expect(box.read(voicePlayerProvider).position.inSeconds, inInclusiveRange(9, 10));
    await tester.tapAt(tester.getCenter(find.byKey(const ValueKey('voice-bar')).last) + const Offset(40, 0));
    await tester.pump();
    expect(box.read(voicePlayerProvider).url, '/a.m4a');
    expect(box.read(voicePlayerProvider).position.inSeconds, inInclusiveRange(9, 10));
  });

  for (final width in [280.0, 320.0, 360.0]) {
    testWidgets('product bar and card at ${width.toInt()}px: "13,5 кг" and the label are whole', (tester) async {
      tester.view.physicalSize = Size(width * 2, 1300);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      for (final (lang, label) in [('ru', 'В корзине'), ('tg', 'Дар сабад')]) {
        final env = await TestEnv.create(lang: lang);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          env.app(
            const ProductScreen(slug: 'p1'),
            overrides: [productProvider('p1').overrideWith((ref) async => _product), cartProvider.overrideWith(_Cart.new)],
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final text = tester.getRect(find.text(label));
        expect(text.height, lessThan(30), reason: 'в одну строку');
        expect(text.right, lessThan(width));
        final stepper = tester.getRect(find.byType(QuantityStepper));
        expect(stepper.bottom <= text.top, width == 280);

        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          env.app(
            Scaffold(
              body: Center(
                child: SizedBox(
                  width: (width - 42) / 2,
                  child: ProductCard(product: _product, quantity: 13.5, onQuantityChanged: (_) {}),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final plus = tester.getRect(find.byIcon(LucideIcons.plus));
        expect(plus.right, lessThan(tester.getRect(find.byType(ProductCard)).right));
      }
    });
  }
}
