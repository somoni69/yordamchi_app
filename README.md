# Ердамчй.тч — мобильное приложение клиента (Flutter)

iOS 15+ / Android 8+, одна кодовая база. Раздел 04 ТЗ. Работает с API из монорепо `yordamchi` (`apps/api`).

## Запуск
```powershell
flutter pub get
flutter run                                                     # прод-API (Railway)
flutter run --dart-define=API_URL=http://10.0.2.2:3060          # локальный API из эмулятора Android
```
Для локального API выставьте `PUBLIC_URL` в `apps/api/.env` на адрес, доступный с устройства (иначе фото будут указывать на localhost). В демо-режиме SMS код входа показывается прямо в форме.

## Проверки
```powershell
flutter analyze
flutter test
flutter build apk --debug
```

## Документы
- `docs/ARCHITECTURE.md` — структура, соглашения (Material импортируется из `package:material_ui`)
- `docs/api_contract.md` — контракт API для приложения
- `docs/web_flows.md` — сценарии экранов (зеркало сайта)
- `docs/DESIGN.md` — **утверждённый стиль приложения: правила для UI (читать перед любой правкой интерфейса)**
- `docs/design_tokens.md` — дизайн-система
- Тексты: `assets/i18n/ru.json`, `tg.json` (из сайта) + оверлеи `app*_ru/tg.json`

## Что нужно до публикации
- Firebase: `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, плагин `com.google.gms.google-services` — без них push отключены (приложение работает).
- Иконки и сплэш сгенерированы из `assets/brand/logo.svg` (знак с сайта). Если заказчик даст финальный логотип — заменить PNG в `assets/brand/` и перегенерировать иконки Android (`mipmap-*`) и iOS (`AppIcon.appiconset`).
- Объёмные иконки — `assets/icons/3d` (генератор `tool/icons3d/make_icons3d.py`, превью `tool/icons3d/preview.png`).
- Шрифт Inter 4.1 встроен в приложение (`assets/fonts`, лицензия SIL OFL — `assets/fonts/OFL.txt`), из сети ничего не грузится.
- Подпись релизной сборки Android, команда/Bundle ID в Xcode.
