"""Генератор объёмных («clay 3D») иконок интерфейса Ердамчй.тч.

Запуск из корня проекта:  python tool/icons3d/make_icons3d.py
Результат: assets/icons/3d/<name>.svg (viewBox 96×96).

Стиль: палитра приложения (лазурит, абрикос, бумага, лист, гранат), у каждой детали —
торец (сдвиг вниз тёмным цветом), лицевая грань с вертикальным градиентом и мягкий блик
сверху; под объектом — мягкая тень. Только градиенты и transform: flutter_svg не умеет
SVG-фильтры, поэтому blur не используется.
"""

from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / 'assets' / 'icons' / '3d'

# материал: (светлый верх грани, низ грани, торец)
MAT = {
    'lapis': ('#6271CC', '#2B3A8F', '#18225E'),
    'lapis2': ('#8E9AE0', '#4A5BB5', '#2B3A8F'),  # светлый лазурит для вторых деталей
    'apricot': ('#FFC57E', '#EE9330', '#B8661A'),
    'paper': ('#FFFFFF', '#EEE6D4', '#C9BC9F'),
    'cream': ('#FFF4E2', '#F5DDB4', '#D3B27E'),
    'leaf': ('#62B887', '#2F7D4F', '#1C5434'),
    'red': ('#EC7468', '#C2362B', '#86231B'),
    'ink': ('#5A6378', '#1E2740', '#0C1124'),
    'glass': ('#FFFFFF', '#DCE2F7', '#B7C0E6'),
}


class Icon:
    def __init__(self, name, depth=4):
        self.name = name
        self.depth = depth
        self.body = []
        self.used = set()

    # ---- примитивы (возвращают SVG-фрагмент без fill) ----
    @staticmethod
    def rect(x, y, w, h, r=0, extra=''):
        return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" {extra}/>'

    @staticmethod
    def circle(cx, cy, r, extra=''):
        return f'<circle cx="{cx}" cy="{cy}" r="{r}" {extra}/>'

    @staticmethod
    def ellipse(cx, cy, rx, ry, extra=''):
        return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" {extra}/>'

    @staticmethod
    def path(d, extra=''):
        return f'<path d="{d}" {extra}/>'

    # ---- слои ----
    def shadow(self, cx=48, cy=86, rx=30, ry=5):
        self.used.add('shadow')
        self.body.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="url(#shadow)"/>')

    def solid(self, shape, mat, depth=None, gloss=True, transform=None):
        """Объёмная деталь: торец, грань с градиентом, блик."""
        d = self.depth if depth is None else depth
        self.used.add(mat)
        top, bottom, side = MAT[mat]
        parts = []
        if d:
            parts.append(f'<g transform="translate(0 {d})" fill="{side}">{shape}</g>')
        parts.append(f'<g fill="url(#{mat})">{shape}</g>')
        if gloss:
            self.used.add('gloss')
            parts.append(f'<g fill="url(#gloss)">{shape}</g>')
        g = ''.join(parts)
        if transform:
            g = f'<g transform="{transform}">{g}</g>'
        self.body.append(g)

    def stroke(self, d, mat, width, depth=None, transform=None, cap='round'):
        """Объёмная линия (ручка корзины, рама велосипеда, галочка)."""
        dd = self.depth if depth is None else depth
        self.used.add(mat)
        top, bottom, side = MAT[mat]
        common = f'fill="none" stroke-width="{width}" stroke-linecap="{cap}" stroke-linejoin="round"'
        parts = []
        if dd:
            parts.append(f'<path d="{d}" {common} stroke="{side}" transform="translate(0 {dd})"/>')
        parts.append(f'<path d="{d}" {common} stroke="{bottom}"/>')
        # светлая середина линии — читается как округлый профиль
        parts.append(f'<path d="{d}" fill="none" stroke-width="{max(1.2, width * 0.32)}" stroke-linecap="{cap}" '
                     f'stroke-linejoin="round" stroke="{top}" stroke-opacity="0.75" transform="translate(0 {-width * 0.18:.2f})"/>')
        g = ''.join(parts)
        if transform:
            g = f'<g transform="{transform}">{g}</g>'
        self.body.append(g)

    def flat(self, shape, color, opacity=1.0, transform=None):
        g = f'<g fill="{color}" fill-opacity="{opacity}">{shape}</g>'
        if transform:
            g = f'<g transform="{transform}">{g}</g>'
        self.body.append(g)

    def line(self, d, color, width, opacity=1.0):
        self.body.append(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" '
                         f'stroke-linecap="round" stroke-linejoin="round" stroke-opacity="{opacity}"/>')

    def svg(self):
        defs = []
        for key in sorted(self.used):
            if key == 'shadow':
                defs.append('<radialGradient id="shadow" cx="0.5" cy="0.5" r="0.5">'
                            '<stop offset="0" stop-color="#17203A" stop-opacity="0.26"/>'
                            '<stop offset="1" stop-color="#17203A" stop-opacity="0"/></radialGradient>')
            elif key == 'gloss':
                defs.append('<linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">'
                            '<stop offset="0" stop-color="#FFFFFF" stop-opacity="0.55"/>'
                            '<stop offset="0.38" stop-color="#FFFFFF" stop-opacity="0"/></linearGradient>')
            else:
                top, bottom, _ = MAT[key]
                defs.append(f'<linearGradient id="{key}" x1="0" y1="0" x2="0" y2="1">'
                            f'<stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>')
        return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96" width="96" height="96">'
                f'<defs>{"".join(defs)}</defs>{"".join(self.body)}</svg>\n')


