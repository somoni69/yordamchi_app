# Yordamchi API — contract for the Flutter customer app

Source of truth: `C:\Users\Farzod\WeBrand-projects\yordamchi\apps\api\src` (also `yordamchi/docs/api.md`). Verified against code.

## 0. Basics
- Base URL `{HOST}/api` (NO /v1). Local `http://localhost:3060/api`, Android emulator `http://10.0.2.2:3060/api`. Prod: `https://api-production-8e9ad4cf.up.railway.app/api`. Health `GET /api/health`. Swagger `/api/docs`.
- Run API locally (repo yordamchi): `pnpm install`, copy `apps/api/.env.example` → `.env`, `pnpm db:deploy`, `pnpm db:seed` (116 demo products), `pnpm dev`.
- Every request header: `X-Client-Platform: ios|android` (sets order channel IOS/ANDROID). Auth: `Authorization: Bearer <accessToken>`.
- i18n: no header; pass `lang=ru|tg` as query (catalog, orders, cart, selections) or in body (`/auth/guest`, `/auth/otp/request`, `/lists`, `/orders/cart`, `/catalog/products/by-ids`). Localized responses give `name` plus `nameRu`/`nameTg`.
- Money: JSON number in **somoni** (e.g. `12.5`), NOT dirams.
- Quantities: up to 3 decimals. Weighted step 0.5 (min 0.1); piece step 1 (min 1).
- Dates: ISO UTC; display in Asia/Dushanbe (UTC+5).
- Phone: send any `+992 90 123 45 67`/`901234567`; stored `992XXXXXXXXX`; formatted `+992 XX XXX XX XX`.
- Image URLs are ABSOLUTE (prefix PUBLIC_URL), WebP, thumbs `-thumb.webp` 320px.
- Validation: unknown fields dropped. Rate limit 300 req/min/IP.

### Enums
- Lang `ru|tg`; Unit `PCS|KG|L|PACK|BAG|M2|M3|TON|M` (ru `шт/кг/л/уп/меш./м²/м³/т/м`, tg `дона/кг/л/қуттӣ/халта/м²/м³/т/м`)
- Fractional qty (step 0.5): `isWeighted` or unit in `M2|M3|TON|M`
- SectionKind `GOODS|REQUEST`; SectionForm `SERVICE|ADDRESS|null`
- OrderStatus `LIST_RECEIVED, PICKING, AWAITING_CLIENT, CONFIRMED, ASSEMBLING, WITH_COURIER, DELIVERED, CLOSED, CANCELLED`
- CourierStage `ASSIGNED|ACCEPTED|ON_THE_WAY`; PaymentMethod `CASH|TRANSFER`; OrderSource `LIST|CART`
- Channel `IOS, ANDROID, WEB, WEB_CHAT, TELEGRAM, WHATSAPP, INSTAGRAM`
- ItemStatus `FOUND, REVIEW, NOT_FOUND, UNAVAILABLE, REMOVED` (+ `score` 0..1)
- MessageDirection `IN|OUT`; MessageAuthor `CUSTOMER|STAFF|BOT`; DevicePlatform `IOS|ANDROID`

Status labels (hard-code in app):
| Status | ru | tg |
|---|---|---|
| LIST_RECEIVED | Список получен | Рӯйхат қабул шуд |
| PICKING | На подборе | Дар ҷамъоварӣ |
| AWAITING_CLIENT | Ждёт вашего подтверждения | Интизори тасдиқи шумо |
| CONFIRMED | Подтверждён | Тасдиқ шуд |
| ASSEMBLING | Собирается | Ҷамъ карда мешавад |
| WITH_COURIER | У курьера | Дар назди курйер |
| DELIVERED | Доставлен | Расонида шуд |
| CLOSED | Заказ закрыт | Фармоиш баста шуд |
| CANCELLED | Отменён | Бекор карда шуд |
Payment labels: CASH `наличными`/`бо пули нақд`; TRANSFER `переводом`/`бо интиқол`.

### Errors
- Standard `{statusCode, message, error}`; validation: `message` is string[].
- OTP 429: `{message, retryAfter}`. Confirm 401: `{code:"OTP_REQUIRED", message}`. Confirm 409: `{code:"PRICES_CHANGED", message, changes:[{itemId,name,kind:"price"|"unavailable",oldPrice?,newPrice?}], order: OrderView}`.
- Messages always Russian. Expired access → 401 → call `/auth/refresh` and retry.

