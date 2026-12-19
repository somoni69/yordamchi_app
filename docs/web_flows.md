# Customer flows (mirror of yordamchi/apps/web) for the Flutter app

Web source: `C:\Users\Farzod\WeBrand-projects\yordamchi\apps\web\src` (pages/, features/, entities/, shared/). Read the referenced web file when implementing a screen.
Texts: `assets/i18n/ru.json`, `assets/i18n/tg.json` — verbatim web dictionaries (keys `a.b.c`, `{var}` placeholders, plurals as `{one,few,many}` chosen by `count` with Russian rules; Tajik always `one`; missing tg key → ru fallback).

## Login — features/otp/otp-form.tsx
1. Phone input prefilled `"+992 "`, mask `+992 XX XXX XX XX`; "Получить код" disabled until 12 digits. `POST /auth/otp/request {phone, lang}` → `{retryAfter, devCode?}`. On error with retryAfter still go to code step.
2. Code step: back link with phone; if devCode → banner `otp.demo` + code. Code numeric max 6, hint `otp.codeHint`. Optional name (`otp.name`) when askName. Resend countdown `otp.resendIn {s}` → `otp.resend`. With askName=false (inside checkout) auto-submit at 4 digits.
3. `POST /auth/otp/verify {phone, code, name?}` WITH current guest Bearer (merges guest profile). Save session, reconnect socket.

## Send list — features/submit-list/list-note.tsx (Home hero)
Lined note textarea (≤5000, `note.placeholder`), "Фото записки" up to 10 photos (camera/gallery) with remove, optional comment (≤500). Empty → `note.empty`. Submit: ensure guest session, `POST /lists` multipart (`text`, `comment`, `lang`, `photos` repeated) → go to order screen.

## Waiting (order status LIST_RECEIVED/PICKING)
Lapis banner with spinner `order.collecting` / `order.collectingText`; section `order.yourList` with raw listText (Caveat) + photos. Poll every 15 s (60 s otherwise) + socket `order:changed`. When AWAITING_CLIENT → apricot card `order.selectionReady` / `order.selectionReadyText {total}` → opens selection by `order.token`.

## Selection review + checkout — pages/selection/selection-page.tsx (the only checkout)
- `GET /selections/{token}`; error → `selection.notFoundTitle/Text`. If status != AWAITING_CLIENT → state screen `selection.state.cancelled|picking|confirmed {n}` (+ "open order" if isOwner).
- Header kicker `selection.kicker`, title `selection.title {n}`.
- Each item (≠REMOVED): «sourceLine», image, name, `money(price) / unit`, old price struck; weighted → scale icon + `selection.weightNote` (amber); `note` in lapis; QuantityStepper (step/min 0.5 weighted, else 1; at min minus = trash → remove); lineTotal; actions Заменить (chooser) / Убрать.
- Removed block `selection.removed` with Вернуть (restore). Not found block `selection.notFound` + `notFoundHint`, chips of `sourceLine ?? name`.
- "Добавить товар" → chooser in add mode. Chooser: search field `selection.searchProduct`; <2 chars → item.alternatives under `selection.suggested`; else `GET /catalog/suggest`. Out of stock disabled + `product.outOfStock`. Empty `selection.nothingFound`/`selection.typeToSearch`.
- Edits: PATCH items (`qty|remove|restore|replace`), POST items `{productId, quantity:1}` → toast `selection.added`. Response replaces the view.
- Totals: `order.itemsTotal`, `order.delivery`, `order.total`; hasWeighted → `order.weightPending` amber.
- Checkout form `checkout.title`: saved address chips; address (`checkout.address`, hint `addressHint`; init s.address → default address); phone (`checkout.phone`, init s.phone → customer.phone → "+992 "; hint `checkout.knownPhone {tail}`); phone2 (`checkout.phone2`); comment (`checkout.comment`/`commentPlaceholder`); info `checkout.payment`; button `checkout.confirm {total}`.
- Validation: address <5 → `checkout.errAddress`; bad phone → `checkout.errPhone`; phone2 >3 digits but invalid → `checkout.errPhone`.
- Confirm: 200 → toast `checkout.done` → open order. 401 OTP_REQUIRED → sheet `checkout.otpTitle/otpText` with OTP form (initial phone, askName=false) → retry confirm. 409 PRICES_CHANGED → amber alert `selection.changedTitle` with bullets `changedPrice {name,a,b}` / `changedGone {name}` + `changedCheck`, replace view with `order`.
- No pickup, no online payment (pay courier cash/transfer).