R, C, E, P = Icon.rect, Icon.circle, Icon.ellipse, Icon.path
ICONS = {}


def icon(fn):
    ICONS[fn.__name__] = fn
    return fn


CHECK = 'M36 50 L45 59 L62 40'


# ---------------- навигация ----------------
@icon
def note(i):
    i.shadow()
    i.solid(R(20, 14, 46, 64, 9), 'paper')
    for y in (34, 45, 56):
        i.flat(R(29, y, 28 if y != 56 else 18, 4.5, 2.25), '#B9C1E6')
    i.solid(R(34, 8, 22, 10, 2.5), 'apricot', depth=2, gloss=False, transform='rotate(-7 45 13)')
    # карандаш
    i.solid(R(-6, -24, 12, 38, 3) + P('M-6 14 L6 14 L0 26 Z'), 'lapis', depth=3,
            transform='translate(70 52) rotate(38)')
    i.flat(P('M-6 14 L6 14 L0 26 Z'), '#F5DDB4', transform='translate(70 52) rotate(38)')
    i.flat(P('M-2.2 21.6 L2.2 21.6 L0 26 Z'), '#1E2740', transform='translate(70 52) rotate(38)')
    i.flat(R(-6, -24, 12, 7, 3), '#F29E38', transform='translate(70 52) rotate(38)')


@icon
def grid(i):
    i.shadow()
    i.solid(R(16, 12, 30, 30, 9), 'apricot')
    i.solid(R(50, 12, 30, 30, 9), 'lapis')
    i.solid(R(16, 46, 30, 30, 9), 'lapis')
    i.solid(R(50, 46, 30, 30, 9), 'paper')


@icon
def basket(i):
    i.shadow(rx=34)
    i.stroke('M25 44 C25 8 71 8 71 44', 'lapis', 7, depth=3)
    i.solid(C(37, 38, 9), 'red', depth=2)
    i.solid(E(57, 35, 5.5, 11), 'leaf', depth=2, transform='rotate(25 57 35)')
    i.solid(P('M14 48 H82 L74 78 Q73 83 67 83 H29 Q23 83 22 78 Z'), 'apricot')
    for x in (34, 45.5, 57):
        i.flat(R(x, 56, 5, 20, 2.5), '#B8661A', 0.45)
    i.solid(R(10, 40, 76, 12, 6), 'lapis')


@icon
def receipt(i):
    i.shadow()
    i.solid(P('M26 10 H70 Q76 10 76 16 V82 L70 77 L64 82 L58 77 L52 82 L46 77 L40 82 L34 77 L28 82 L20 76 V16 Q20 10 26 10 Z'), 'paper')
    for y, w in ((24, 34), (35, 26), (46, 30)):
        i.flat(R(29, y, w, 4.5, 2.25), '#B9C1E6')
    i.flat(R(29, 58, 16, 5, 2.5), '#F29E38')
    i.solid(C(66, 66, 14), 'leaf')
    i.line('M59 66 L64 71 L73 61', '#FFFFFF', 4.5)


@icon
def user(i):
    i.shadow(rx=28)
    i.solid(P('M18 82 Q18 54 48 54 Q78 54 78 82 Z'), 'lapis')
    i.solid(C(48, 32, 17), 'apricot')
    i.flat(E(48, 61, 9, 3), '#FFFFFF', 0.25)


# ---------------- главная / доверие ----------------
@icon
def cash(i):
    i.shadow(rx=34)
    i.solid(R(14, 22, 64, 38, 7), 'leaf', depth=3, transform='rotate(-8 46 41)')
    i.solid(R(12, 32, 66, 40, 7), 'leaf')
    i.flat(R(18, 38, 54, 28, 5), '#FFFFFF', 0.16)
    i.solid(C(45, 52, 10), 'paper', depth=2)
    i.flat(C(45, 52, 4.5), '#2F7D4F', 0.85)
    i.solid(C(72, 70, 13), 'apricot')
    i.flat(C(72, 70, 7.5), '#B8661A', 0.35)


@icon
def truck(i):
    i.shadow(rx=40)
    i.solid(R(8, 24, 52, 42, 7), 'apricot')
    i.flat(R(14, 40, 40, 6, 3), '#FFFFFF', 0.35)
    i.solid(P('M60 36 H73 Q78 36 80 40 L88 54 V66 H60 Z'), 'lapis')
    i.flat(P('M64 41 H72 Q74 41 75 43 L80 53 H64 Z'), '#DCE2F7')
    for cx in (24, 74):
        i.solid(C(cx, 68, 10), 'ink', depth=2)
        i.flat(C(cx, 68, 4.5), '#EEE6D4')


