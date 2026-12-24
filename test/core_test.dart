import 'package:flutter_test/flutter_test.dart';
import 'package:yordamchi/core/format/format.dart';
import 'package:yordamchi/core/i18n/translator.dart';
import 'package:yordamchi/data/models/models.dart';

const nb = ' ';

void main() {
  group('format', () {
    test('money', () {
      expect(money(1234.5), '1${nb}234,50 сом.');
      expect(money(1234.5, 'tg'), '1${nb}234,50 сомонӣ');
      expect(money(12), '12 сом.');
      expect(money(1000000), '1${nb}000${nb}000 сом.');
      expect(money(null), '0 сом.');
      expect(money(0.5), '0,50 сом.');
    });

    test('qty & units', () {
      expect(qty(1.5, 'KG'), '1,5 кг');
      expect(qty(2, 'PCS'), '2 шт');
      expect(qty(2, 'PCS', 'tg'), '2 дона');
      expect(qty(0.125, 'L'), '0,125 л');
      expect(unitLabel('PACK', 'tg'), 'қуттӣ');
      expect(unitLabel('BAG'), 'меш.');
      expect(unitLabel('BAG', 'tg'), 'халта');
      expect(unitLabel('M2'), 'м²');
      expect(unitLabel('M3', 'tg'), 'м³');
      expect(unitLabel('TON'), 'т');
      expect(unitLabel('M'), 'м');
      expect(unitLabel('XYZ'), 'XYZ');
      expect(qtyStep(false, Units.bag), 1);
      expect(qtyStep(false, Units.m2), 0.5);
      expect(qtyStep(false, Units.ton), 0.5);
      expect(qtyMin(false, Units.m), 0.5);
    });

    test('groupBySection preserves section order and puts unknown last', () {
      const sections = [
        AppSection(id: 's1', slug: 'produkty', name: 'Продукты', kind: SectionKind.goods),
        AppSection(id: 's2', slug: 'stroy', name: 'Стройматериалы', kind: SectionKind.goods, truckDelivery: true),
      ];
      final items = [
        (id: 'a', sid: 's2'),
        (id: 'b', sid: null),
        (id: 'c', sid: 's1'),
        (id: 'd', sid: 's2'),
      ];
      final groups = groupBySection(
        items: items,
        sections: sections,
        itemSectionId: (i) => i.sid,
        sectionId: (s) => s.id,
      );
      expect(groups.length, 3);
      expect(groups[0].section?.id, 's1');
      expect(groups[0].items.map((e) => e.id), ['c']);
      expect(groups[1].section?.id, 's2');
      expect(groups[1].items.map((e) => e.id), ['a', 'd']);
      expect(groups[2].section, isNull);
      expect(groups[2].items.map((e) => e.id), ['b']);
    });

    test('phone', () {
      expect(phoneMask('901234567'), '+992 90 123 45 67');
      expect(phoneMask('+992 90 123'), '+992 90 123');
      expect(phoneMask('992901234567999'), '+992 90 123 45 67999'); // лишнее видно, а не отрезано молча
      expect(phoneMask('+992 +992901234567'), '+992 90 123 45 67');
      expect(phoneMask('992001122'), '+992 99 200 11 22');
      expect(phoneMask('+99'), '+99');
      expect(phoneMask(''), '+992');
      expect(phoneValid('+992 90 123 45 67'), isTrue);
      expect(phoneValid('+992 90 123 45'), isFalse);
      expect([phoneMissing('+992 '), phoneMissing('+992 90 123'), phoneMissing('+992 90 123 45 67'), phoneMissing('+992 90 123 45 678')], [9, 4, 0, -1]);
    });

    test('dates in Dushanbe (UTC+5)', () {
      expect(dateTime('2026-12-05T09:30:00Z'), '5 декабря, 14:30');
      expect(dateTime('2026-12-05T09:30:00Z', 'tg'), '5 декабр, 14:30');
      expect(dateOnly('2026-11-30T10:00:00Z', 'tg'), '30 ноябр');
      expect(timeOnly('2026-12-05T21:05:00Z'), '02:05');
      expect(dateTime(null), '');
    });

    test('formatWorkHours groups consecutive days and daily', () {
      const ruDays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
      final allWeek = [for (var d = 0; d < 7; d++) (day: d, enabled: true, open: '08:00', close: '22:00')];
      expect(formatWorkHours(allWeek, dailyLabel: 'Ежедневно', dayNames: ruDays), ['Ежедневно 08:00–22:00']);

      final monSat = [
        for (var d = 1; d <= 6; d++) (day: d, enabled: true, open: '08:00', close: '22:00'),
        (day: 0, enabled: false, open: '08:00', close: '22:00'),
      ];
      expect(formatWorkHours(monSat, dailyLabel: 'Ежедневно', dayNames: ruDays), ['Пн–Сб 08:00–22:00']);
    });
  });

  group('translator', () {
    final ru = {
      'cart': {
        'items': {'one': '{count} товар', 'few': '{count} товара', 'many': '{count} товаров'},
      },
      'otp': {'resendIn': 'Повторить через {s} с'},
      'only': {'ru': 'Только по-русски'},
    };
    final tg = {
      'cart': {
        'items': {'one': '{count} мол', 'few': '{count} мол', 'many': '{count} мол'},
      },
    };
    final tRu = Translator(lang: 'ru', primary: ru);
    final tTg = Translator(lang: 'tg', primary: tg, fallback: ru);

    test('russian plurals', () {
      expect(tRu.t('cart.items', {'count': 1}), '1 товар');
      expect(tRu.t('cart.items', {'count': 3}), '3 товара');
      expect(tRu.t('cart.items', {'count': 5}), '5 товаров');
      expect(tRu.t('cart.items', {'count': 11}), '11 товаров');
      expect(tRu.t('cart.items', {'count': 21}), '21 товар');
      expect(tRu.t('cart.items', {'count': 22}), '22 товара');
      expect(tRu.t('cart.items', {'count': 112}), '112 товаров');
      expect(tRu.t('cart.items', {'count': 1.5}), '1.5 товаров');
    });

    test('tajik uses one, falls back to ru, missing returns key', () {
      expect(tTg.t('cart.items', {'count': 5}), '5 мол');
      expect(tTg.t('only.ru'), 'Только по-русски');
      expect(tTg.t('no.such.key'), 'no.such.key');
    });

    test('interpolation', () {
      expect(tRu.t('otp.resendIn', {'s': 42}), 'Повторить через 42 с');
      expect(tRu.t('otp.resendIn'), 'Повторить через {s} с');
    });

    test('merge overlay', () {
      final merged = Translator.merge(ru, {
        'app': {'nav': {'home': 'Главная'}},
        'otp': {'extra': 'x'},
      });
      final t = Translator(lang: 'ru', primary: merged);
      expect(t.t('app.nav.home'), 'Главная');
      expect(t.t('otp.resendIn', {'s': 1}), 'Повторить через 1 с');
      expect(t.t('otp.extra'), 'x');
    });
  });
}