## Order screen — pages/order/order-page.tsx
Title `order.title {n}` + status badge + date. CANCELLED → pomegranate box + cancelReason; else vertical timeline (7 steps from `timeline`, time HH:mm Dushanbe). Items (hide REMOVED): `qty unit × price`, lineTotal; weighted with actualQuantity null → `order.weightLater`. Photos; `order.notFound: a, b`. Totals card; payment line `order.paid.CASH|TRANSFER` or `order.payOnDelivery`. Address card, phones, `order.courier {name}`. Buttons: `order.contactOperator` (chat), `order.repeat` (can.repeat & DELIVERED/CLOSED/CANCELLED → POST repeat → new order), `order.cancel` (can.cancel → confirm dialog `cancelTitle {n}`/`cancelText`, `cancelConfirm`/`keep` → POST cancel `{reason: order.cancelByClient}` → toast `order.cancelled`).

## Orders history — account Orders tab
`GET /orders?page=` rows: up to 3 overlapping preview circles, `order.title {n}`, badge (CANCELLED pomegranate, AWAITING_CLIENT amber, other active lapis, else leaf), `date · title`, total; `Повторить` if canRepeat & not active. Empty `account.noOrders` + `account.sendList`.

## Profile — account Profile tab
`account.hello {name}`/`helloNoName`, `account.title`, logout (POST /auth/logout, delete FCM device, clear). Guest → amber box `account.guestTitle/guestText` + OTP form. Name + `account.save` → PATCH /me → toast `account.saved`. Phone `phoneFormatted || account.noPhone`. Language Русский/Тоҷикӣ → PATCH /me {lang}. Notifications notifyStatus/notifyPromos toggles. Delete account (non-guest) `account.delete` → dialog `deleteTitle/deleteText` → DELETE /me.

## Addresses — account Addresses tab
List with `account.default` badge, star `account.makeDefault` (PATCH isDefault true), trash `account.removeAddress`, add input `account.addressPlaceholder` + `account.add`. Empty `account.noAddresses`.

## Cart (catalog flow)
App uses server cart (`GET/PUT /cart`). Lines: stepper (0.5 weighted), remove `cart.remove`, price/unit, old price, line total. Summary `cart.items {count}` + total; `cart.weighted`; info `cart.howItWorks`; comment `cart.comment`; button `cart.submit` → `POST /orders/cart` → clear → order screen. `cart.payNote`. Empty `cart.emptyTitle/emptyText`, buttons `cart.toCatalog`, `cart.sendList`.

## Catalog — pages/catalog, pages/product
Categories tree, search (`search.*`), sort, promo/inStock filters, paging (limit 30). Product card per design tokens (discount chip, out of stock pill, add → stepper). Product page: images, price/unit, old price, description, add to cart, similar.

## Chat — features/chat/chat-widget.tsx
`GET /chat`; not started → `POST /chat/start {name, phone}` (unless customer has phone). Send multipart `text`, `asList`, `photos`. IN = customer bubble. `meta.kind=='selection'` → card `chat.selectionReady`, `chat.selectionSummary {count,total}`, button `chat.openSelection`. Author label `staff.name ?? chat.operator`, BOT → `chat.assistant`. Off hours: `chat.willAnswer {when}`, `chat.offHoursBanner {when}`, when = `chat.opens.{opensDay} {time}`.

## API client behaviour — shared/api/client.ts
Header `X-Client-Platform: ios|android`; Bearer unless anonymous; 401 (and not OTP_REQUIRED) → single-flight refresh → retry once; refresh 401 → clear session. Network failure → "Нет связи с сервером". Error message = data.message (array joined with '. ') or 'Ошибка {status}'. Guest session created lazily (`POST /auth/guest`) before list/cart/chat. Socket `/client`: `order:changed` refetch, `chat:message` append, `auth_error` → refresh & reconnect after 3 s; reset socket after login/logout.

## Formatting — shared/lib/utils.ts
- money: ru-RU grouping (narrow nbsp), 0 decimals if integer else 2, suffix ru `" сом."` / tg `" сомонӣ"`. 1234.5 → "1 234,50 сом.".
- qty: up to 3 decimals with comma + unit label (ru шт/кг/л/уп, tg дона/кг/л/қуттӣ).
- phone mask: digits strip leading 992, max 9 → "+992 XX XXX XX XX"; valid = 12 digits.
- dateTime: "d MMMM, HH:mm" ru, Asia/Dushanbe (UTC+5 fixed); timeOnly HH:mm.
- Status badge tones and timeline visuals: see docs/design_tokens.md.