@icon
def shield_check(i):
    i.shadow(rx=28)
    i.solid(P('M48 8 L78 18 V42 Q78 68 48 84 Q18 68 18 42 V18 Z'), 'lapis')
    i.flat(P('M48 16 L70 23.5 V42 Q70 62 48 75 Z'), '#FFFFFF', 0.10)
    i.stroke('M34 46 L44 56 L63 36', 'apricot', 8, depth=2)


@icon
def moon(i):
    i.shadow(rx=26)
    i.solid(P('M56 12 A34 34 0 1 0 84 58 A27 27 0 0 1 56 12 Z'), 'apricot')
    i.solid(P('M24 14 L27 21 L34 24 L27 27 L24 34 L21 27 L14 24 L21 21 Z'), 'lapis2', depth=2)
    i.solid(C(78, 24, 4), 'lapis2', depth=2)


@icon
def clock(i):
    i.shadow(rx=30)
    i.solid(C(48, 46, 34), 'lapis')
    i.solid(C(48, 46, 26), 'paper', depth=0)
    for a in ((48, 24), (70, 46), (48, 68), (26, 46)):
        i.flat(C(a[0], a[1], 2.2), '#B9C1E6')
    i.line('M48 46 L48 31', '#1E2740', 4.5)
    i.line('M48 46 L59 52', '#1E2740', 4.5)
    i.solid(C(48, 46, 4.5), 'apricot', depth=1, gloss=False)


# ---------------- шаги / связь ----------------
@icon
def chat(i):
    i.shadow(rx=34)
    i.solid(R(10, 12, 52, 38, 13) + P('M18 44 L16 60 L32 48 Z'), 'lapis')
    i.flat(R(20, 25, 30, 4.5, 2.25), '#FFFFFF', 0.55)
    i.flat(R(20, 34, 20, 4.5, 2.25), '#FFFFFF', 0.55)
    i.solid(R(36, 40, 50, 36, 13) + P('M78 70 L82 84 L66 74 Z'), 'apricot')
    for cx in (50, 61, 72):
        i.flat(C(cx, 58, 3.6), '#FFFFFF', 0.95)


@icon
def bike(i):
    i.shadow(rx=40)
    i.solid(R(10, 26, 28, 22, 5), 'apricot')
    i.flat(R(21, 26, 6, 22, 0), '#FFFFFF', 0.3)
    for cx in (24, 72):
        i.stroke(f'M{cx - 12} 64 A12 12 0 1 0 {cx + 12} 64 A12 12 0 1 0 {cx - 12} 64', 'ink', 6, depth=2)
    i.stroke('M24 64 L38 48 L62 48 L72 64 M38 48 L48 64 L62 48 M24 50 L38 50', 'lapis', 5, depth=2)
    i.stroke('M62 48 L58 32 L68 30', 'lapis', 5, depth=2)
    i.solid(C(48, 64, 4), 'paper', depth=1, gloss=False)


@icon
def phone(i):
    i.shadow(rx=24)
    i.solid(R(26, 8, 44, 76, 10), 'lapis')
    i.solid(R(31, 17, 34, 56, 5), 'glass', depth=0)
    i.flat(R(41, 11, 14, 3, 1.5), '#18225E')
    i.flat(C(48, 78.5, 2.6), '#8E9AE0')
    i.solid(C(66, 62, 13), 'leaf')
    i.flat(P('M60.5 56.5 Q60 55 61.6 54.6 L63.6 54.2 Q64.6 54 65 55 L66 57.6 Q66.3 58.6 65.4 59.2 L64.2 60 Q65.6 63 68 64.4 L68.9 63.3 Q69.6 62.5 70.5 62.9 L73.1 64 Q74 64.5 73.8 65.5 L73.4 67.4 Q73 69 71.4 68.8 Q63.6 67.6 60.5 56.5 Z'), '#FFFFFF')


@icon
def phone_check(i):
    i.shadow(rx=24)
    i.solid(R(26, 8, 44, 76, 10), 'lapis')
    i.solid(R(31, 17, 34, 56, 5), 'glass', depth=0)
    i.flat(R(41, 11, 14, 3, 1.5), '#18225E')
    i.flat(R(36, 26, 24, 4, 2), '#B9C1E6')
    i.flat(R(36, 34, 16, 4, 2), '#B9C1E6')
    i.solid(C(66, 62, 14), 'apricot')
    i.line('M59 62 L64 67 L73 57', '#FFFFFF', 4.5)


@icon
def plane(i):
    i.shadow(rx=30)
    i.solid(P('M10 46 L86 14 L72 80 L50 64 Z'), 'lapis2')
    i.solid(P('M50 64 L86 14 L40 58 L42 78 Z'), 'lapis', depth=2)
    i.flat(P('M42 78 L50 64 L40 58 Z'), '#18225E', 0.6)


@icon
def mail(i):
    i.shadow(rx=36)
    i.solid(R(10, 24, 76, 52, 9), 'paper')
    i.solid(P('M12 28 L48 54 L84 28 Q84 24 79 24 H17 Q12 24 12 28 Z'), 'lapis', depth=2)
    i.solid(R(64, 50, 14, 16, 2), 'apricot', depth=2, gloss=False)


@icon
def map_pin(i):
    i.flat(E(48, 84, 16, 4.5), '#F29E38', 0.45)
    i.solid(P('M48 82 C48 82 18 56 18 37 A30 30 0 0 1 78 37 C78 56 48 82 48 82 Z'), 'lapis')
    i.solid(C(48, 37, 11), 'paper', depth=2)