## 1. Auth
Tokens: access JWT 30 min (`expiresIn:1800`), refresh opaque 90 days, rotated on each refresh.
TokenPair response (guest / verify / refresh):
```json
{ "accessToken": "…", "refreshToken": "…", "expiresIn": 1800,
  "customer": { "id": "cuid", "name": null, "phone": "992901234567", "phoneFormatted": "+992 90 123 45 67",
    "isGuest": false, "lang": "ru", "notifyStatus": true, "notifyPromos": true,
    "addresses": [ { "id": "cuid", "text": "…", "isDefault": true } ] } }
```
Guest: phone null, phoneFormatted "", isGuest true. (= CustomerProfile)

| Method | Path | Body | Notes |
|---|---|---|---|
| POST | /auth/guest | `{lang?}` | TokenPair (guest). Guest can send lists, chat, cart, view orders. |
| POST | /auth/otp/request | `{phone, lang?}` | `{sent:true, retryAfter:60, devCode?:"1234"}`; 429 `{message,retryAfter}` |
| POST | /auth/otp/verify | `{phone, code(4..6), name?, lang?}` | TokenPair. Send guest Bearer to merge guest data into phone profile. |
| POST | /auth/refresh | `{refreshToken}` | TokenPair; 401 → log in again |
| POST | /auth/logout | `{refreshToken}` | 204 |
| DELETE | /me | — | 204, verified phone only (guest 401) |
OTP: 4 digits, TTL 300 s, resend after 60 s, ≤5 codes/hour/phone. Demo SMS mode returns `devCode` in response (show it in debug builds).

## 2. Catalog (public)
- `GET /catalog/sections?lang=` → `AppSection[]` `{id, slug, name, subtitle|null, icon, kind, form|null, truckDelivery, sortOrder}`
- `GET /catalog/sections/{slug}?lang=` → `AppSection` + `categories: CategoryNode[]`
- `GET /catalog/categories?lang=&section=` → `CategoryNode[]` `{id, slug, name, nameRu, nameTg, imageUrl|null, sectionId|null, sortOrder, isActive, parentId|null, productCount, children[]}`
- `GET /catalog/products` query: `section, q, category (slug|id), sort (popular|price_asc|price_desc|name|new|discount), promo, inStock, minPrice, maxPrice, page (1), limit (24, ≤100), lang` → `{items: Product[], total, page, limit, pages, priceRange:{min,max}|null}`
- Product: `{id, sku, slug, name, nameRu, nameTg, brand|null, description, sectionId|null, section:{id,slug,name,kind,truckDelivery}|null, category:{id,slug,name}|null, price, oldPrice|null, discountPercent|null, basePrice, unit, isWeighted, inStock, stock, isActive, image|null, thumb|null, images:[{id,url,thumbUrl}], updatedAt}`
- `GET /catalog/products/{slugOrId}?lang=` → Product + `descriptionRu, descriptionTg, categoryId, breadcrumbs:[{slug,name}], similar: Product[]`; 404.
- `POST /catalog/products/by-ids` `{ids[], lang?}` → Product[] in order.
- `GET /catalog/suggest?q=&lang=` → ≤8 `{id, slug, name, price, oldPrice, unit, thumb, inStock}`
- `GET /catalog/promotions?lang=` → `[{id, title, target:"PRODUCT"|"CATEGORY", discountType:"PERCENT"|"FIXED", discountValue, endsAt, product: Product|null, category:{id,slug,name}|null}]`
- `GET /catalog/banners?lang=` → `[{id, imageUrl|null, imageMobileUrl|null, link|null, alt|null, bg}]`
- `GET /pages/{delivery|contacts|privacy|offer|vacancies}` → `{slug, titleRu, titleTg, bodyRu, bodyTg, updatedAt}`. Body markup: `## heading`, `- item`, `[text](/path)` link to an app page

## 3. Settings (public)
`GET /settings/public` → `{deliveryFee, bannerIntervalSec, workHours:[{day 0..6 (0=Sun), enabled, open, close}], work:{isOpen, opensAt|null, opensDay:"today"|"tomorrow"|"later"|null}, store:{name, phone, address, email, instagram, whatsapp, telegram, appStoreUrl, googlePlayUrl}, greeting:{ru,tg}, ...}`.
**No pickup option, no online payment** — delivery only, pay courier cash or transfer.

## 4. List → Selection (Подборка)
`POST /lists` (Bearer, guest OK), multipart: `text?` (≤5000, one item per line), `comment?` (≤500), `lang?`, `photos` (repeatable, ≤10 files, ≤15MB, jpg/png/webp/heic). Need text or photos. → OrderView (LIST_RECEIVED). Then wait for realtime `order:changed` / push until AWAITING_CLIENT.

