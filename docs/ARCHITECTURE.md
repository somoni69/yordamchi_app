# Yordamchi customer app — architecture & conventions

Flutter 3.50 / Dart 3.14. iOS 15+, Android 8+ (minSdk 26). Package name `yordamchi`, org `tj.yordamchi`.

## Must-know
- **Material import is `package:material_ui/material_ui.dart`** (`package:flutter/material.dart` is deprecated in this SDK). Cupertino/widgets/services imports from `package:flutter/...` are fine.
- Spec docs: `docs/api_contract.md` (API), `docs/web_flows.md` (screens & behaviour), `docs/design_tokens.md` (visual), ТЗ section 04. The web app (`C:\Users\Farzod\WeBrand-projects\yordamchi\apps\web\src`) is the reference implementation — mirror its flows and texts.
- All UI texts come from `assets/i18n/{ru,tg}.json` via `context.t('key', {vars})`. App-only strings go to `assets/i18n/app_ru.json` / `app_tg.json` (merged over web dicts, keys prefixed `app.`). Never hard-code Russian in widgets.
- Money is somoni as `double` (API decimal numbers). Format only through `core/format`.
- State: Riverpod 3 (`flutter_riverpod`), prefer `Notifier`/`AsyncNotifier`/`FutureProvider` without codegen. Navigation: `go_router`. HTTP: `dio`.
- API base URL via `--dart-define=API_URL=...` (default `https://api-production-8e9ad4cf.up.railway.app`); `/api` is appended in code.
- Lints: `flutter analyze` must be clean.

## Layout
```
lib/
  main.dart                 bootstrap (ProviderScope, init storage, i18n, push)
  app.dart                  MaterialApp.router, theme, locale
  router.dart               go_router: StatefulShellRoute (Home, Chat, Catalog, Cart, Profile) + full-screen routes
  core/
    config.dart             Env (API_URL), constants
    api/api_client.dart     Dio, headers (X-Client-Platform), Bearer, 401→refresh single-flight→retry, ApiException
    api/session.dart        SessionStore (flutter_secure_storage: access, refresh; profile JSON), sessionProvider
    i18n/                   Translator (JSON dicts, dotted keys, {var}, plurals ru), localeProvider, context.t extension
    theme/                  AppColors, AppText, AppTheme, AppRadii, shadows
    format/format.dart      money, qty, unitLabel, phoneMask/phoneValid, dateTime/timeOnly (UTC+5)
    realtime/realtime.dart  socket_io_client /client namespace, streams orderChanged / chatMessage
    realtime/live_refresh.dart  LiveRefresh mixin: open screen re-reads itself every 20 s and on resume
    push/push_service.dart  firebase_messaging (graceful no-op if Firebase not configured), register /me/devices, tap routing
  data/
    models/                 plain Dart classes with fromJson: CustomerProfile, Address, Product, Category, PromoItem,
                            OrderView, OrderItem, TimelineStep, OrderListItem, ChatMessage, PublicSettings, CartLine
    repositories/           AuthRepo, CatalogRepo, ListsRepo(OrdersRepo+Selections), CartRepo, ProfileRepo, ChatRepo, SettingsRepo
  shared/widgets/           AppButton(variants/sizes), AppTextField, AppBadge(tones), StatusBadge, QuantityStepper,
                            ProductCard, OrderTimeline, AppBottomSheet, LogoMark, AtlasBand, EmptyState, AsyncValueView,
                            NetImage, SectionTitle, toast helper
  features/
    auth/      otp_form.dart (reusable widget), login_screen.dart
    home/      home_screen.dart, list_note.dart (send list), list_draft.dart (shared draft + repeated order), contact_sheet.dart
    catalog/   catalog_screen.dart, category_products_screen.dart, product_screen.dart, search
    cart/      cart_screen.dart, cart_controller.dart
    orders/    orders_screen.dart (history), order_screen.dart (tracking/waiting), repeat_order.dart, addition_sheet.dart (add to the open order or new),
               extra_card.dart (goods added after confirmation), delivery_time.dart, cancel_order.dart
    selection/ selection_screen.dart (review + checkout), product_chooser.dart
    profile/   profile_screen.dart, addresses_screen.dart, info_page_screen.dart
    chat/      chat_screen.dart, cancel_intent.dart (copy of the server rule `cancel-intent.ts`, keep in step)
```

## Routes
`/` home (list field, `?add=`) · `/messages` chat tab · `/blank` redirects to `/` · `/catalog` · `/catalog/:slug` (category) · `/product/:slug` · `/cart` · `/orders` · `/orders/:id` · `/s/:token` (selection) · `/profile` · `/profile/addresses` · `/login?next=` · `/chat` · `/info/:slug`.
Bottom nav tabs: Home («Бланк»), Chat (unread badge), Catalog, Cart (badge with count), Profile (+ orders, requests). `/chat` opens the chat above the tabs.

## Session model
App start: load tokens; if none, lazily create guest (`ensureSession()`) before first authed call. `sessionProvider` exposes `CustomerProfile?` (isGuest). Login = OTP verify with guest bearer. Logout: DELETE device, POST /auth/logout, clear, create nothing until needed.