@icon
def store(i):
    i.shadow(rx=38)
    i.solid(R(16, 40, 64, 40, 6), 'paper')
    i.solid(R(40, 54, 16, 26, 3), 'lapis', depth=0)
    i.flat(R(22, 52, 12, 12, 3), '#DCE2F7')
    i.flat(R(62, 52, 12, 12, 3), '#DCE2F7')
    i.solid(R(10, 18, 76, 22, 6), 'apricot')
    for k in (1, 3):
        i.flat(R(10 + k * 15.2, 18, 15.2, 22, 0), '#FFFFFF', 0.7)
    for k in range(5):
        i.solid(P(f'M{10 + k * 15.2} 40 h15.2 a7.6 7.6 0 0 1 -15.2 0 Z'), 'apricot' if k % 2 == 0 else 'paper', depth=2)


@icon
def document(i):
    i.shadow(rx=26)
    i.solid(P('M24 8 H58 L74 24 V80 Q74 84 70 84 H24 Q20 84 20 80 V12 Q20 8 24 8 Z'), 'paper')
    i.flat(P('M58 8 V20 Q58 24 62 24 H74 Z'), '#D3C6A8')
    for y, w in ((34, 34), (44, 30), (54, 24)):
        i.flat(R(29, y, w, 4.5, 2.25), '#B9C1E6')
    i.solid(C(62, 68, 9), 'apricot', depth=2)


@icon
def lock_shield(i):
    i.shadow(rx=28)
    i.solid(P('M48 8 L78 18 V42 Q78 68 48 84 Q18 68 18 42 V18 Z'), 'lapis')
    i.stroke('M40 44 V37 A8 8 0 0 1 56 37 V44', 'paper', 5, depth=1)
    i.solid(R(34, 43, 28, 22, 5), 'apricot', depth=2)
    i.flat(C(48, 52, 3.4), '#7A3F08')
    i.flat(R(46.6, 53, 2.8, 6, 1.4), '#7A3F08')


@icon
def logout(i):
    i.shadow(rx=30)
    i.solid(R(14, 10, 40, 72, 7), 'lapis')
    i.flat(R(20, 16, 28, 60, 4), '#FFFFFF', 0.10)
    i.flat(C(44, 48, 3), '#F5DDB4')
    i.stroke('M50 48 H82 M72 38 L82 48 L72 58', 'apricot', 7, depth=2)


@icon
def trash(i):
    i.shadow(rx=26)
    i.solid(P('M24 30 H72 L67 80 Q66 84 62 84 H34 Q30 84 29 80 Z'), 'paper')
    for x in (38, 46, 54):
        i.flat(R(x, 40, 4, 34, 2), '#C9BC9F')
    i.solid(R(18, 20, 60, 11, 5.5), 'red')
    i.solid(R(38, 12, 20, 10, 4), 'red', depth=2)


# ---------------- состояния ----------------
@icon
def search(i):
    i.shadow(rx=30)
    i.solid(R(-6, 0, 12, 30, 6), 'apricot', transform='translate(64 58) rotate(-45)')
    i.solid(C(42, 40, 26), 'lapis')
    i.solid(C(42, 40, 18), 'glass', depth=0)
    i.flat(E(36, 33, 7, 4.5), '#FFFFFF', 0.85, transform='rotate(-30 36 33)')


@icon
def search_empty(i):
    i.shadow(rx=30)
    i.solid(R(-6, 0, 12, 30, 6), 'apricot', transform='translate(64 58) rotate(-45)')
    i.solid(C(42, 40, 26), 'lapis')
    i.solid(C(42, 40, 18), 'glass', depth=0)
    i.line('M35 33 L49 47 M49 33 L35 47', '#C2362B', 5)


@icon
def no_internet(i):
    i.shadow(rx=30)
    i.stroke('M14 42 Q48 12 82 42', 'lapis', 8, depth=3)
    i.stroke('M26 54 Q48 34 70 54', 'lapis', 8, depth=3)
    i.solid(C(48, 68, 7), 'lapis', depth=3)
    i.stroke('M22 18 L74 78', 'paper', 13, depth=0)
    i.stroke('M22 18 L74 78', 'red', 7, depth=2)


@icon
def alert(i):
    i.shadow(rx=36)
    i.solid(P('M48 10 Q53 10 56 15 L86 68 Q89 76 80 76 H16 Q7 76 10 68 L40 15 Q43 10 48 10 Z'), 'apricot')
    i.solid(R(43.5, 30, 9, 26, 4.5), 'ink', depth=2)
    i.solid(C(48, 65, 5), 'ink', depth=2)


@icon
def image(i):
    i.shadow(rx=34)
    i.solid(R(10, 16, 76, 62, 10), 'paper')
    i.flat(R(17, 23, 62, 48, 6), '#E8EBF8')
    i.solid(C(64, 36, 7), 'apricot', depth=2)
    i.flat(P('M17 63 L38 40 L54 58 L62 50 L79 66 V65 Q79 71 73 71 H23 Q17 71 17 65 Z'), '#2B3A8F')
    i.flat(P('M17 63 L38 40 L46 49 L30 71 H23 Q17 71 17 65 Z'), '#4A5BB5')