OrderView:
```
{ id, number, token, status, courierStage|null, channel, source, lang, createdAt,
  listText|null, listPhotos:[{url}], listComment|null,
  items: Item[],      // FOUND | REVIEW | REMOVED (REMOVED can be restored)
  notFound: Item[],   // NOT_FOUND | UNAVAILABLE
  sections: [{id, slug, name, icon, truckDelivery}],
  itemsTotal, deliveryFee, needsTruck, truckFee|null, total, hasWeighted, weightPending,
  address|null, landmark|null, contactName|null, phone|null, phone2|null, courierComment|null,
  paymentMethod: "CASH"|"TRANSFER"|null, cancelReason|null,
  selectionSentAt|null, confirmedAt|null, deliveredAt|null,
  timeline: [{status, at|null, done, current}],   // 7 steps LIST_RECEIVED..DELIVERED
  can: {edit, confirm, cancel, repeat},
  answer|null,        // while picking: when the operator answers, ready text
  answerLate,         // waits twice longer than promised: offer to write in chat
  courier: {name, phone|null}|null }
```
Item:
```
{ id, position, sourceLine|null, requestedQty|null, requestedUnit|null,
  productId|null, name|null, nameRu|null, nameTg|null, image|null,
  unit, isWeighted, price, oldPrice|null, quantity, actualQuantity|null,
  lineTotal, status, score|null, note|null,
  alternatives: [{id, slug, name, price, oldPrice, unit, thumb, inStock, isWeighted}],
  variants: [{id, name, brand|null, price, oldPrice, unit, thumb, isWeighted, selected}] }
```
Selection endpoints (auth optional; token = order.token):
| Method | Path | Body | Notes |
|---|---|---|---|
| GET | /selections/{token}?lang= | — | OrderView + `isOwner, knownPhone, savedAddresses[]` |
| PATCH | /selections/{token}/items/{itemId} | `{type:"qty", quantity}` / `{type:"remove"}` / `{type:"restore"}` / `{type:"replace", productId}` | OrderView; only in AWAITING_CLIENT (else 409) |
| POST | /selections/{token}/items | `{productId, quantity?}` | add catalog item → OrderView |
| POST | /selections/{token}/confirm | `{address(5..300), landmark?, phone, phone2?, comment?}` | OrderView CONFIRMED; 409 PRICES_CHANGED (show changes, confirm again); 401 OTP_REQUIRED (do OTP, retry) |
| POST | /selections/{token}/cancel | `{reason?}` | OrderView CANCELLED |

## 5. Cart (server-side, Bearer, guest OK)
- `GET /cart?lang=` → `[{product: Product, quantity}]`
- `PUT /cart` `{items:[{productId, quantity}]}` → `{ok:true}` (replaces whole cart)
- `POST /orders/cart` `{items:[{productId, quantity}], name?, phone?, address?, landmark?, comment?, lang?}` → OrderView (source CART, LIST_RECEIVED), goes to operator like a list; server cart cleared.

## 6. Orders (Bearer)
- `GET /orders?page=&lang=` (20/page) → `{items:[{id, number, status, channel, createdAt, total, itemsCount, preview:[url≤4], title, canRepeat}], total, page, pages}`
- `GET /orders/{id}?lang=` → OrderView
- `POST /orders/{id}/cancel` `{reason?}` → OrderView (409 if with courier)
- `POST /orders/{id}/repeat` → new OrderView
- Flow: LIST_RECEIVED → PICKING → AWAITING_CLIENT → CONFIRMED → ASSEMBLING → WITH_COURIER → DELIVERED → CLOSED; CANCELLED before WITH_COURIER.

## 7. Profile (Bearer)
- `GET /me` → CustomerProfile; `PATCH /me` `{name?, lang?, notifyStatus?, notifyPromos?}` → CustomerProfile
- `POST /me/addresses` `{text, isDefault?}`; `PATCH /me/addresses/{id}` `{text, isDefault?}`; `DELETE /me/addresses/{id}` → CustomerProfile (max 10)
- `POST /me/devices` `{token, platform:"IOS"|"ANDROID"}` → `{ok:true}`; `DELETE /me/devices/{token}` → 204 (on logout)
- `DELETE /me` → 204 (verified only)

## 8. Push (FCM)
notification `{title:"Ёрдамчи.тч", body}` + data `{orderId, kind: selection|status|autoreply|text, url}`; promo `{kind:"promo", broadcastId, url?}`. Route: orderId non-empty → order/selection screen; else chat.

## 9. Realtime — Socket.IO namespace `/client`
`io('$HOST/client', transports ['websocket'], auth {token: access})`. Events: `ready`, `auth_error` (refresh + reconnect), `order:changed {id, number, status, courierStage, total}` (refetch), `chat:message` (MessageView). No client→server events.

