import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Объёмные иконки интерфейса (assets/icons/3d, генератор — tool/icons3d/make_icons3d.py).
///
/// Для крупных, «смысловых» мест: нижнее меню, пустые состояния, пункты профиля,
/// преимущества на главной. Мелкие служебные глифы (крестик, шевроны, плюс/минус,
/// галочка внутри кнопок) остаются линейными Lucide — объём на 14–18 px не читается.
abstract final class Art {
  static const note = 'note';
  static const grid = 'grid';
  static const basket = 'basket';
  static const receipt = 'receipt';
  static const user = 'user';
  static const cash = 'cash';
  static const truck = 'truck';
  static const shieldCheck = 'shield_check';
  static const moon = 'moon';
  static const clock = 'clock';
  static const chat = 'chat';
  static const bike = 'bike';
  static const phone = 'phone';
  static const phoneCheck = 'phone_check';
  static const plane = 'plane';
  static const mail = 'mail';
  static const mapPin = 'map_pin';
  static const store = 'store';
  static const document = 'document';
  static const lockShield = 'lock_shield';
  static const logout = 'logout';
  static const trash = 'trash';
  static const search = 'search';
  static const searchEmpty = 'search_empty';
  static const noInternet = 'no_internet';
  static const alert = 'alert';
  static const image = 'image';
  static const success = 'success';
  static const boxMissing = 'box_missing';
  static const camera = 'camera';
  static const percent = 'percent';
  static const scale = 'scale';
  static const hammer = 'hammer';
  static const bot = 'bot';
  static const settings = 'settings';
  static const cancel = 'cancel';
  static const refresh = 'refresh';

  /// Трубка «позвонить» (как значок приложения «Телефон»); [phone] — сам смартфон.
  static const call = 'call';
  static const brickWall = 'brick_wall';
  static const wrench = 'wrench';
  static const info = 'info';
  static const helpCircle = 'help_circle';
  static const mic = 'mic';
  static const star = 'star';
  static const calendar = 'calendar';
  static const compass = 'compass';
  static const droplets = 'droplets';
  static const zap = 'zap';
  static const laptop = 'laptop';
  static const sofa = 'sofa';
  static const paintRoller = 'paint_roller';
  static const packageBox = 'package_box';
  static const house = 'house';
  static const pill = 'pill';
  static const car = 'car';
  static const utensils = 'utensils';
  static const gift = 'gift';
  static const heart = 'heart';
  static const flower = 'flower';
  static const sparkles = 'sparkles';
  static const shirt = 'shirt';
  static const book = 'book';
  static const baby = 'baby';
  static const paw = 'paw';

  static const all = [
    note, grid, basket, receipt, user, cash, truck, shieldCheck, moon, clock, chat, bike, phone, phoneCheck, plane, //
    mail, mapPin, store, document, lockShield, logout, trash, search, searchEmpty, noInternet, alert, image, success,
    boxMissing, camera, percent, scale, hammer, bot, settings, cancel, refresh, call, brickWall, wrench, info,
    helpCircle, mic, star, calendar, compass, droplets, zap, laptop, sofa, paintRoller, packageBox, house, pill, car,
    utensils, gift, heart, flower, sparkles, shirt, book, baby, paw,
  ];

  static String path(String name) => 'assets/icons/3d/$name.svg';

  /// Объёмная пара для линейной иконки (null — объёмной версии нет, остаётся линейная).
  static String? forIcon(IconData icon) => _byLucide[icon];