@icon
def success(i):
    i.shadow(rx=30)
    i.solid(C(48, 46, 34), 'leaf')
    i.stroke('M32 47 L43 58 L65 35', 'paper', 9, depth=2)


@icon
def box_missing(i):
    i.shadow(rx=36)
    i.solid(R(16, 38, 64, 42, 6), 'cream')
    i.solid(R(12, 26, 72, 16, 5), 'apricot')
    i.solid(R(43, 26, 10, 54, 2), 'lapis', depth=0)
    i.stroke('M27 54 Q27 48 33 48 Q39 48 39 54 Q39 58 33 60 V63', 'lapis', 4, depth=1)
    i.flat(C(33, 70, 2.6), '#2B3A8F')


@icon
def camera(i):
    i.shadow(rx=38)
    i.solid(R(30, 16, 28, 14, 5), 'lapis2', depth=2)
    i.solid(R(10, 26, 76, 52, 13), 'lapis')
    i.solid(C(48, 52, 19), 'paper', depth=2)
    i.solid(C(48, 52, 12), 'ink', depth=0)
    i.flat(E(44, 48, 4.5, 3), '#FFFFFF', 0.8, transform='rotate(-30 44 48)')
    i.solid(R(70, 34, 9, 6, 3), 'apricot', depth=1, gloss=False)


@icon
def percent(i):
    i.shadow(rx=34)
    i.solid(P('M14 20 Q14 12 22 12 H50 Q54 12 57 15 L84 42 Q88 46 84 50 L54 80 Q50 84 46 80 L17 51 Q14 48 14 44 Z'), 'apricot')
    i.flat(C(28, 26, 5), '#FFF4E2')
    i.line('M42 62 L64 40', '#FFFFFF', 5)
    i.flat(C(45, 43, 5), '#FFFFFF')
    i.flat(C(61, 59, 5), '#FFFFFF')


@icon
def scale(i):
    i.shadow(rx=36)
    i.solid(E(48, 32, 34, 9), 'apricot', depth=3)
    i.solid(R(44, 36, 8, 12, 2), 'ink', depth=0, gloss=False)
    i.solid(R(16, 46, 64, 34, 11), 'lapis')
    i.solid(C(48, 63, 11), 'paper', depth=2)
    i.line('M48 63 L54 56', '#C2362B', 3)
    i.flat(C(48, 63, 2.2), '#1E2740')


@icon
def hammer(i):
    i.shadow(rx=30)
    i.solid(R(-5, -6, 10, 58, 5), 'apricot', transform='translate(52 46) rotate(40)')
    i.solid(R(-20, -14, 34, 16, 5) + P('M14 -14 Q24 -14 26 -4 L14 2 Z'), 'lapis', transform='translate(44 34) rotate(40)')


@icon
def bot(i):
    i.shadow(rx=30)
    i.stroke('M48 18 V10', 'lapis', 4, depth=1)
    i.solid(C(48, 9, 4.5), 'apricot', depth=1)
    i.solid(R(16, 20, 64, 52, 16), 'lapis')
    i.solid(R(24, 30, 48, 30, 10), 'glass', depth=0)
    i.flat(C(38, 45, 5), '#2B3A8F')
    i.flat(C(58, 45, 5), '#2B3A8F')


@icon
def settings(i):
    import math
    i.shadow(rx=30)
    pts = []
    teeth, ro, ri = 8, 36, 28
    for k in range(teeth * 4):
        a = math.pi * 2 * k / (teeth * 4) - math.pi / 2
        r = ro if k % 4 in (1, 2) else ri
        pts.append(f'{48 + r * math.cos(a):.1f} {46 + r * math.sin(a):.1f}')
    i.solid(P('M' + ' L'.join(pts) + ' Z'), 'lapis')
    i.solid(C(48, 46, 14), 'paper', depth=2)
    i.solid(C(48, 46, 7), 'apricot', depth=2)


@icon
def cancel(i):
    i.shadow(rx=30)
    i.solid(C(48, 46, 34), 'red')
    i.stroke('M36 34 L60 58 M60 34 L36 58', 'paper', 9, depth=2)


@icon
def refresh(i):
    i.shadow(rx=30)
    # круговая стрелка «повторить»: дуга лазурита и крупный абрикосовый наконечник сверху слева
    i.stroke('M50 22 A25 25 0 1 1 26 56', 'lapis', 11)
    i.solid(P('M46 8 L46 38 L24 23 Z'), 'apricot', depth=3)


@icon
def call(i):
    # как значок приложения «Телефон» (iOS/Android): зелёный скруглённый квадрат и белая трубка
    i.shadow(rx=32)
    i.solid(R(12, 10, 72, 72, 20), 'leaf')
    handset = P('M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 '
                '19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 '
                '2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 '
                '12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92z')
    i.solid(handset, 'paper', depth=1.2, transform='translate(21.6 19.6) scale(2.2)')


