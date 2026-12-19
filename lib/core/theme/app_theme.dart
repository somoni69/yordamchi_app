import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Цвета по docs/design_tokens.md.
class AppColors {
  AppColors._();

  static const paper = Color(0xFFFBF8F1);
  static const surface = Color(0xFFFFFFFF);
  static const surface2 = Color(0xFFF4EFE4);
  static const ink = Color(0xFF17203A);
  static const ink2 = Color(0xFF4A5368);
  static const ink3 = Color(0xFF6B7285);
  static const line = Color(0xFFE6DFD0);
  static const lineStrong = Color(0xFFD6CCB8);
  static const lapis = Color(0xFF2B3A8F);
  static const lapisPressed = Color(0xFF22307A);
  static const lapisSoft = Color(0xFFE8EBF8);
  static const atlasBlue = Color(0xFF3D4FB0);
  static const apricot = Color(0xFFF29E38);
  static const apricotSoft = Color(0xFFFDEBD3);
  static const handnote = Color(0xFFA0560A);
  static const leaf = Color(0xFF2F7D4F);
  static const leafSoft = Color(0xFFE3F2E8);
  static const amber = Color(0xFF9A5B00);
  static const amberSoft = Color(0xFFFFF1D6);
  static const pomegranate = Color(0xFFC2362B);
  static const pomegranateSoft = Color(0xFFFBE4E1);

  /// ink @ 40% — затемнение под модалками.
  static const scrim = Color(0x6617203A);
}

class AppRadii {
  AppRadii._();

  static const double button = 14;
  static const double input = 14;
  static const double card = 20;
  static const double productCard = 22;
  static const double imagePlate = 16;
  static const double thumb = 12;
  static const double sheet = 24;
  static const double note = 8;
  static const double pill = 999;
}

class AppSpacing {
  AppSpacing._();

  /// Горизонтальный отступ страницы.
  static const double page = 16;
  static const double labelGap = 6;
}

class AppShadows {
  AppShadows._();

  static const card = [
    BoxShadow(color: Color(0x0A17203A), offset: Offset(0, 1)),
    BoxShadow(color: Color(0x5917203A), offset: Offset(0, 10), blurRadius: 30, spreadRadius: -18),
  ];

  static const pop = [
    BoxShadow(color: Color(0x0F17203A), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(color: Color(0x6617203A), offset: Offset(0, 18), blurRadius: 48, spreadRadius: -16),
  ];

  static const primaryButton = [BoxShadow(color: Color(0xCC2B3A8F), offset: Offset(0, 8), blurRadius: 20, spreadRadius: -10)];

  static const accentButton = [BoxShadow(color: Color(0xE6F29E38), offset: Offset(0, 8), blurRadius: 20, spreadRadius: -12)];

  /// Тень «записки».
  static const note = [
    BoxShadow(color: Color(0x1417203A), offset: Offset(0, 2), blurRadius: 6),
    BoxShadow(color: Color(0x3317203A), offset: Offset(0, 16), blurRadius: 32, spreadRadius: -16),
  ];
}

class AppMotion {
  AppMotion._();

  static const curve = Cubic(0.2, 0.8, 0.2, 1);
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 250);
}

/// Табличные цифры для цен/количеств.
TextStyle tabular(TextStyle style) => style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

/// Типографика: Inter — один привычный шрифт для всего интерфейса.
/// Полная кириллица, включая таджикские буквы (ғ ӣ қ ӯ ҳ ҷ).
/// Встроенный шрифт (assets/fonts, см. pubspec.yaml).
const String kFontFamily = 'Inter';

class AppText {
  AppText._();

  static TextStyle text({double size = 15, FontWeight weight = FontWeight.w400, Color color = AppColors.ink, double? height}) =>
      TextStyle(fontFamily: kFontFamily, fontSize: size, fontWeight: weight, color: color, height: height);

  static TextStyle display({double size = 20, FontWeight weight = FontWeight.w600, Color color = AppColors.ink, double? height}) =>
      TextStyle(
        fontFamily: kFontFamily,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: size >= 20 ? size * -0.02 : null,
      );

  /// Акцентные «записочные» подписи. Раньше это был рукописный Caveat;
  /// теперь Inter, а размеры, заданные под Caveat, уменьшаются до обычных.
  static TextStyle hand({double size = 26, FontWeight weight = FontWeight.w500, Color color = AppColors.ink, double? height}) => TextStyle(
    fontFamily: kFontFamily,
    fontSize: (size * 0.68).roundToDouble(),
    fontWeight: weight.value < 600 ? FontWeight.w600 : weight,
    color: color,
    height: height,
  );