  static final Map<IconData, String> _byLucide = {
    LucideIcons.notebookPen: note,
    LucideIcons.layoutGrid: grid,
    LucideIcons.shoppingBasket: basket,
    LucideIcons.receiptText: receipt,
    LucideIcons.userRound: user,
    LucideIcons.logIn: user,
    LucideIcons.banknote: cash,
    LucideIcons.truck: truck,
    LucideIcons.badgeCheck: shieldCheck,
    LucideIcons.moon: moon,
    LucideIcons.clock: clock,
    LucideIcons.messagesSquare: chat,
    LucideIcons.messageCircle: chat,
    LucideIcons.bike: bike,
    LucideIcons.phone: call,
    LucideIcons.phoneCall: call,
    LucideIcons.smartphone: phone,
    LucideIcons.send: plane,
    LucideIcons.mail: mail,
    LucideIcons.mapPin: mapPin,
    LucideIcons.store: store,
    LucideIcons.fileText: document,
    LucideIcons.fileQuestion: document,
    LucideIcons.shieldCheck: lockShield,
    LucideIcons.logOut: logout,
    LucideIcons.trash2: trash,
    LucideIcons.search: search,
    LucideIcons.searchX: searchEmpty,
    LucideIcons.wifiOff: noInternet,
    LucideIcons.circleAlert: alert,
    LucideIcons.triangleAlert: alert,
    LucideIcons.imageOff: image,
    LucideIcons.circleCheck: success,
    LucideIcons.packageX: boxMissing,
    LucideIcons.camera: camera,
    LucideIcons.percent: percent,
    LucideIcons.scale: scale,
    LucideIcons.hammer: hammer,
    LucideIcons.bot: bot,
    LucideIcons.settings: settings,
    LucideIcons.circleX: cancel,
    LucideIcons.rotateCcw: refresh,
    LucideIcons.rotateCw: refresh,
    LucideIcons.refreshCw: refresh,
    LucideIcons.repeat2: refresh,
    LucideIcons.check: success,
    LucideIcons.packageCheck: success,
    LucideIcons.listChecks: receipt,
    LucideIcons.messageSquarePlus: chat,
    LucideIcons.sendHorizontal: plane,
    LucideIcons.images: image,
    LucideIcons.imagePlus: image,
    LucideIcons.brickWall: brickWall,
    LucideIcons.wrench: wrench,
    LucideIcons.info: info,
    LucideIcons.circleHelp: helpCircle,
    LucideIcons.mic: mic,
    LucideIcons.star: star,
    LucideIcons.calendarClock: calendar,
    LucideIcons.navigation: compass,
    LucideIcons.route: compass,
    LucideIcons.droplets: droplets,
    LucideIcons.zap: zap,
    LucideIcons.laptop: laptop,
    LucideIcons.sofa: sofa,
    LucideIcons.paintRoller: paintRoller,
    LucideIcons.package: packageBox,
    LucideIcons.house: house,
    LucideIcons.pill: pill,
    LucideIcons.car: car,
    LucideIcons.utensils: utensils,
    LucideIcons.gift: gift,
    LucideIcons.heart: heart,
    LucideIcons.flower: flower,
    LucideIcons.sparkles: sparkles,
    LucideIcons.shirt: shirt,
    LucideIcons.bookOpen: book,
    LucideIcons.baby: baby,
    LucideIcons.dog: paw,
    LucideIcons.loaderCircle: clock,
  };
}

/// Объёмная иконка. [muted] — приглушённая (неактивная вкладка): частично обесцвечена и прозрачнее.
class Icon3D extends StatelessWidget {
  const Icon3D(this.name, {super.key, this.size = 40, this.muted = false, this.semanticLabel});

  final String name;
  final double size;
  final bool muted;
  final String? semanticLabel;

  static const _desaturate = ColorFilter.matrix(<double>[
    0.55, 0.35, 0.10, 0, 0, //
    0.20, 0.70, 0.10, 0, 0,
    0.20, 0.35, 0.45, 0, 0,
    0, 0, 0, 0.72, 0,
  ]);

  /// Заранее разобрать все SVG (в фоне, при старте): иначе каждая иконка при первом показе
  /// компилируется в изоляте и «вспыхивает» с задержкой — заметно на вкладках и в списках.
  static Future<void> precacheAll() => Future.wait([for (final n in Art.all) SvgAssetLoader(Art.path(n)).loadBytes(null)]);

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary: векторная картинка растеризуется один раз и не перерисовывается,
    // пока рядом скроллится/анимируется остальной интерфейс.
    return RepaintBoundary(
      child: SvgPicture.asset(
        Art.path(name),
        width: size,
        height: size,
        colorFilter: muted ? _desaturate : null,
        semanticsLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
      ),
    );
  }
}

/// Фирменная иконка на месте линейной: если у [icon] есть объёмная пара — рисуем её
/// (чуть крупнее, но в том же месте разметки), иначе обычную линейную иконку.
class BrandIcon extends StatelessWidget {
  const BrandIcon(this.icon, {super.key, this.size = 18, this.color, this.muted = false});

  final IconData icon;

  /// Размер линейной иконки, которую заменяем (место в разметке не меняется).
  final double size;
  final Color? color;
  final bool muted;

  /// У объёмной иконки по краям тень и поля — визуально она мельче, поэтому рисуем крупнее.
  static const double scale = 1.5;

  @override
  Widget build(BuildContext context) {
    final art = Art.forIcon(icon);
    if (art == null) return Icon(icon, size: size, color: color);
    final big = size * scale;
    return SizedBox.square(
      dimension: size,
      child: OverflowBox(
        minWidth: big,
        maxWidth: big,
        minHeight: big,
        maxHeight: big,
        child: Icon3D(art, size: big, muted: muted),
      ),
    );
  }
}