@icon
def brick_wall(i):
    # Стройматериалы: объёмная кирпичная кладка на светлом «растворе» (палитра red + apricot + paper)
    i.shadow(rx=38)
    i.solid(R(10, 18, 76, 58, 9), 'paper')
    # верхний ряд: два целых кирпича
    i.solid(R(14, 22, 32, 14, 3.5), 'red', depth=2)
    i.solid(R(50, 22, 32, 14, 3.5), 'apricot', depth=2)
    # средний ряд со сдвигом: две половинки по краям и центральный кирпич
    i.solid(R(14, 40, 15, 14, 3.5), 'apricot', depth=2)
    i.solid(R(33, 40, 30, 14, 3.5), 'red', depth=2)
    i.solid(R(67, 40, 15, 14, 3.5), 'red', depth=2)
    # нижний ряд: два целых кирпича
    i.solid(R(14, 58, 32, 14, 3.5), 'red', depth=2)
    i.solid(R(50, 58, 32, 14, 3.5), 'apricot', depth=2)


@icon
def wrench(i):
    # Услуги и мастера: гаечный ключ (лазурит + абрикосовая накладка на рукоятке)
    i.shadow(rx=30)
    tr = 'translate(47 47) rotate(-45)'
    # единый корпус: рукоятка + открытый зев (C-голова)
    body = (
        R(-38, -7.5, 50, 15, 7.5)
        + P('M37.5 8.5 A18 18 0 1 1 37.5 -8.5 Q39 -7.4 37.5 -6.5 L24 -6.5 '
            'A6.5 6.5 0 0 0 24 6.5 L37.5 6.5 Q39 7.4 37.5 8.5 Z')
    )
    i.solid(body, 'lapis', depth=3.5, transform=tr)
    # тёплая абрикосовая вставка на рукоятке + отверстие на хвосте
    i.solid(R(-23, -4.5, 24, 9, 4.5), 'apricot', depth=1.5, transform=tr)
    i.flat(C(-31, 0, 3.2), '#EEE6D4', transform=tr)


# ---------------- UI и уведомления ----------------
@icon
def info(i):
    i.shadow(rx=30)
    i.solid(C(48, 46, 34), 'lapis')
    i.solid(C(48, 30, 5), 'paper', depth=2)
    i.solid(R(43.5, 40, 9, 24, 4.5), 'paper', depth=2)


@icon
def help_circle(i):
    i.shadow(rx=30)
    i.solid(C(48, 46, 34), 'lapis')
    i.stroke('M38 35 Q38 25 48 25 Q58 25 58 34 Q58 41 48 45 V50', 'paper', 7.5, depth=2)
    i.solid(C(48, 62, 4.8), 'apricot', depth=2)


@icon
def mic(i):
    i.shadow(rx=26)
    i.stroke('M28 46 A20 20 0 0 0 68 46 M48 66 V78 M34 78 H62', 'apricot', 7, depth=2)
    i.solid(R(34, 12, 28, 42, 14), 'lapis')
    for y in (24, 32, 40):
        i.flat(R(40, y, 16, 3.2, 1.6), '#FFFFFF', 0.35)


@icon
def star(i):
    import math
    i.shadow(rx=30)
    pts = []
    for k in range(10):
        a = math.pi * 2 * k / 10 - math.pi / 2
        r = 36 if k % 2 == 0 else 16
        pts.append(f'{48 + r * math.cos(a):.1f} {48 + r * math.sin(a):.1f}')
    i.solid(P('M' + ' L'.join(pts) + ' Z'), 'apricot')
    i.flat(C(48, 48, 7), '#FFFFFF', 0.25)


@icon
def calendar(i):
    i.shadow(rx=34)
    i.solid(R(14, 20, 68, 60, 11), 'paper')
    i.solid(P('M14 31 Q14 20 25 20 H71 Q82 20 82 31 V38 H14 Z'), 'lapis', depth=2)
    i.solid(R(28, 10, 8, 18, 4), 'apricot', depth=2)
    i.solid(R(60, 10, 8, 18, 4), 'apricot', depth=2)
    for row, y in enumerate((46, 60)):
        for col, x in enumerate((25, 42, 59)):
            if row == 1 and col == 2:
                i.solid(R(x, y, 12, 10, 3.5), 'apricot', depth=1.5, gloss=False)
            else:
                i.flat(R(x, y, 12, 10, 3.5), '#DCE2F7')


@icon
def compass(i):
    i.shadow(rx=30)
    i.solid(C(48, 46, 34), 'lapis')
    i.solid(C(48, 46, 26), 'paper', depth=0)
    i.solid(P('M48 24 L56 46 L48 52 L40 46 Z'), 'red', depth=1.5, transform='rotate(35 48 46)')
    i.solid(P('M48 68 L56 46 L48 40 L40 46 Z'), 'lapis2', depth=1.5, transform='rotate(35 48 46)')
    i.solid(C(48, 46, 5), 'apricot', depth=1, gloss=False)


# ---------------- категории услуг и разделы каталога ----------------
@icon
def droplets(i):
    # Сантехник: две глянцевые капли воды
    i.shadow(rx=30)
    i.solid(P('M38 14 C38 14 14 44 14 58 A24 24 0 0 0 62 58 C62 44 38 14 38 14 Z'), 'lapis')
    i.flat(E(29, 55, 4.5, 9), '#FFFFFF', 0.45, transform='rotate(-15 29 55)')
    i.solid(P('M69 24 C69 24 55 42 55 51 A14 14 0 0 0 83 51 C83 42 69 24 69 24 Z'), 'lapis2', depth=3)
    i.flat(E(64, 49, 2.8, 5.5), '#FFFFFF', 0.5, transform='rotate(-15 64 49)')