  // ---- Шкала заголовков: только эти три уровня + подпись группы. Размер вручную не задаём. ----

  /// H1 26/700 — заголовок экрана (страница, товар, выборка, экран-состояние).
  static TextStyle get pageTitle => display(size: 26, weight: FontWeight.w700, height: 1.18);

  /// H2 20/700 — раздел экрана, шторка, диалог, пустое состояние, баннер.
  static TextStyle get sectionTitle => display(size: 20, weight: FontWeight.w700, height: 1.25);

  /// H2 для диалогов и шторок — тот же уровень, что и раздел.
  static TextStyle get dialogTitle => sectionTitle;

  /// H3 17/600 — заголовок карточки/пункта, шапка экрана (AppBar).
  static TextStyle get cardTitle => display(size: 17, weight: FontWeight.w600, height: 1.3);

  /// Подпись группы над списком («Помощь», «Контакты») 14/600.
  static TextStyle get groupLabel => text(size: 14, weight: FontWeight.w600, color: AppColors.ink2);

  static TextStyle get wordmark => display(size: 17, weight: FontWeight.w700);

  /// Цена 17/600, табличные цифры.
  static TextStyle get price => tabular(display(size: 17, weight: FontWeight.w600));

  /// Подпись «/кг» у цены.
  static TextStyle get priceUnit => text(size: 12.5, color: AppColors.ink3);

  /// Старая цена (зачёркнутая).
  static TextStyle get oldPrice =>
      tabular(text(size: 12.5, color: AppColors.ink3)).copyWith(decoration: TextDecoration.lineThrough, decorationColor: AppColors.ink3);

  static TextStyle get body => text(size: 16, height: 1.5);
  static TextStyle get bodyMd => text(size: 15, height: 1.45);
  static TextStyle get bodySm => text(size: 14, color: AppColors.ink2, height: 1.45);
  static TextStyle get productName => text(size: 14.5, weight: FontWeight.w500, height: 1.3);
  static TextStyle get label => text(size: 14, weight: FontWeight.w500, color: AppColors.ink2);
  static TextStyle get hint => text(size: 13, color: AppColors.ink3, height: 1.35);
  static TextStyle get error => text(size: 13, color: AppColors.pomegranate, height: 1.35);
  static TextStyle get caption => text(size: 12.5, color: AppColors.ink3);
  static TextStyle get badge => text(size: 12.5, weight: FontWeight.w600, height: 1.1);
  static TextStyle get counter => tabular(text(size: 11.5, weight: FontWeight.w700, color: AppColors.ink, height: 1));
  static TextStyle get input => text(size: 15, color: AppColors.ink);
  static TextStyle get note => hand(size: 26, weight: FontWeight.w500, height: 1.3);
  static TextStyle get handnote => hand(size: 22, weight: FontWeight.w600, color: AppColors.handnote);
}

/// Стиль системных панелей: статус-бар — лапис со светлыми иконками, навигация — белая.
const SystemUiOverlayStyle appOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: AppColors.lapis,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: AppColors.surface,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarDividerColor: AppColors.line,
);

