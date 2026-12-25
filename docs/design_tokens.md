# Yordamchi (Ёрдамчи.тч) — design tokens for the Flutter customer app

Source: yordamchi monorepo — design-system/MASTER.md, apps/web/src/app/styles/tokens.css, apps/web/src/shared/ui/*.
Light theme only. Lucide icons. No emoji in UI.

## Brand
- Core object: a shopping-list note ("записка"). Home = paper sheet where the customer writes a list or attaches a photo.
- Lapis = primary, Apricot = accent (promos, badges), Paper = warm page bg (cards white), Atlas = ikat stripe divider (sparingly), note accents in Inter (see Typography).
- Brand name "Ёрдамчи.тч", tagline ru "продукты по списку". Language switch shows "RU" / "TJ". Money in somoni, times in Asia/Dushanbe (UTC+5).

## Colours
| Token | Hex | Use |
|---|---|---|
| paper | #FBF8F1 | scaffold bg |
| surface | #FFFFFF | cards, sheets |
| surface2 | #F4EFE4 | muted blocks, secondary button, skeleton |
| ink | #17203A | primary text |
| ink2 | #4A5368 | secondary text |
| ink3 | #6B7285 | captions, placeholders |
| line | #E6DFD0 | borders, dividers |
| lineStrong | #D6CCB8 | input / outline borders, inactive timeline dots |
| lapis | #2B3A8F | primary (also status bar) |
| lapisPressed | #22307A | |
| lapisSoft | #E8EBF8 | active bg, soft button, focus ring |
| atlasBlue | #3D4FB0 | ikat stripe |
| apricot | #F29E38 | accent, discount chip, cart count |
| apricotSoft | #FDEBD3 | selection, accent tint |
| handnote | #A0560A | note accents |
| leaf / leafSoft | #2F7D4F / #E3F2E8 | success, found |
| amber / amberSoft | #9A5B00 / #FFF1D6 | warning, needs review |
| pomegranate / pomegranateSoft | #C2362B / #FBE4E1 | error, not found, cancel |
| scrim | ink @40% | modal overlay |

Colour is never the only carrier of meaning: always text/icon too.

### Match confidence (selection item `status`)
| API | Tone | ru | tg |
|---|---|---|---|
| FOUND | leaf | найдено | ёфт шуд |
| REVIEW | amber | нужна проверка | санҷиш лозим |
| NOT_FOUND | pomegranate | не найдено | ёфт нашуд |
| UNAVAILABLE | neutral | нет в наличии | мавҷуд нест |
| REMOVED | struck through | убрано клиентом | мизоҷ хориҷ кард |

### Order status → badge tone
LIST_RECEIVED lapis "Список получен"; PICKING lapis "На подборе"; AWAITING_CLIENT apricot "Ждёт вашего подтверждения"; CONFIRMED lapis "Подтверждён"; ASSEMBLING lapis "Собирается"; WITH_COURIER lapis "У курьера"; DELIVERED leaf "Доставлен"; CLOSED leaf "Выполнен"; CANCELLED pomegranate "Отменён". (List view uses amber for AWAITING_CLIENT.)

### Badge tones (bg / text)
neutral surface2/ink2; lapis lapisSoft/lapis; apricot apricot/ink; leaf leafSoft/leaf; amber amberSoft/amber; pomegranate pomegranateSoft/pomegranate.

## Typography
- **Inter** everywhere (mobile app), bundled in `assets/fonts` (weights 400–700), no network loading. The web uses Geologica/Onest/Caveat, but in the app they were replaced at the client's request: the handwritten font was hard to read for users in Tajikistan, and Inter has full Tajik Cyrillic (ғ ӣ қ ӯ ҳ ҷ).
- Headings: Inter 600–700, letterSpacing -0.02em on large sizes.
- Body/UI: Inter 400/500/600; tabular figures for prices/quantities.
- Note accents (`AppText.hand`): Inter 600; sizes tuned for Caveat are scaled ×0.68. The list-note field is Inter 18 on a 38px line.
- No font files in repo → use `google_fonts` package (or bundle TTF with cyrillic-ext for ғ ӣ қ ӯ ҳ ҷ).
- Base 16 / 1.5.
Heading scale (mobile app). Use only these levels and do not set heading sizes by hand:
- **H1 26/700** (`AppText.pageTitle`): the screen title. This covers pages, the product name, the selection screen and state screens.
- **H2 20/700** (`AppText.sectionTitle`, `dialogTitle`): screen sections, sheets, dialogs, empty states and banners.
- **H3 17/600** (`AppText.cardTitle`): card or list-item titles, and the AppBar.
- **Group label 14/600 ink2** (`AppText.groupLabel`): the label above a list, such as «Помощь» or «Контакты».

Other sizes: wordmark 17/700; price 17/600 display (unit 12.5 ink3); note field 18; handnote 15; input 15; product name 14.5/500 (2 lines); field label 14/500 ink2; button sm 13.5, md 15, lg 16; hint/error 13; badge 12.5/600; old price 12.5 struck ink3; cart counter 11.5/700.

## Spacing / radii / shadows
- 4px grid; horizontal page padding 16; label→input 6; card padding 12–16.
- Radii: buttons & inputs 14; cards 20 (product card 22); image plate 16; thumbnails 12; sheets 24 top; note 8; chips/badges/stepper stadium.
- shadow-card: 0 1 0 ink@4%, 0 10 30 -18 ink@35%. shadow-pop (sheets): 0 1 2 ink@6%, 0 18 48 -16 ink@40%.
- primary button shadow: 0 8 20 -10 lapis@80%. accent button: 0 8 20 -12 apricot@90%.
- Product cards: border line, no shadow at rest.

## Components
### Buttons (radius 14, weight 600, icon gap 8, disabled 50% opacity, loading spinner before label)
primary lapis/white; accent apricot/ink; secondary surface2/ink; outline 1px lineStrong, surface/ink; ghost ink2; soft lapisSoft/lapis; danger pomegranateSoft/pomegranate; link lapis 500.
Sizes: sm h36 pad14 text13.5 icon16; md h44 pad20 text15 icon18; lg h52 pad24 text16 icon20; icon 44×44; icon-sm 36×36 radius 12.

### Inputs
h48, radius 14, 1px lineStrong, bg surface, padH 14, text 15 ink, placeholder ink3; focus border lapis (+ lapisSoft ring); error border pomegranate, error text 13 under field. Textarea min h96. Label above every field (14/500 ink2, gap 6), hint 13 ink3.

### Cards
surface, 1px line, radius 20–22, padding 12–16. Never nest cards in cards.

### Product card
Square image plate radius 16, radial gradient #FFFFFF→#F4EFE4, image contain padding 12, placeholder Lucide ImageOff. Discount chip top-left apricot "−N%" 12.5/700 ink. Out-of-stock pill bottom (surface@90%, ink2). Price 17/600 + "/unit", old price struck. CTA full-width pill h36 lapisSoft/lapis "+" → turns into quantity stepper when in cart.

### Quantity stepper
Pill, 1px line, surface; h36 (sm)/44 (md); round buttons; value 600 tabular, unit suffix ink3; at minimum, minus becomes pomegranate trash icon. Weighted goods: decimal steps, comma separator "1,5".

### Chips/badges
h24 stadium, padH 10, 12.5/600, optional icon gap 4.

### Order timeline (vertical on mobile)
28px circles, 2px border: current lapis fill white number + 4px lapisSoft ring; done leaf fill check; future lineStrong border ink3 number. Connector 2px: leaf between done, else line.

### Bottom sheet
surface, top radius 24, shadow-pop, max 92% height, grabber 40×6 lineStrong, title 20/600, description 14 ink3, scrim ink 40%.

### App bar
bg paper, bottom border line; logo mark + wordmark; 44px round icon buttons ink2; cart button lapis circle with apricot count badge (min 20, ink 11.5/700, 2px paper ring).

### Bottom navigation (proposed)
bg surface, top border line; icon 24 / label 12/500; active lapis icon+label on lapisSoft pill; inactive ink3. Tabs: Home (list note), Catalog, Cart (apricot badge), Orders, Profile.

### Language switch
pill bg surface2 pad 4; segments h32 13/700; active segment surface + small shadow; inactive ink3.

### List note (hero)
paper bg, radius 8, note shadow + 1px line ring; apricot "tape" strip 112×28 rotated −2°, 80% opacity on top; Inter 18 text; red margin line pomegranate@25%; photo thumbnails 80×80 radius 12; primary lg submit, outline "photo" button, ghost "comment" button.

### Atlas band
h6 rounded; lapis/#3D4FB0 32px stripes with apricot 4px ticks every 16px.

## Icons
Lucide (stroke 2) → Flutter `lucide_icons_flutter`. Used: ShoppingBasket, Search, UserRound, Menu, X, Plus, Minus, Trash2, Check, CheckCircle2, ImageOff, Camera, MessageSquarePlus, SendHorizontal, Loader2, MessageCircle, Phone, Send.

## Motion
150–250ms, curve Cubic(0.2, 0.8, 0.2, 1); exits faster; only transform/opacity; respect MediaQuery.disableAnimations.

## Accessibility
Touch targets ≥44; labels on every field; tabular figures for money; status = text + colour.

## Don'ts
No purple/emerald gradients, glass, glows; no uppercase overlines everywhere; no card-in-card; no emoji icons.

## Logo
`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="16" fill="#2B3A8F"/><path d="M19 17h26v30l-4-3-4 3-4-3-4 3-4-3-4 3-2-1.5z" fill="#FBF8F1"/><path d="M24 26h16M24 32h12M24 38h14" stroke="#2B3A8F" stroke-width="2.6" stroke-linecap="round"/><circle cx="46" cy="18" r="6" fill="#F29E38"/></svg>`
Wordmark "Ёрдамчи.тч" Inter 17/700 ink. Mark 40px in header.

## Project
- apps/api NestJS 11 + Prisma + Postgres, port 3060, Swagger /api/docs. Prod: https://api-production-8e9ad4cf.up.railway.app (health GET /api/health).
- apps/web Next.js 16 port 3070 (https://yordamchi-green.vercel.app); apps/admin Vite port 5250.
- Mobile API rules (docs/api.md): base `https://<api>/api`, JSON, money in somoni, ISO UTC dates, `lang=ru|tg`, header `X-Client-Platform: ios|android`, guest session → phone OTP (4 digits), access 30 min, refresh 90 days, push via FCM.

## 3D icons (mobile app)

`assets/icons/3d/*.svg` is a set of 38 clay-style 3D icons in the app palette (lapis, apricot, paper, leaf, pomegranate). Each part has an extruded edge, a vertical-gradient face, a top highlight and a soft ground shadow. Only gradients and transforms are used, because flutter_svg does not support SVG filters.
- Generator: `tool/icons3d/make_icons3d.py`. Run `python tool/icons3d/make_icons3d.py`. A preview of all icons is in `tool/icons3d/preview.png`.
- In code: `Icon3D(Art.basket, size: 40)`. `muted: true` gives the desaturated inactive state (bottom nav). `Art.forIcon(LucideIcons.x)` maps a Lucide glyph to its 3D pair.
- `BrandIcon(lucideIcon, size:)` draws the 3D pair of a line icon when one exists and keeps the same layout slot (the 3D art is drawn 1.5× larger), otherwise it falls back to the line icon. It is used in `AppButton` and `AppIconButton` on light variants (secondary, outline, ghost, soft, danger, link). Filled primary and accent buttons keep white or ink line icons, because 3D art gets lost on lapis or apricot. It is also used in toasts, info banners, receipt notes, chat, addresses and order banners.
- The following stay line icons on purpose: utility glyphs (x, chevrons, arrows, plus, pencil, search field icon), tiny labels of 13 px or less, and image placeholders.
- Where they appear: bottom nav (28), home trust rows (36), how-it-works steps (48 + number badge), profile menu rows (38), empty and error states (88), the delivery card on the product page, the category placeholder and the guest phone block.
- Small utility glyphs (x, chevrons, plus/minus, inline checks, icons inside buttons and inputs) stay Lucide line icons, because a 3D look is not readable at 14–18 px.
