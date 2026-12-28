import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderEditable;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yordamchi/core/api/api_client.dart';
import 'package:yordamchi/core/realtime/realtime.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/data/repositories/repositories.dart';
import 'package:yordamchi/features/requests/request_screen.dart';

import 'account_test_utils.dart';

/// 13-я проверка (28.12.2026): страница не прыгает, пока печатают список; «Заявка не найдена» — «она».
class _Lists extends ListsRepo {
  _Lists(super.api);

  @override
  Future<({int count, bool message})> countItems(String text) async => (count: 1, message: false);
}

class _Requests extends RequestsRepo {
  _Requests(super.api);

  @override
  Future<ServiceRequest> get(String id) async => throw const ApiException(404, 'нет');
}

void main() {
  for (final (height, keyboard) in [(780.0, 300.0), (640.0, 280.0), (640.0, 0.0)]) {
    testWidgets('list: the typed line is always visible and the page moves by a line at most ($height, keyboard $keyboard)', (tester) async {
      useNarrowPhone(tester, height: height);
      final env = await TestEnv.create();
      final sections = [for (var i = 0; i < 8; i++) AppSection.fromJson({'id': '$i', 'slug': '$i', 'name': 'Раздел $i', 'kind': 'GOODS'})];
      await tester.pumpWidget(env.homeApp(sections: sections, overrides: [listsRepoProvider.overrideWithValue(_Lists(ApiClient(env.store)))]));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
      addTearDown(tester.view.resetViewInsets);

      final field = find.byKey(const ValueKey('list-note-text'));
      final page = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      await tester.showKeyboard(field);
      await tester.pumpAndSettle();

      Rect caret() {
        final editable = tester.state<EditableTextState>(find.descendant(of: field, matching: find.byType(EditableText)));
        final RenderEditable box = editable.renderEditable;
        final r = box.getLocalRectForCaret(editable.textEditingValue.selection.extent);
        return r.shift(box.localToGlobal(Offset.zero));
      }

      void seen(String where) {
        final bar = find.byKey(const ValueKey('action-bar'));
        final bottom = math.min(height - keyboard, bar.evaluate().isEmpty ? height : tester.getRect(bar).top);
        expect(caret().top, greaterThanOrEqualTo(64 - 1), reason: '$where: под шапкой');
        expect(caret().bottom, lessThanOrEqualTo(bottom + 1), reason: '$where: закрыто снизу');
      }

      Future<void> put(String text, [int? at]) async {
        tester.testTextInput.updateEditingValue(TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at ?? text.length)));
        await tester.pumpAndSettle();
      }

      const line = 38.0;
      var text = '';
      var prev = page.pixels;
      for (var i = 1; i <= 20; i++) {
        await put(text += 'хлеб$i');
        seen('товар $i');
        await put(text += '\n');
        seen('пустая строка $i');
        // первый товар: место сразу под строку и закреплённую «Отправить»
        if (i > 1) expect((page.pixels - prev).abs(), lessThanOrEqualTo(line + 1), reason: 'сдвиг, товар $i');
        prev = page.pixels;
      }

      // правят строку в начале длинного списка
      final third = text.split('\n').take(3).join('\n').length;
      await put(text.replaceRange(third, third, '0'), third + 1);
      seen('третья строка');

      // вставили сразу длинный список
      await put('');
      await put([for (var i = 1; i <= 20; i++) 'рис$i'].join('\n'));
      seen('конец вставленного');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('request: not found speaks about the request, not the order', (tester) async {
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true);
    await tester.pumpWidget(
      env.app(
        const RequestScreen(id: 'r1'),
        overrides: [
          requestsRepoProvider.overrideWithValue(_Requests(ApiClient(env.store))),
          requestChangedStreamProvider.overrideWith((ref) => const Stream<RequestChangedEvent>.empty()),
          chatMessageStreamProvider.overrideWith((ref) => const Stream<ChatMessage>.empty()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Она открывается на том телефоне'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