@icon
def zap(i):
    # Электрик: объёмная молния
    i.shadow(rx=26)
    i.solid(P('M54 8 L20 50 H44 L38 84 L76 40 H52 Z'), 'apricot')
    i.flat(P('M52 16 L28 46 H46 L43 68 L66 44 H48 Z'), '#FFFFFF', 0.18)


@icon
def laptop(i):
    # Ремонт техники: ноутбук
    i.shadow(rx=38)
    i.solid(R(16, 16, 64, 44, 7), 'lapis')
    i.solid(R(22, 22, 52, 32, 4), 'glass', depth=0)
    i.flat(R(30, 30, 22, 4, 2), '#8E9AE0', 0.7)
    i.flat(R(30, 38, 32, 4, 2), '#B9C1E6', 0.8)
    i.solid(P('M8 62 H88 L82 76 Q80 80 74 80 H22 Q16 80 14 76 Z'), 'paper')
    i.flat(R(40, 67, 16, 4, 2), '#C9BC9F')


@icon
def sofa(i):
    # Сборка мебели: уютный диван
    i.shadow(rx=40)
    for x in (18, 72):
        i.solid(R(x, 70, 6, 10, 3), 'ink', depth=1)
    i.solid(R(18, 22, 60, 30, 10), 'lapis')
    i.solid(R(18, 44, 60, 22, 7), 'apricot')
    i.flat(R(47, 44, 2, 22, 1), '#B8661A', 0.35)
    i.solid(R(8, 38, 14, 34, 7), 'lapis2', depth=3)
    i.solid(R(74, 38, 14, 34, 7), 'lapis2', depth=3)


@icon
def paint_roller(i):
    i.shadow(rx=28)
    i.stroke('M76 26 H82 V42 Q82 48 76 48 H48 V58', 'ink', 5.5, depth=2)
    i.solid(R(14, 14, 60, 24, 9), 'apricot')
    i.flat(R(22, 20, 44, 5, 2.5), '#FFFFFF', 0.35)
    i.solid(R(41, 56, 14, 26, 6), 'lapis')


@icon
def package_box(i):
    i.shadow(rx=36)
    i.solid(R(16, 36, 64, 44, 7), 'cream')
    i.solid(R(12, 22, 72, 18, 6), 'apricot')
    i.solid(R(42, 22, 12, 58, 2), 'lapis', depth=0)
    i.flat(R(24, 58, 14, 5, 2.5), '#D3B27E')
    i.flat(R(24, 66, 10, 4, 2), '#D3B27E')


@icon
def house(i):
    i.shadow(rx=36)
    i.solid(R(20, 42, 56, 38, 6), 'paper')
    i.solid(R(41, 54, 16, 26, 4), 'lapis', depth=0)
    i.flat(C(53, 67, 2), '#F5DDB4')
    i.solid(R(26, 52, 11, 11, 3), 'apricot', depth=1, gloss=False)
    i.solid(R(60, 52, 11, 11, 3), 'apricot', depth=1, gloss=False)
    i.solid(P('M48 12 L84 42 Q87 45 83 48 H13 Q9 45 12 42 Z'), 'red')


@icon
def pill(i):
    i.shadow(rx=30)
    tr = 'translate(48 46) rotate(-45)'
    i.solid(R(-32, -15, 64, 30, 15), 'paper', depth=4, transform=tr)
    i.solid(P('M-17 -15 H0 V15 H-17 A15 15 0 0 1 -17 -15 Z'), 'red', depth=0, transform=tr)
    i.flat(R(-22, -9, 14, 5, 2.5), '#FFFFFF', 0.45, transform=tr)


@icon
def car(i):
    i.shadow(rx=40)
    i.solid(P('M22 44 L30 24 Q33 18 40 18 H58 Q65 18 68 24 L76 44 Z'), 'lapis2', depth=2)
    i.flat(P('M29 42 L35 27 Q37 23 41 23 H57 Q61 23 63 27 L69 42 Z'), '#DCE2F7')
    i.solid(R(10, 40, 76, 26, 10), 'lapis')
    i.solid(R(16, 48, 10, 7, 3.5), 'apricot', depth=1, gloss=False)
    i.solid(R(70, 48, 10, 7, 3.5), 'apricot', depth=1, gloss=False)
    for cx in (26, 70):
        i.solid(C(cx, 68, 10), 'ink', depth=2)
        i.flat(C(cx, 68, 4.5), '#EEE6D4')


@icon
def utensils(i):
    i.shadow(rx=34)
    i.solid(C(48, 48, 32), 'paper')
    i.solid(C(48, 48, 22), 'cream', depth=0)
    # вилка слева и нож/ложка справа
    i.solid(R(15, 42, 7, 34, 3.5) + R(12, 18, 13, 24, 5), 'lapis', depth=2)
    i.flat(R(16.5, 18, 2, 14, 1), '#FCF9F2')
    i.flat(R(20.5, 18, 2, 14, 1), '#FCF9F2')
    i.solid(R(74, 42, 7, 34, 3.5) + E(77.5, 29, 7.5, 13), 'apricot', depth=2)


