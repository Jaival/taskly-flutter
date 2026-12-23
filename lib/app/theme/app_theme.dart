import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_motion.dart';
import 'app_palette.dart';
import 'app_spacing.dart';
import 'device_colors.dart';
import 'label_colors.dart';
import 'priority_colors.dart';

typedef TextThemeBuilder = TextTheme Function(TextTheme base);

/// Pairs bundled Space Grotesk for headings and counters with DM Sans for UI
/// body copy so offline first-launches never fetch or flash fonts.
TextTheme _studioPinboardTextTheme(TextTheme base) {
  final body = base.apply(fontFamily: 'DM Sans');
  TextStyle? heading(TextStyle? style, {FontWeight? weight}) => style?.copyWith(
    fontFamily: 'Space Grotesk',
    fontWeight: weight ?? style.fontWeight,
  );
  return body.copyWith(
    displayLarge: heading(base.displayLarge, weight: FontWeight.w600),
    displayMedium: heading(base.displayMedium, weight: FontWeight.w600),
    displaySmall: heading(base.displaySmall, weight: FontWeight.w600),
    headlineLarge: heading(base.headlineLarge, weight: FontWeight.w600),
    headlineMedium: heading(base.headlineMedium, weight: FontWeight.w600),
    headlineSmall: heading(base.headlineSmall, weight: FontWeight.w600),
    titleLarge: heading(base.titleLarge, weight: FontWeight.w600),
    titleMedium: heading(base.titleMedium, weight: FontWeight.w600),
  );
}

/// Builds the app's Studio Pinboard themes: pinned crisp cards over a quiet
/// tinted board surface, with the palette's accent kept for actions and focus.
class AppTheme {
  const AppTheme({this.textThemeBuilder = _studioPinboardTextTheme});

  /// Applies the app font. Tests may replace this to use the test font metrics.
  final TextThemeBuilder textThemeBuilder;

  /// The themes for [palette]. [deviceColors] are for [AppPalette.device].
  ThemeData light(AppPalette palette, {DeviceColors? deviceColors}) =>
      build(palette.tokens(Brightness.light, deviceColors: deviceColors));
  ThemeData dark(AppPalette palette, {DeviceColors? deviceColors}) =>
      build(palette.tokens(Brightness.dark, deviceColors: deviceColors));

  ThemeData build(PaletteTokens t) {
    final colorScheme = ColorScheme(
      brightness: t.brightness,
      primary: t.primary,
      onPrimary: t.onPrimary,
      primaryContainer: t.primarySoft,
      onPrimaryContainer: t.foreground,
      // Navigation indicators and selected segments use the secondary
      // colours: a wash of the accent, like a selected row.
      secondary: t.primary,
      onSecondary: t.onPrimary,
      secondaryContainer: t.primarySoft,
      onSecondaryContainer: t.foreground,
      // In-progress tasks.
      tertiary: t.medium,
      onTertiary: t.background,
      tertiaryContainer: Color.alphaBlend(
        t.medium.withValues(alpha: 0.14),
        t.background,
      ),
      onTertiaryContainer: t.foreground,
      error: t.destructive,
      onError: t.onDestructive,
      errorContainer: Color.alphaBlend(
        t.destructive.withValues(alpha: 0.12),
        t.background,
      ),
      onErrorContainer: t.foreground,
      surface: t.background,
      onSurface: t.foreground,
      onSurfaceVariant: t.mutedForeground,
      surfaceContainerLowest: t.isDark ? t.background : t.card,
      surfaceContainerLow: t.sidebar,
      surfaceContainer: t.sidebar,
      surfaceContainerHigh: t.muted,
      surfaceContainerHighest: t.muted,
      outline: t.outline,
      outlineVariant: t.border,
      inverseSurface: t.foreground,
      onInverseSurface: t.background,
      inversePrimary: t.primarySoft,
      shadow: Colors.black,
      scrim: Colors.black,
      // No tinting of raised surfaces: they're told apart by borders.
      surfaceTint: Colors.transparent,
    );
    final base = ThemeData(colorScheme: colorScheme);
    final border = BorderSide(color: t.border);
    RoundedRectangleBorder rounded(BorderRadius radius, [BorderSide? side]) =>
        RoundedRectangleBorder(
          borderRadius: radius,
          side: side ?? BorderSide.none,
        );
    final controlShape = WidgetStatePropertyAll<OutlinedBorder>(
      rounded(AppRadius.smAll),
    );

    final isMobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    return base.copyWith(
      textTheme: textThemeBuilder(base.textTheme),
      // Keep crisp touch ripples on mobile; use instant hover/press feedback on
      // desktop and web so frequent workspace clicks feel immediate.
      splashFactory: isMobile
          ? InkRipple.splashFactory
          : NoSplash.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          // Keep native back gestures on mobile; use snappy studio transitions
          // on desktop and web.
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: StudioPageTransitionsBuilder(),
          TargetPlatform.macOS: StudioPageTransitionsBuilder(),
          TargetPlatform.windows: StudioPageTransitionsBuilder(),
          TargetPlatform.fuchsia: StudioPageTransitionsBuilder(),
        },
      ),
      extensions: [
        PriorityColors.fromTokens(t),
        t.isDark ? LabelColors.dark : LabelColors.light,
      ],
      dividerTheme: DividerThemeData(color: t.border, space: 1),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: t.background,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: t.card,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: rounded(AppRadius.mdAll, border),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.card,
        shape: rounded(AppRadius.mdAll, border),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.card,
        modalBackgroundColor: t.card,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.md),
          ),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(t.card),
          shape: WidgetStatePropertyAll(rounded(AppRadius.smAll, border)),
          elevation: const WidgetStatePropertyAll(4),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.card,
        shape: rounded(AppRadius.smAll, border),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(t.card),
          shape: WidgetStatePropertyAll(rounded(AppRadius.smAll, border)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: t.card,
        shape: rounded(AppRadius.lgAll, border),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.card,
        border: const OutlineInputBorder(borderRadius: AppRadius.smAll),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: t.input),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.smAll,
          borderSide: BorderSide(color: t.ring, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: controlShape,
          animationDuration: AppMotion.fast,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          shape: controlShape,
          animationDuration: AppMotion.fast,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: controlShape,
          animationDuration: AppMotion.fast,
          side: WidgetStatePropertyAll(BorderSide(color: t.input)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          shape: controlShape,
          animationDuration: AppMotion.fast,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(animationDuration: AppMotion.fast),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: controlShape,
          animationDuration: AppMotion.fast,
          side: WidgetStatePropertyAll(BorderSide(color: t.input)),
        ),
      ),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 350),
      ),
      chipTheme: ChipThemeData(
        shape: rounded(AppRadius.smAll, BorderSide(color: t.input)),
      ),
      checkboxTheme: const CheckboxThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: t.primary,
        foregroundColor: t.onPrimary,
        shape: rounded(AppRadius.lgAll),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: t.background,
        indicatorColor: t.primarySoft,
        elevation: 0,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: t.sidebar,
        indicatorColor: t.primarySoft,
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: t.sidebar,
        indicatorColor: t.muted,
        indicatorShape: rounded(AppRadius.smAll),
        elevation: 0,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: t.destructive,
        textColor: t.onDestructive,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

final appThemeProvider = Provider<AppTheme>((ref) => const AppTheme());
