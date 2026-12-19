import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yordamchi/data/models/models.dart';
import 'package:yordamchi/features/profile/addresses_screen.dart';
import 'package:yordamchi/features/profile/info_page_screen.dart';
import 'package:yordamchi/features/profile/profile_screen.dart';

import 'account_test_utils.dart';

void main() {
  testWidgets('ProfileScreen without session: greeting, guest box, OTP form', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create();
    await tester.pumpWidget(env.app(const ProfileScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('салом'), findsNothing);
    expect(find.text('Номер телефона'), findsNothing); // компактная форма: без подписи над полем
    expect(find.text('Подтвердите номер телефона'), findsOneWidget);
    expect(find.text('Получить код'), findsOneWidget);
    // Язык — не на странице, а в шторке «Настройки» (последний пункт меню).
    expect(find.text('Русский'), findsNothing);
    // Нет сессии → ни выхода, ни удаления, ни адресов.
    expect(find.text('Выйти'), findsNothing);
    expect(find.text('Удалить аккаунт'), findsNothing);
    expect(find.text('Мои адреса'), findsNothing);
    expect(find.text('Мои заказы'), findsOneWidget);
    expect(find.text('Чат с оператором'), findsNothing); // чат — главная вкладка, дубля в профиле нет
    // Доставка, политика и оферта — одним пунктом «Условия и документы».
    expect(find.text('Доставка и оплата'), findsNothing);
    expect(find.text('Условия и документы'), findsOneWidget);
    await openSettings(tester, 'Условия и документы');
    expect(find.text('Доставка и оплата'), findsOneWidget);
    expect(find.text('Вакансии'), findsOneWidget);
    expect(find.text('Оферта'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.text('Оферта'))).pop();
    await tester.pumpAndSettle();
    // Контакты магазина из /settings/public (включая часы работы).
    expect(find.text('Контакты'), findsOneWidget); // только заголовок блока, без дубля в «Помощи»
    expect(find.text('Часы работы'), findsOneWidget);
    expect(find.text('Ежедневно 08:00–22:00'), findsOneWidget);
    expect(find.text('Telegram'), findsOneWidget);
    expect(find.text('@yordamchi'), findsOneWidget);

    await openSettings(tester, 'Настройки');
    expect(find.text('Русский'), findsOneWidget);
    expect(find.text('Тоҷикӣ'), findsOneWidget);
    expect(find.text('О статусе заказов'), findsNothing); // без сессии уведомлений нет
    // Переключение языка прямо в шторке перерисовывает её.
    await tester.tap(find.text('Тоҷикӣ'));
    await tester.pumpAndSettle();
    expect(find.text('Танзимот'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ProfileScreen guest session still shows OTP form', (tester) async {
    useNarrowPhone(tester);
    final guest = CustomerProfile.fromJson({...sampleCustomer, 'isGuest': true, 'phone': null, 'phoneFormatted': '', 'name': null});
    final env = await TestEnv.create(profile: guest, session: true);
    await tester.pumpWidget(env.app(const ProfileScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Подтвердите номер телефона'), findsOneWidget);
    expect(find.text('Получить код'), findsOneWidget);
    expect(find.text('Мои адреса'), findsOneWidget);
    expect(find.text('О статусе заказов'), findsNothing);
    await openSettings(tester, 'Настройки');
    expect(find.text('О статусе заказов'), findsOneWidget);
    expect(find.text('Удалить аккаунт'), findsNothing);
  });

  testWidgets('ProfileScreen logged in: name, phone, toggles, logout, delete (tg)', (tester) async {
    useNarrowPhone(tester);
    final env = await TestEnv.create(profile: CustomerProfile.fromJson(sampleCustomer), session: true, lang: 'tg');
    await tester.pumpWidget(env.app(const ProfileScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('салом, Фарход'), findsNothing); // приветствие над заголовком убрано
    expect(find.text('Утоқи шахсӣ'), findsOneWidget);
    expect(find.text('Гирифтани рамз'), findsNothing);
    expect(find.text('Фарход'), findsOneWidget); // имя в компактной карточке
    expect(find.text('Нигоҳ доштан'), findsNothing); // без поля и кнопки на странице
    await tester.tap(find.text('Фарход'));
    await tester.pumpAndSettle();
    expect(find.text('Иваз кардани ном'), findsWidgets); // шторка редактирования имени
    expect(find.text('Нигоҳ доштан'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.text('Нигоҳ доштан'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('+992 90 123 45 67'), findsOneWidget);
    expect(find.text('Суроғаҳои ман'), findsOneWidget);
    expect(find.text('Рудаки 10, кв 5'), findsOneWidget);
    expect(find.text('Баромадан'), findsOneWidget);
    expect(find.text('Нест кардани аккаунт'), findsOneWidget);
    expect(find.text('Дар бораи ҳолати фармоишҳо'), findsNothing);
    await openSettings(tester, 'Танзимот');
    expect(find.text('Дар бораи ҳолати фармоишҳо'), findsOneWidget);
    expect(find.text('Дар бораи аксияҳо'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AddressesScreen lists addresses with default badge', (tester) async {
    useNarrowPhone(tester, height: 800);
    final p = CustomerProfile.fromJson({
      ...sampleCustomer,
      'addresses': [
        {'id': 'a1', 'text': 'Рудаки 10, кв 5', 'isDefault': true},
        {'id': 'a2', 'text': 'Сомони 33', 'isDefault': false},
      ],
    });
    final env = await TestEnv.create(profile: p, session: true);
    await tester.pumpWidget(env.app(const AddressesScreen()));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Рудаки 10, кв 5'), findsOneWidget);
    expect(find.text('Сомони 33'), findsOneWidget);
    expect(find.text('Основной'), findsOneWidget);
    expect(find.byTooltip('Сделать основным'), findsOneWidget);
    expect(find.byTooltip('Удалить адрес'), findsNWidgets(2));
  });

  test('parseInfoBody: headings, bullets, paragraphs, html stripped', () {
    final blocks = parseInfoBody(
      '## Доставка\n\nПривезём за 2 часа.\nОплата курьеру.\n\n- наличными\n- переводом\n\n<p>Тел: <b>+992</b>&nbsp;90</p>',
    );
    expect(blocks.map((b) => b.kind).toList(), [
      InfoBlockKind.heading,
      InfoBlockKind.paragraph,
      InfoBlockKind.bullets,
      InfoBlockKind.paragraph,
    ]);
    expect(blocks[0].lines, ['Доставка']);
    expect(blocks[1].lines, ['Привезём за 2 часа.', 'Оплата курьеру.']);
    expect(blocks[2].lines, ['наличными', 'переводом']);
    expect(blocks[3].lines, ['Тел: +992 90']);
  });
}

/// Открыть шторку настроек из меню профиля.
Future<void> openSettings(WidgetTester tester, String label) async {
  final row = find.text(label);
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}
