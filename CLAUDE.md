# Ёрдамчи.тч — Flutter-приложение покупателя

## Дизайн: не придумывать новый стиль

Перед **любой** правкой интерфейса (экраны, кнопки, иконки, шрифты, анимации, шторки) прочитай **[docs/DESIGN.md](docs/DESIGN.md)** и следуй ему. Это утверждённый заказчиком стиль.

Главное из него:
- Шрифт только Inter. Заголовки только `AppText.pageTitle`, `sectionTitle`, `cardTitle` и `groupLabel`, размеры руками не задаются.
- Кнопки только `AppButton` и `AppIconButton`, размеры по правилу:
  - lg — на всю ширину;
  - md — в пустых экранах и в парах кнопок;
  - sm — внутри карточек.
- Иконки — фирменные 3D (`Icon3D`, `BrandIcon`) из генератора `tool/icons3d/make_icons3d.py`. Линейные Lucide только для служебных глифов.
- Модалки и подтверждения — шторка снизу: `showAppBottomSheet` или `showConfirmDialog`. `AlertDialog` не использовать.
- Цвета, радиусы, отступы и анимации только из токенов `lib/core/theme/app_theme.dart` (`AppColors`, `AppRadii`, `AppMotion` и т.д.).
- Тексты всегда в ru **и** tg (`assets/i18n/app_*_{ru,tg}.json`).
- Линий под шапками, двойных рамок и дублей пунктов меню нет.

Если просьба заказчика расходится с docs/DESIGN.md, делай как просит заказчик, затем обнови docs/DESIGN.md.

## Работа с проектом

- Flutter лежит в `C:\flutter\bin`. В bash нужно сначала выполнить `export PATH=/c/flutter/bin:$PATH`.
- Перед сдачей: `flutter analyze` без замечаний, `flutter test` зелёный.
- Плавность проверяется в release-сборке (`flutter run --release`), debug на эмуляторе тормозит всегда.
- Архитектура описана в [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), токены в [docs/design_tokens.md](docs/design_tokens.md), API в [docs/api_contract.md](docs/api_contract.md).
