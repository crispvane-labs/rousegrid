import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Pure Black & White Light/Dark theme and dynamic button outline system
/// matching the Diemleaf Android design system (`DiemleafTheme.kt` and
/// `DiemleafTapOutlinedButton.kt`).
///
/// Design invariants:
/// - Light Mode surfaces are pure `#FFFFFF` with pure `#000000` ink and crisp
///   `1.0` px `#000000` outlines (`21:1` contrast).
/// - Dark Mode surfaces are pure `#000000` with pure `#FFFFFF` ink and crisp
///   `1.0` px `#FFFFFF` outlines (`21:1` contrast).
/// - Interactive buttons and chips dynamically invert their fill, foreground,
///   and outline border (`1.5` px `#FFFFFF` outline on `#000000` fill in Light
///   Mode; `1.5` px `#000000` outline on `#FFFFFF` fill in Dark Mode) whenever
///   pressed or selected.
/// - Semantic error/stop accents mirror Diemleaf (`#D70015` Light / `#FF453A`
///   Dark).
class RousegridMonochromeTheme {
  const RousegridMonochromeTheme._();

  static const Color pureBlack = Color(0xFF000000);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color diemleafErrorLight = Color(0xFFD70015);
  static const Color diemleafErrorDark = Color(0xFFFF453A);

  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: pureBlack,
    onPrimary: pureWhite,
    primaryContainer: pureBlack,
    onPrimaryContainer: pureWhite,
    secondary: pureBlack,
    onSecondary: pureWhite,
    secondaryContainer: pureBlack,
    onSecondaryContainer: pureWhite,
    tertiary: pureBlack,
    onTertiary: pureWhite,
    tertiaryContainer: pureBlack,
    onTertiaryContainer: pureWhite,
    error: diemleafErrorLight,
    onError: pureWhite,
    errorContainer: pureWhite,
    onErrorContainer: diemleafErrorLight,
    surface: pureWhite,
    onSurface: pureBlack,
    onSurfaceVariant: pureBlack,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: pureWhite,
    surfaceContainerLow: pureWhite,
    surfaceContainer: pureWhite,
    surfaceContainerHigh: pureWhite,
    surfaceContainerHighest: pureWhite,
    outline: pureBlack,
    outlineVariant: pureBlack,
    shadow: Colors.transparent,
    scrim: Color(0x99000000),
    inverseSurface: pureBlack,
    onInverseSurface: pureWhite,
    inversePrimary: pureWhite,
  );

  static const ColorScheme darkColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: pureWhite,
    onPrimary: pureBlack,
    primaryContainer: pureWhite,
    onPrimaryContainer: pureBlack,
    secondary: pureWhite,
    onSecondary: pureBlack,
    secondaryContainer: pureWhite,
    onSecondaryContainer: pureBlack,
    tertiary: pureWhite,
    onTertiary: pureBlack,
    tertiaryContainer: pureWhite,
    onTertiaryContainer: pureBlack,
    error: diemleafErrorDark,
    onError: pureWhite,
    errorContainer: pureBlack,
    onErrorContainer: diemleafErrorDark,
    surface: pureBlack,
    onSurface: pureWhite,
    onSurfaceVariant: pureWhite,
    surfaceTint: Colors.transparent,
    surfaceContainerLowest: pureBlack,
    surfaceContainerLow: pureBlack,
    surfaceContainer: pureBlack,
    surfaceContainerHigh: pureBlack,
    surfaceContainerHighest: pureBlack,
    outline: pureWhite,
    outlineVariant: pureWhite,
    shadow: Colors.transparent,
    scrim: Color(0xB3000000),
    inverseSurface: pureWhite,
    onInverseSurface: pureBlack,
    inversePrimary: pureBlack,
  );

  /// Resolves the dynamic button background colour across idle, pressed,
  /// selected, and disabled states, matching `DiemleafButtonStyles`.
  static Color resolveDynamicButtonContainer({
    required bool isLight,
    required Set<WidgetState> states,
  }) {
    final baseBg = isLight ? pureWhite : pureBlack;
    final invertedBg = isLight ? pureBlack : pureWhite;
    if (states.contains(WidgetState.disabled)) {
      return baseBg;
    }
    if (states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.selected)) {
      return invertedBg;
    }
    return baseBg;
  }

  /// Resolves the dynamic button foreground/icon colour across idle, pressed,
  /// selected, and disabled states, matching `DiemleafButtonStyles`.
  static Color resolveDynamicButtonForeground({
    required bool isLight,
    required Set<WidgetState> states,
  }) {
    final baseFg = isLight ? pureBlack : pureWhite;
    final invertedFg = isLight ? pureWhite : pureBlack;
    if (states.contains(WidgetState.disabled)) {
      return baseFg.withAlpha(102);
    }
    if (states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.selected)) {
      return invertedFg;
    }
    return baseFg;
  }

  /// Resolves the dynamic button outline border (`1.0` px contrasting ink when
  /// idle; `1.5` px inverted outline when pressed/selected, or `2.0` px when
  /// keyboard-focused), matching `DiemleafButtonStyles.selectableOutlineBorder`.
  static BorderSide resolveDynamicButtonSide({
    required bool isLight,
    required Set<WidgetState> states,
  }) {
    final baseStroke = isLight ? pureBlack : pureWhite;
    final invertedStroke = isLight ? pureWhite : pureBlack;
    if (states.contains(WidgetState.disabled)) {
      return BorderSide(color: baseStroke.withAlpha(102), width: 1.0);
    }
    if (states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.selected)) {
      return BorderSide(color: invertedStroke, width: 1.5);
    }
    if (states.contains(WidgetState.focused)) {
      return BorderSide(color: baseStroke, width: 2.0);
    }
    return BorderSide(color: baseStroke, width: 1.0);
  }

  /// Builds the shared dynamic monochrome [ButtonStyle] used across
  /// [FilledButton], [OutlinedButton], [TextButton], and [ElevatedButton].
  static ButtonStyle dynamicMonochromeButtonStyle({required bool isLight}) {
    return ButtonStyle(
      elevation: const WidgetStatePropertyAll<double>(0),
      shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      backgroundColor: WidgetStateProperty.resolveWith<Color>(
        (states) =>
            resolveDynamicButtonContainer(isLight: isLight, states: states),
      ),
      foregroundColor: WidgetStateProperty.resolveWith<Color>(
        (states) =>
            resolveDynamicButtonForeground(isLight: isLight, states: states),
      ),
      iconColor: WidgetStateProperty.resolveWith<Color>(
        (states) =>
            resolveDynamicButtonForeground(isLight: isLight, states: states),
      ),
      side: WidgetStateProperty.resolveWith<BorderSide>(
        (states) => resolveDynamicButtonSide(isLight: isLight, states: states),
      ),
    );
  }

  static SystemUiOverlayStyle systemOverlayFor({required bool isLight}) {
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
      statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: isLight ? pureWhite : pureBlack,
      systemNavigationBarIconBrightness: isLight
          ? Brightness.dark
          : Brightness.light,
      systemNavigationBarDividerColor: isLight ? pureBlack : pureWhite,
    );
  }

  static ThemeData light() => _build(isLight: true);

  static ThemeData dark() => _build(isLight: false);

  static ThemeData _build({required bool isLight}) {
    final scheme = isLight ? lightColorScheme : darkColorScheme;
    final bg = isLight ? pureWhite : pureBlack;
    final fg = isLight ? pureBlack : pureWhite;
    final buttonStyle = dynamicMonochromeButtonStyle(isLight: isLight);

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      dividerColor: fg,
      splashFactory: NoSplash.splashFactory,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: fg,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: fg),
        actionsIconTheme: IconThemeData(color: fg),
        systemOverlayStyle: systemOverlayFor(isLight: isLight),
        shape: Border(bottom: BorderSide(color: fg, width: 1.0)),
      ),
      cardTheme: CardThemeData(
        color: bg,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: fg, width: 1.0),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: fg, width: 1.5),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: bg,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: fg, width: 1.0),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: fg,
        thickness: 1.0,
      ),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
      textButtonTheme: TextButtonThemeData(style: buttonStyle),
      elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
          backgroundColor: WidgetStateProperty.resolveWith<Color>(
            (states) =>
                resolveDynamicButtonContainer(isLight: isLight, states: states),
          ),
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (states) => resolveDynamicButtonForeground(
              isLight: isLight,
              states: states,
            ),
          ),
          iconColor: WidgetStateProperty.resolveWith<Color>(
            (states) => resolveDynamicButtonForeground(
              isLight: isLight,
              states: states,
            ),
          ),
          side: WidgetStateProperty.resolveWith<BorderSide>((states) {
            if (states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.selected)) {
              return BorderSide(color: bg, width: 1.5);
            }
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: fg, width: 1.5);
            }
            return BorderSide.none;
          }),
          shape: WidgetStatePropertyAll<OutlinedBorder>(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: bg,
        selectedColor: fg,
        disabledColor: bg,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        pressElevation: 0,
        checkmarkColor: bg,
        iconTheme: IconThemeData(
          color: WidgetStateColor.resolveWith(
            (states) => resolveDynamicButtonForeground(
              isLight: isLight,
              states: states,
            ),
          ),
          size: 18,
        ),
        labelStyle: TextStyle(
          color: WidgetStateColor.resolveWith(
            (states) => resolveDynamicButtonForeground(
              isLight: isLight,
              states: states,
            ),
          ),
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: TextStyle(color: bg, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        color: WidgetStateProperty.resolveWith<Color>(
          (states) =>
              resolveDynamicButtonContainer(isLight: isLight, states: states),
        ),
        side: WidgetStateBorderSide.resolveWith(
          (states) =>
              resolveDynamicButtonSide(isLight: isLight, states: states),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: bg,
        labelStyle: TextStyle(color: fg, fontWeight: FontWeight.w600),
        hintStyle: TextStyle(color: fg.withAlpha(153)),
        helperStyle: TextStyle(color: fg),
        errorStyle: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
        prefixIconColor: fg,
        suffixIconColor: fg,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: fg, width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: fg, width: 2.0),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: fg.withAlpha(102), width: 1.0),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: scheme.error, width: 2.0),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) {
            return fg.withAlpha(102);
          }
          if (states.contains(WidgetState.selected)) {
            return bg;
          }
          return fg;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) {
            return bg;
          }
          if (states.contains(WidgetState.selected)) {
            return fg;
          }
          return bg;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color>((states) {
          if (states.contains(WidgetState.disabled)) {
            return fg.withAlpha(102);
          }
          return fg;
        }),
        trackOutlineWidth: const WidgetStatePropertyAll<double>(1.5),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        backgroundColor: bg,
        collapsedBackgroundColor: bg,
        textColor: fg,
        collapsedTextColor: fg,
        iconColor: fg,
        collapsedIconColor: fg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: fg, width: 1.0),
        ),
        collapsedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: fg, width: 1.0),
        ),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: bg,
        dialBackgroundColor: bg,
        dialHandColor: fg,
        dialTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return bg;
          }
          return fg;
        }),
        hourMinuteColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return fg;
          }
          return bg;
        }),
        hourMinuteTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return bg;
          }
          return fg;
        }),
        dayPeriodColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return fg;
          }
          return bg;
        }),
        dayPeriodTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return bg;
          }
          return fg;
        }),
        dayPeriodBorderSide: BorderSide(color: fg, width: 1.0),
        entryModeIconColor: fg,
        helpTextStyle: TextStyle(color: fg, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: fg, width: 1.5),
        ),
      ),
    );
  }

  /// Builds a dynamic monochrome [ButtonStyle] for any action button across
  /// Rousegrid (`FilledButton`, `OutlinedButton`, `TextButton`, `ElevatedButton`):
  /// - When tapped (`isTapped == true`) or pressed:
  ///   - **Light Mode:** `#000000` black background, `#FFFFFF` white text & icon, `#FFFFFF` `1.5` px button outline.
  ///   - **Dark Mode:** `#FFFFFF` white background, `#000000` black text & icon, `#000000` `1.5` px button outline.
  /// - Dynamically updates across live Light/Dark mode transitions.
  static ButtonStyle tappedAwareButtonStyle({
    required bool isLight,
    required bool isTapped,
    EdgeInsetsGeometry? padding,
    Size? minimumSize,
    OutlinedBorder? shape,
    TextStyle? textStyle,
  }) {
    Set<WidgetState> withActive(Set<WidgetState> states) => <WidgetState>{
      ...states,
      if (isTapped) WidgetState.selected,
    };

    return ButtonStyle(
      elevation: const WidgetStatePropertyAll<double>(0),
      shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      padding: padding != null
          ? WidgetStatePropertyAll<EdgeInsetsGeometry>(padding)
          : null,
      minimumSize: WidgetStatePropertyAll<Size>(
        minimumSize ?? const Size(48, 48),
      ),
      textStyle: textStyle != null
          ? WidgetStatePropertyAll<TextStyle?>(textStyle)
          : null,
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        shape ?? RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      backgroundColor: WidgetStateProperty.resolveWith<Color>(
        (states) => resolveDynamicButtonContainer(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      foregroundColor: WidgetStateProperty.resolveWith<Color>(
        (states) => resolveDynamicButtonForeground(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      iconColor: WidgetStateProperty.resolveWith<Color>(
        (states) => resolveDynamicButtonForeground(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      side: WidgetStateProperty.resolveWith<BorderSide>(
        (states) => resolveDynamicButtonSide(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
    );
  }

  /// Builds a dynamic monochrome [ButtonStyle] for [IconButton] widgets so
  /// tapping an icon button turns it to black background + white icon in Light
  /// Mode and white background + black icon in Dark Mode.
  static ButtonStyle tappedAwareIconButtonStyle({
    required bool isLight,
    required bool isTapped,
  }) {
    final bg = isLight ? pureWhite : pureBlack;
    final fg = isLight ? pureBlack : pureWhite;
    Set<WidgetState> withActive(Set<WidgetState> states) => <WidgetState>{
      ...states,
      if (isTapped) WidgetState.selected,
    };

    return ButtonStyle(
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      backgroundColor: WidgetStateProperty.resolveWith<Color>(
        (states) => resolveDynamicButtonContainer(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      foregroundColor: WidgetStateProperty.resolveWith<Color>(
        (states) => resolveDynamicButtonForeground(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      iconColor: WidgetStateProperty.resolveWith<Color>(
        (states) => resolveDynamicButtonForeground(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      side: WidgetStateProperty.resolveWith<BorderSide>((states) {
        final merged = withActive(states);
        if (merged.contains(WidgetState.pressed) ||
            merged.contains(WidgetState.selected)) {
          return BorderSide(color: bg, width: 1.5);
        }
        if (merged.contains(WidgetState.focused)) {
          return BorderSide(color: fg, width: 1.5);
        }
        return BorderSide.none;
      }),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  /// Builds the dynamic monochrome [ButtonStyle] for `'Markdown Notes Folder & Live Sync'`
  /// `'Sync Now'` buttons.
  static ButtonStyle markdownSyncNowButtonStyle({
    required bool isLight,
    required bool isTappedActive,
  }) {
    return tappedAwareButtonStyle(
      isLight: isLight,
      isTapped: isTappedActive,
    );
  }
}

/// Reusable pure Black & White [ActionChip] that turns to `#000000` background
/// with `#FFFFFF` text/icon in Light Mode and `#FFFFFF` background with
/// `#000000` text/icon in Dark Mode after being tapped.
class MonochromeTrackableActionChip extends StatelessWidget {
  const MonochromeTrackableActionChip({
    super.key,
    required this.chipKey,
    required this.label,
    required this.isTapped,
    required this.onPressed,
    this.avatarIcon,
    this.tooltip,
  });

  final Key chipKey;
  final String label;
  final bool isTapped;
  final VoidCallback? onPressed;
  final IconData? avatarIcon;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    Set<WidgetState> withActive(Set<WidgetState> states) => <WidgetState>{
      ...states,
      if (isTapped) WidgetState.selected,
    };
    final activeFg = RousegridMonochromeTheme.resolveDynamicButtonForeground(
      isLight: isLight,
      states: <WidgetState>{
        if (isTapped) WidgetState.selected,
        if (onPressed == null) WidgetState.disabled,
      },
    );

    return ActionChip(
      key: chipKey,
      tooltip: tooltip,
      avatar: avatarIcon != null
          ? Icon(avatarIcon, size: 18, color: activeFg)
          : null,
      label: Text(
        label,
        style: TextStyle(
          color: activeFg,
          fontWeight: isTapped ? FontWeight.w700 : FontWeight.w600,
        ),
      ),
      color: WidgetStateProperty.resolveWith<Color>(
        (states) => RousegridMonochromeTheme.resolveDynamicButtonContainer(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      side: WidgetStateBorderSide.resolveWith(
        (states) => RousegridMonochromeTheme.resolveDynamicButtonSide(
          isLight: isLight,
          states: withActive(states),
        ),
      ),
      onPressed: onPressed,
    );
  }
}