class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final base = ThemeData(useMaterial3: true, brightness: Brightness.light, fontFamily: kFontFamily);
    final textTheme = base.textTheme.apply(fontFamily: kFontFamily).apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
    final heading = base.textTheme.apply(fontFamily: kFontFamily);

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.input),
      borderSide: BorderSide(color: c, width: w),
    );

    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.lapis,
      onPrimary: Colors.white,
      primaryContainer: AppColors.lapisSoft,
      onPrimaryContainer: AppColors.lapis,
      secondary: AppColors.apricot,
      onSecondary: AppColors.ink,
      secondaryContainer: AppColors.apricotSoft,
      onSecondaryContainer: AppColors.ink,
      tertiary: AppColors.leaf,
      onTertiary: Colors.white,
      error: AppColors.pomegranate,
      onError: Colors.white,
      errorContainer: AppColors.pomegranateSoft,
      onErrorContainer: AppColors.pomegranate,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.ink2,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.paper,
      surfaceContainer: AppColors.surface2,
      surfaceContainerHigh: AppColors.surface2,
      surfaceContainerHighest: AppColors.surface2,
      outline: AppColors.lineStrong,
      outlineVariant: AppColors.line,
      shadow: AppColors.ink,
      scrim: AppColors.scrim,
      inverseSurface: AppColors.ink,
      onInverseSurface: AppColors.paper,
      inversePrimary: AppColors.lapisSoft,
      surfaceTint: Colors.transparent,
    );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.paper,
      canvasColor: AppColors.paper,
      dividerColor: AppColors.line,
      splashFactory: InkRipple.splashFactory,
      textTheme: textTheme.copyWith(
        displayLarge: heading.displayLarge?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
        displayMedium: heading.displayMedium?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
        displaySmall: heading.displaySmall?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
        headlineLarge: heading.headlineLarge?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
        headlineMedium: heading.headlineMedium?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w700),
        headlineSmall: heading.headlineSmall?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
        titleLarge: heading.titleLarge?.copyWith(color: AppColors.ink, fontWeight: FontWeight.w600),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
      // «Назад»/«Закрыть» во всех шапках — один стиль: белый кружок с тонкой рамкой.
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const NavCircleIcon(LucideIcons.chevronLeft),
        closeButtonIconBuilder: (_) => const NavCircleIcon(LucideIcons.x),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.paper,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: appOverlayStyle,
        titleTextStyle: AppText.cardTitle,
        iconTheme: const IconThemeData(color: AppColors.ink2, size: 22),
      ),
      iconTheme: const IconThemeData(color: AppColors.ink2, size: 22),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: AppText.text(size: 15, color: AppColors.ink3),
        labelStyle: AppText.label,
        helperStyle: AppText.hint,
        errorStyle: AppText.error,
        helperMaxLines: 3,
        errorMaxLines: 3,
        border: border(AppColors.lineStrong),
        enabledBorder: border(AppColors.lineStrong),
        focusedBorder: border(AppColors.lapis, 1.5),
        errorBorder: border(AppColors.pomegranate),
        focusedErrorBorder: border(AppColors.pomegranate, 1.5),
        disabledBorder: border(AppColors.line),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: AppColors.lapis,
        selectionColor: AppColors.apricotSoft,
        selectionHandleColor: AppColors.lapis,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.lapis,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 44),
          textStyle: AppText.text(size: 15, weight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.lapis,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, 44),
          textStyle: AppText.text(size: 15, weight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.ink,
          backgroundColor: AppColors.surface,
          minimumSize: const Size(64, 44),
          side: const BorderSide(color: AppColors.lineStrong),
          textStyle: AppText.text(size: 15, weight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.lapis,
          textStyle: AppText.text(size: 15, weight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: AppColors.ink2, minimumSize: const Size(44, 44)),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.card),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.lapisSoft,
        side: const BorderSide(color: AppColors.line),
        labelStyle: AppText.text(size: 14, weight: FontWeight.w500),
        shape: const StadiumBorder(),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: AppColors.scrim,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        barrierColor: AppColors.scrim,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
        titleTextStyle: AppText.dialogTitle,
        contentTextStyle: AppText.text(size: 15, color: AppColors.ink2, height: 1.45),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: AppText.text(size: 14.5, weight: FontWeight.w500, color: AppColors.paper),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
        elevation: 0,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.lapis),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.ink3),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.lapis : AppColors.surface2),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.lapis : AppColors.lineStrong,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.lapis : null),
        side: const BorderSide(color: AppColors.lineStrong, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.lapis : AppColors.lineStrong),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.lapis,
        unselectedLabelColor: AppColors.ink3,
        indicatorColor: AppColors.lapis,
        dividerColor: AppColors.line,
        labelStyle: AppText.text(size: 14.5, weight: FontWeight.w600),
        unselectedLabelStyle: AppText.text(size: 14.5, weight: FontWeight.w500),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.ink2,
        textColor: AppColors.ink,
        titleTextStyle: AppText.text(size: 15, weight: FontWeight.w500),
        subtitleTextStyle: AppText.text(size: 13, color: AppColors.ink3),
      ),
    );
  }
}

/// Иконка навигации в шапке («назад», «закрыть»): кружок 36 (surface + рамка line), глиф 20 ink.
class NavCircleIcon extends StatelessWidget {
  const NavCircleIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.line),
      ),
      child: Icon(icon, size: 20, color: AppColors.ink),
    );
  }
}
