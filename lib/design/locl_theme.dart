import 'package:flutter/material.dart';
import 'locl_colors.dart';
import 'locl_tokens.dart';
import 'locl_type.dart';

/// Helles Theme im locl-Look. Wird in Etappe 2 zum App-Theme,
/// bis dahin nutzt die Designsystem-Galerie es.
class LoclTheme {
  LoclTheme._();

  static const prefKey = 'locl_dark_mode';

  /// Dunkelmodus. Beim Umschalten wird die App neu aufgebaut.
  static final dark = _DarkNotifier();

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: LoclColors.pink,
      brightness: LoclColors.dark ? Brightness.dark : Brightness.light,
    ).copyWith(
      primary: LoclColors.pink,
      onPrimary: LoclColors.pureWhite,
      secondary: LoclColors.violet,
      onSecondary: LoclColors.pureWhite,
      surface: LoclColors.white,
      onSurface: LoclColors.ink,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: LoclColors.white,
      fontFamily: LoclType.body,
      textTheme: TextTheme(
        displayLarge: LoclType.hero,
        headlineLarge: LoclType.title,
        headlineSmall: LoclType.heading,
        titleMedium: LoclType.card,
        bodyLarge: LoclType.text,
        bodyMedium: LoclType.text,
        labelLarge: LoclType.button,
        bodySmall: LoclType.meta,
      ),
      // Platzhalter und Beschriftungen in Feldern ausdrücklich in der App-Schrift.
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: LoclType.text.copyWith(fontWeight: FontWeight.w600, color: LoclColors.grey),
        labelStyle: LoclType.text.copyWith(fontWeight: FontWeight.w600, color: LoclColors.grey),
        floatingLabelStyle: LoclType.meta.copyWith(fontWeight: FontWeight.w800, color: LoclColors.ink),
        counterStyle: LoclType.meta,
        helperStyle: LoclType.meta,
        errorStyle: LoclType.meta.copyWith(color: LoclColors.pink),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: LoclColors.pink,
          foregroundColor: LoclColors.pureWhite,
          minimumSize: const Size(0, 52),
          shape: const StadiumBorder(),
          textStyle: LoclType.button,
        ),
      ),
      cardTheme: CardThemeData(
        color: LoclColors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(LoclRadius.m)),
        ),
      ),
      // Menüs wie Apples Liquid Glass: hell durchscheinend, feiner Rand, normale Schrift.
      popupMenuTheme: PopupMenuThemeData(
        color: LoclColors.white.withValues(alpha: 0.92),
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: 0.18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: LoclColors.ink.withValues(alpha: 0.08)),
        ),
        textStyle: LoclType.menu,
        labelTextStyle: WidgetStatePropertyAll(LoclType.menu),
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: LoclColors.white.withValues(alpha: 0.96),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titleTextStyle: LoclType.pageTitle,
        contentTextStyle: LoclType.text.copyWith(fontSize: 15),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        dragHandleColor: LoclColors.line,
        surfaceTintColor: Colors.transparent,
        backgroundColor: LoclColors.white,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(LoclRadius.l - 2)),
        ),
      ),
    );
  }
}

class _DarkNotifier extends ValueNotifier<bool> {
  _DarkNotifier() : super(false);

  @override
  set value(bool v) {
    LoclColors.dark = v;
    super.value = v;
  }
}