@icon
def gift(i):
    i.shadow(rx=34)
    i.solid(R(18, 38, 60, 42, 7), 'apricot')
    i.solid(R(12, 26, 72, 16, 6), 'apricot')
    i.solid(R(42, 26, 12, 54, 2), 'red', depth=0)
    i.solid(E(38, 20, 11, 7), 'red', depth=2, transform='rotate(-18 38 20)')
    i.solid(E(58, 20, 11, 7), 'red', depth=2, transform='rotate(18 58 20)')
    i.solid(C(48, 24, 5.5), 'red', depth=1)


@icon
def heart(i):
    i.shadow(rx=28)
    i.solid(P('M48 78 C48 78 14 58 14 34 A19 19 0 0 1 48 24 A19 19 0 0 1 82 34 C82 58 48 78 48 78 Z'), 'red')
    i.flat(E(31, 33, 6, 4), '#FFFFFF', 0.45, transform='rotate(-30 31 33)')


@icon
def flower(i):
    import math
    i.shadow(rx=24)
    i.stroke('M48 46 V80', 'leaf', 7, depth=2)
    i.solid(E(36, 66, 9, 5), 'leaf', depth=2, transform='rotate(28 36 66)')
    i.solid(E(60, 62, 9, 5), 'leaf', depth=2, transform='rotate(-28 60 62)')
    petals = ''.join(
        C(round(48 + 15 * math.cos(math.pi * 2 * k / 5 - math.pi / 2), 1),
          round(34 + 15 * math.sin(math.pi * 2 * k / 5 - math.pi / 2), 1), 11)
        for k in range(5)
    )
    i.solid(petals, 'red', depth=3)
    i.solid(C(48, 34, 10), 'apricot', depth=2)


@icon
def sparkles(i):
    i.shadow(rx=30)
    i.solid(P('M44 10 L51 34 L75 41 L51 48 L44 72 L37 48 L13 41 L37 34 Z'), 'apricot')
    i.solid(P('M74 14 L77 23 L86 26 L77 29 L74 38 L71 29 L62 26 L71 23 Z'), 'lapis2', depth=2)
    i.solid(P('M70 54 L73 62 L81 65 L73 68 L70 76 L67 68 L59 65 L67 62 Z'), 'lapis', depth=2)


@icon
def shirt(i):
    i.shadow(rx=34)
    i.solid(P('M32 16 Q48 26 64 16 L84 28 L76 46 L68 42 V78 Q68 82 64 82 H32 Q28 82 28 78 V42 L20 46 L12 28 Z'), 'lapis')
    i.solid(P('M34 16 Q48 28 62 16 Q56 30 48 30 Q40 30 34 16 Z'), 'apricot', depth=1, gloss=False)
    i.solid(R(52, 42, 10, 10, 2.5), 'apricot', depth=1, gloss=False)


@icon
def book(i):
    i.shadow(rx=38)
    i.solid(P('M12 22 Q30 16 48 24 Q66 16 84 22 V74 Q66 68 48 76 Q30 68 12 74 Z'), 'lapis')
    i.solid(P('M17 26 Q32 21 47 28 V69 Q32 63 17 68 Z'), 'paper', depth=0)
    i.solid(P('M79 26 Q64 21 49 28 V69 Q64 63 79 68 Z'), 'paper', depth=0)
    for y in (37, 46, 55):
        i.flat(R(23, y, 18, 3.5, 1.75), '#B9C1E6')
        i.flat(R(55, y, 18, 3.5, 1.75), '#B9C1E6')
    i.solid(P('M62 24 H72 V44 L67 39 L62 44 Z'), 'apricot', depth=1, gloss=False)


@icon
def baby(i):
    # Детские товары: милая соска-пустышка
    i.shadow(rx=28)
    i.stroke('M36 62 A12 12 0 1 0 60 62', 'lapis', 6.5, depth=2)
    i.solid(E(48, 28, 12, 16), 'cream', depth=2)
    i.solid(R(20, 38, 56, 20, 10), 'apricot')
    i.solid(C(48, 48, 10), 'lapis', depth=2)


@icon
def paw(i):
    # Зоотовары: объёмная лапка
    i.shadow(rx=30)
    i.solid(P('M48 42 C34 42 26 52 26 62 C26 72 34 76 48 74 C62 76 70 72 70 62 C70 52 62 42 48 42 Z'), 'lapis')
    for cx, cy, rot in ((22, 38, -22), (38, 24, -8), (58, 24, 8), (74, 38, 22)):
        i.solid(E(cx, cy, 8, 10.5), 'apricot', depth=2.5, transform=f'rotate({rot} {cx} {cy})')


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob('*.svg'):
        old.unlink()
    for name, fn in ICONS.items():
        ic = Icon(name)
        fn(ic)
        (OUT / f'{name}.svg').write_text(ic.svg(), encoding='utf-8')
    print(f'{len(ICONS)} icons -> {OUT}')
    print(' '.join(ICONS))


if __name__ == '__main__':
    main()
