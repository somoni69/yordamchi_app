# Подготовка к публикации: Google Play и App Store

Идентификатор приложения (Android `applicationId` и iOS `PRODUCT_BUNDLE_IDENTIFIER`): **`tj.yordamchi.yordamchi`**  
Текущая версия: **`1.1.0+9`** (`pubspec.yaml`).  
Боевой API по умолчанию: `https://api-production-8e9ad4cf.up.railway.app` (можно переопределить через `--dart-define=API_URL=...`).

---

## 1. Google Play (Android)

### Что уже настроено
- `android/app/build.gradle.kts`:
  - `minSdk = 26`, `targetSdk = flutter.targetSdkVersion` (соответствует требованиям Google Play).
  - Включены R8-минификация (`isMinifyEnabled = true`), удаление неиспользуемых ресурсов (`isShrinkResources = true`) и `proguard-rules.pro`.
  - Release-подпись читается из `android/key.properties` (файл и `*.jks` добавлены в `.gitignore`).
- `android/app/src/main/AndroidManifest.xml`:
  - `android:allowBackup="false"` (защита `flutter_secure_storage` от повреждения ключей при восстановлении бэкапа).
  - `android:usesCleartextTraffic="false"` (только HTTPS).
  - `<uses-feature android:name="android.hardware.camera" android:required="false"/>`, `microphone` и `location.gps` с `android:required="false"` (не ограничивают устройства).
  - Разрешения `RECORD_AUDIO`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION` для голосовых сообщений и отправки местоположения в адресе.
  - `<queries>` для `https`, `tel`, `mailto`.
- Фирменная иконка приложения (`mipmap-*` + adaptive icon) уже добавлена.
- Удаление аккаунта (`DELETE /me`) реализовано в **Профиль → Удалить аккаунт**.

### Ключ подписи (ВАЖНО)
- Upload keystore лежит в `android/upload-keystore.jks`, реквизиты — в `android/key.properties`.
- **Обязательно сохраните резервную копию `android/upload-keystore.jks` и `android/key.properties` в безопасном хранилище** (менеджер паролей / защищённый диск). Эти файлы исключены из git; при потере ключа обновления в Google Play потребуют сброса upload key через поддержку.

### Сборка AAB для Google Play Console
```powershell
flutter build appbundle --release --dart-define=APP_VERSION=1.1.0
```
Готовый файл: `build/app/outputs/bundle/release/app-release.aab`.

### Push-уведомления (Firebase Cloud Messaging)
- Проект Firebase: **`yordamchi-tj-app`** (`Yordamchi`).
- Android: [google-services.json](android/app/google-services.json) добавлен, плагин `com.google.gms.google-services` подключён в `android/settings.gradle.kts` и `android/app/build.gradle.kts`.
- iOS: [GoogleService-Info.plist](ios/Runner/GoogleService-Info.plist) добавлен (в Xcode привязать к таргету `Runner` и включить capability **Push Notifications** + загрузить APNs-ключ `.p8` в Firebase Console → Cloud Messaging).
- **Бэкенд (Railway):** чтобы сервер начал реально отправлять FCM (вместо `[demo]`), нужно добавить переменную окружения `FCM_SERVICE_ACCOUNT_JSON` (ключ из Firebase Console → `yordamchi-tj-app` → Project Settings → Service accounts → Generate new private key).

### Данные для карточки в Google Play Console
- **Название (`ru-RU`, до 30 симв.):** `Ёрдамчи — Yordamchi`
- **Краткое описание (`ru-RU`, до 80 симв.):** `Доставка продуктов, стройматериалов и вызов мастеров по Душанбе через чат.`
- **Полное описание (`ru-RU`):** без блоков «Поиск: …», списков тегов и повторов ключевых слов (Google Play отклоняет их по Metadata policy):
  > Ёрдамчи — удобный сервис для заказа продуктов, товаров для дома, стройматериалов и вызова мастеров с доставкой по Душанбе.
  >
  > Как оформить заказ:
  > • Напишите в чат оператору, прикрепите фото рукописного списка покупок или отправьте голосовое сообщение.
  > • Или заполните бланк заказа и выберите нужные товары в каталоге.
  > • Оператор соберёт подборку с актуальными ценами и пришлёт её в чат. Вы сможете проверить каждую позицию, поменять количество или бренд, убрать лишнее и одобрить заказ одним нажатием.
  >
  > Что удобно в приложении:
  > • Данные вводятся один раз — имя, телефон и адреса сохраняются в профиле и автоматически подставляются в следующие заказы. Можно сохранить несколько адресов (дом, работа и др.) с ориентиром и точкой на карте.
  > • Повтор прошлого заказа в одно нажатие из чата или истории.
  > • Прозрачные статусы — видно, когда заказ собирают и когда курьер уже в пути.
  > • Отдельный раздел заявок на услуги мастеров (сантехник, электрик, ремонт и сборка).
  > • Интерфейс на русском и таджикском языках.
  > • Оплата при получении — наличными или переводом курьеру.
- **Категория:** Покупки (Shopping) / Еда и напитки
- **Data Safety (Безопасность данных):**
  - Собираемые данные: Имя, номер телефона, физический адрес, фото (списки покупок и заявки), аудиозаписи (голосовые сообщения в чат, по желанию), приблизительное/точное местоположение (кнопка «Отправить моё местоположение», по желанию) — только для функциональности приложения, шифруются при передаче (HTTPS), не передаются третьим лицам для рекламы.
  - Удаление аккаунта: доступно внутри приложения (**Профиль → Удалить аккаунт**).
- **Политика конфиденциальности:** ссылка на страницу `/info/privacy` боевого сайта.

---

## 2. App Store (iOS)

### Что уже настроено
- `ios/Runner.xcodeproj/project.pbxproj`:
  - `PRODUCT_BUNDLE_IDENTIFIER = tj.yordamchi.yordamchi`
  - `IPHONEOS_DEPLOYMENT_TARGET = 15.0`
  - `TARGETED_DEVICE_FAMILY = 1` (только iPhone: интерфейс рассчитан на телефон)
  - `DEVELOPMENT_TEAM = 9NARDW5236` (Apple Developer Individual: Mahmadsaid Boboev)
  - Automatic signing, `CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements`
  - `PrivacyInfo.xcprivacy`, `GoogleService-Info.plist` и `InfoPlist.strings` в Copy Bundle Resources
- `ios/Runner/Info.plist`:
  - `CFBundleDisplayName = Ёрдамчи` (в `tg.lproj` — `Ёрдамчӣ`, в `en.lproj` — `Yordamchi`)
  - `ITSAppUsesNonExemptEncryption = false` (не требуется ручной Export Compliance при загрузке)
  - `CFBundleLocalizations = [ru, tg]`
  - Только портретная ориентация
  - `LSApplicationQueriesSchemes` (`https`, `http`, `tel`, `mailto`, `tg`, `whatsapp`, `instagram`)
  - `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription`
  - Геолокация только when-in-use: ключ Always нужен App Store, потому что `geolocator` ссылается на `requestAlwaysAuthorization`; само приложение Always не запрашивает. Для SwiftPM-сборки: `BYPASS_PERMISSION_LOCATION_ALWAYS=1`
  - `UIBackgroundModes = [remote-notification]`
  - `FirebaseAppDelegateProxyEnabled = true`
- Локализованные purpose strings: `ios/Runner/{ru,tg,en}.lproj/InfoPlist.strings`
- `ios/Runner/Runner.entitlements` — Push Notifications (`aps-environment`)
- `ios/Runner/PrivacyInfo.xcprivacy` — Apple Privacy Manifest (required reason APIs + собираемые данные: имя, телефон, адрес, фото, аудио, геолокация, сообщения, device ID для push, история заказов; без трекинга)
- Иконка `AppIcon.appiconset/Icon-App-1024x1024@1x.png` без альфа-канала
- Скриншоты App Store: `store_assets/appstore/`
- `ios/ExportOptions.plist` — экспорт IPA для App Store Connect

### Сборка IPA
```bash
flutter pub get
cd ios && pod install && cd ..
BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa --release --dart-define=APP_VERSION=1.1.0 --export-options-plist=ios/ExportOptions.plist
```
Готовый файл: `build/ios/ipa/yordamchi.ipa`. Загрузка: **Transporter** или `xcrun altool` / Xcode Organizer.

### Что сделать в App Store Connect перед отправкой на ревью
1. Создать приложение с Bundle ID `tj.yordamchi.yordamchi` (SKU можно `yordamchi-ios`).
2. Загрузить IPA и дождаться обработки билда.
3. Заполнить карточку, Privacy Nutrition Labels, возрастной рейтинг, цену (бесплатно).
4. Вставить скриншоты из `store_assets/appstore/`.
5. Для ревью: приложение работает в гостевом режиме без SMS. Если ревьюер будет входить по номеру — указать рабочий тестовый номер и код в Review Notes (на проде `smsLogin` сейчас выключен, контакты магазина в `/settings/public` пустые).
6. В Firebase Console → Cloud Messaging загрузить APNs Auth Key `.p8` для `tj.yordamchi.yordamchi`.
7. В админке магазина заполнить телефон, адрес и email поддержки: сейчас в API они пустые.

### Тексты и поиск в App Store Connect (чтобы искалось и «Ёрдамчи», и «Yordamchi»)
- **Русский (`ru-RU`):**
  - **Название (Name, до 30 симв.):** `Ёрдамчи — Yordamchi`
  - **Подзаголовок (Subtitle, до 30 симв.):** `Продукты и товары по списку`
  - **Ключевые слова (Keywords, до 100 симв.):** `ёрдамчи,ердамчи,ердамчй,yordamchi,продукты,доставка,душанбе,стройматериалы,список,магазин`
- **Английский (`en-US`):**
  - **Name:** `Yordamchi — Ёрдамчи`
  - **Subtitle:** `Groceries & goods by your list`
  - **Keywords:** `yordamchi,ёрдамчи,ердамчи,grocery,delivery,dushanbe,tajikistan,shopping,list,materials`
- **URL политики конфиденциальности:** `https://yordamchi-green.vercel.app/ru/info/privacy`
- **URL поддержки:** `https://yordamchi-green.vercel.app`
- **Категория:** Shopping
- **Возрастной рейтинг:** 4+ (нет restricted content)
- **Цена:** бесплатно, оплата заказа при получении (наличные/перевод курьеру), без In-App Purchase

### App Privacy (Nutrition Labels)
Данные связаны с пользователем, не используются для трекинга, только App Functionality:
- Contact Info: Name, Phone Number, Physical Address
- User Content: Photos or Videos, Audio Data, Other User Content (списки, чат, заявки)
- Location: Precise Location (только по кнопке «Отправить моё местоположение»)
- Identifiers: Device ID (FCM token для push)
- Purchases: Purchase History (заказы)

Удаление аккаунта: **Профиль → Удалить аккаунт**.

### Review Notes (черновик)
```
Yordamchi is a grocery and household-goods ordering app for Dushanbe, Tajikistan.
The app works in guest mode: open the app, browse the catalog, send a shopping list in chat.
Login is optional and uses a Tajik phone number (+992).
Account deletion: Profile → Delete account.
Payments are cash/transfer on delivery; there are no in-app purchases.
Privacy policy: https://yordamchi-green.vercel.app/ru/info/privacy
```

