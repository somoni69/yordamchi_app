import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yordamchi/core/i18n/i18n.dart';

/// Название магазина (решение владельца 25.12.2026): ru «Ёрдамчи.тч», tg «Ёрдамчӣ.тч».
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('brand name has its own spelling in each language', () async {
    final dicts = await Dictionaries.load();
    expect(dicts.translator(AppLang.ru).t('brand.name'), 'Ёрдамчи.тч');
    expect(dicts.translator(AppLang.tg).t('brand.name'), 'Ёрдамчӣ.тч');
    expect(dicts.translator(AppLang.ru).t('chat.assistant'), 'Ёрдамчи');
    expect(dicts.translator(AppLang.tg).t('chat.assistant'), 'Ёрдамчӣ');
  });

  test('old and mixed spellings are gone; the icon label follows the phone language', () {
    String read(String p) => File(p).readAsStringSync();
    final dicts = Directory('assets/i18n').listSync().whereType<File>();
    for (final f in dicts) {
      final text = f.readAsStringSync();
      expect(text, isNot(contains('Ердамч')), reason: f.path);
      expect(text, isNot(contains(f.path.contains('tg') ? 'Ёрдамчи' : 'Ёрдамчӣ')), reason: f.path);
    }
    expect(read('android/app/src/main/AndroidManifest.xml'), contains('android:label="@string/app_name"'));
    expect(read('android/app/src/main/res/values/strings.xml'), contains('>Ёрдамчи<'));
    expect(read('android/app/src/main/res/values-tg/strings.xml'), contains('>Ёрдамчӣ<'));
    expect(read('ios/Runner/ru.lproj/InfoPlist.strings'), contains('"Ёрдамчи"'));
    expect(read('ios/Runner/tg.lproj/InfoPlist.strings'), contains('"Ёрдамчӣ"'));
  });
}
