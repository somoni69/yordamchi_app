# Подготовка к публикации: Google Play и App Store

Идентификатор приложения (Android `applicationId` и iOS `PRODUCT_BUNDLE_IDENTIFIER`): **`tj.yordamchi.yordamchi`**  
Текущая версия: **`1.1.0+4`** (`pubspec.yaml`).  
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

## 2. App Store (iOS — для агента на macOS / Xcode)

### Что уже настроено
- `ios/Runner.xcodeproj/project.pbxproj`:
  - `PRODUCT_BUNDLE_IDENTIFIER = tj.yordamchi.yordamchi`
  - `IPHONEOS_DEPLOYMENT_TARGET = 15.0`
- `ios/Runner/Info.plist`:
  - `CFBundleDisplayName = Ердамчй`
  - `ITSAppUsesNonExemptEncryption = false` (не требуется ручной Export Compliance при загрузке)
  - `CFBundleLocalizations = [ru, tg]`
  - `LSApplicationQueriesSchemes` (`https`, `http`, `tel`, `mailto`, `tg`, `whatsapp`, `instagram`)
  - `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`
  - `UIBackgroundModes = [remote-notification]`
- `ios/Runner/PrivacyInfo.xcprivacy` — Apple Privacy Manifest (UserDefaults, FileTimestamp, SystemBootTime, DiskSpace; без трекинга).
- Иконка `AppIcon.appiconset/Icon-App-1024x1024@1x.png` без альфа-канала уже добавлена.

### Шаги на macOS перед загрузкой в App Store Connect
1. Открыть `ios/Runner.xcworkspace` в Xcode:
   - В **Runner → Signing & Capabilities** выбрать ваш Apple Developer **Team** (Automatically manage signing).
   - Убедиться, что `ios/Runner/PrivacyInfo.xcprivacy` добавлен в **Build Phases → Copy Bundle Resources** таргета `Runner`.
   - Если включаете push-уведомления: добавить `GoogleService-Info.plist` в `Runner` и capability **Push Notifications**.
2. Собрать и выгрузить IPA:
   ```bash
   cd ios && pod install && cd ..
   flutter build ipa --release --dart-define=APP_VERSION=1.1.0
   ```
3. Загрузить `build/ios/ipa/yordamchi.ipa` через **Xcode Organizer** или **Transporter** в App Store Connect.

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
- **URL поддержки:** `https://yordamchi-green.vercel.app` (Email: `info@yordamchi.tj`)