## 10. Chat with operator (Bearer)
MessageView: `{id, conversationId, direction, author, staff:{id,name}|null, text|null, attachments:[{url, kind:"image"}], meta:{kind?, orderId?, status?, token?, total?, count?}|null, orderId|null, error|null, createdAt}`. `meta.kind=="selection"` + `meta.token` → "View selection" card.
- `GET /chat` → `{started, conversationId|null, name|null, phone|null, messages[], work}`
- `POST /chat/start` `{name?, phone?}` (required if no verified phone) → `{conversationId, messages, work}`
- `POST /chat/messages` multipart `text?`, `asList?`, `photos` → `{kind:"list", orderId, messages}` | `{kind:"message", messages}`

## 11. Not available
No payments API, no pickup, flat deliveryFee only, no SSE, no /v1, errors not localized.

## Additions 23.12.2026 (4th review)

- `GET /orders/{id}/lines?lang=` → `{id, number, text}`: products of a past order, one per line. «Повторить» puts them into the list; no order is created.
- `POST /lists` also takes `addToOrderId` (append to an order in LIST_RECEIVED/PICKING; 409 `ORDER_NOT_DRAFT` otherwise) and `repeatOfId` (same lines give the same products).
- `POST /chat/messages/{id}/addition` `{action: add|new}` → `{orderId, messages}` for messages with `meta.kind = addition` (`state`: pending|working|added|new, `canAdd`, `resultOrderId`, `resultOrderNumber`).
- `POST /chat/messages` answers `{kind: ask}` instead of creating a second order **only for `X-Client-Platform: web`**. For the app it still creates a new order.
- Autoreply `meta.event`: `accepted` | `added`, with `number`.
- OrderView: `picking`, `cancelledByClient`; items: `qtyUnclear`. Request view: `answerText`, `answerLate`, `cancelledByClient`.

## Additions 23-24.12.2026 (reviews 5-7)

- `GET /orders/open` → `{order: {id, number, token, status, mode, fee} | null}`, `mode`: picking | awaiting | assembling | courier.
- `POST /lists` and `POST /orders/cart` take `addToOrderId` or `newOrder: true`. For the web a second order without either gives 409 `OPEN_ORDER`; the app is not checked, so it asks itself.
- `POST /chat/kind` `{text}` → `{list}`: will this text become an order.
- `POST /lists/count` `{text}` → `{count, message}` (no auth): items in the list text, for «Отправить · N товаров»; `message: true` — only a refusal («молоко 2 не надо»), send it to the chat instead of `POST /lists`.
- Goods sold by weight, a number without a unit (15th review): before the item («3 лимона», «се лимон») — pieces, `qtyUnclear: true`, the app shows «Оператор уточнит количество»; after it («картошка 3») — kilograms. Words before a colon («на плов: рис 2 кг») are not an item; «сахар 1 кг, только не коричневый» is one item, the wish goes to `listComment`.
- `POST /selections/{token}/ask` `{text}` (2–100) → OrderView: ask the operator to find a product, `AWAITING_CLIENT` → `PICKING`.
- `POST /chat/messages/{id}/addition` also takes `action: cancel` (`state: dismissed`).
- `POST /selections/{token}/extra` `{action: confirm|decline, total}`; 409 `PRICES_CHANGED` with the new `order`.
- `POST /selections/{token}/confirm` also takes `lat`, `lng`.
- OrderView: `deliverAt`, `deliverInMin`, `extra {state: picking|sent, sentAt, items, rest, added, total}`; list rows: `deliverAt`, `deliverInMin`, `extra`.
- OrderView `pickup`: the client took the order themself, no delivery in the total («Самовывоз»).
- Chat: state `waiting`, `deliveryFee`; meta `kind: extra` (`token`, `sentAt`), `kind: cancel` (`orders`, web only), `byClient`, `orderCancelled`, `event: confirmed`, `kind: agree` (`orders` with `token`, web only), `event: edited` with `brief: {ru, tg}`, `event: delayed`, `orderDone`.

## Additions 24.12.2026 (review 8)

- `POST /lists` also takes `voice` (one file, up to 5 MB) and `voiceDuration` (seconds), alone or with `text` and `photos`: an order at once. An API without it rejects the file with 400.
- `POST /chat/messages` with `voice` stays a message; the operator makes it a list.
- OrderView `listVoice [{url, duration}]`; order list rows `voice`; chat state `answerMin`.

## Additions 24.12.2026 (review 9)

- `PATCH /selections/{token}/items/{id}`, `POST .../items`, `.../confirm`, `.../cancel` take `?lang=`: without it the answer comes in the language of the order.
- Chat meta `kind: cart`: `texts {ru, tg}` — the client's cart message in both languages; `text` stays Russian for the operator.

## Additions 25.12.2026 (review 10)

- Chat meta `kind: status`: `event: edited` (one message about all changes in a confirmed order, up to a dozen lines) and `event: delayed` (back from the courier, `deliverAt` is null until a new time).
- `staff.name` for the client is never «Администратор»; ready-made `cancelReason` comes in the language of the request.
