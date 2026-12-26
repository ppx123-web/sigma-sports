part of 'core.dart';

extension SportsStyle on BuildContext {
  bool get isLight => Theme.of(this).brightness == Brightness.light;
  Color get bg => Theme.of(this).scaffoldBackgroundColor;
  Color get card => Theme.of(this).colorScheme.surface;
  Color get well => Theme.of(this).colorScheme.surfaceContainerHighest;
  Color get ink => Theme.of(this).colorScheme.onSurface;
  Color get grey => Theme.of(this).colorScheme.onSurfaceVariant;
  Color get tint => Theme.of(this).colorScheme.primary;
  Color get sky => Theme.of(this).colorScheme.secondary;
  Color get warn => Theme.of(this).colorScheme.error;
  Color get onAccent => Theme.of(this).colorScheme.onPrimary;
  Color get line => Theme.of(this).colorScheme.outlineVariant;

  Text pageHeading(String title) => Text(
    title,
    style: isLight
        ? face(
            32,
            ink,
            FontWeight.w700,
          ).copyWith(height: 1.22, letterSpacing: -.65)
        : face(27, ink, FontWeight.w800),
  );
  EdgeInsets tabInsets({double top = 18, double bottom = 18}) =>
      EdgeInsets.fromLTRB(
        18,
        top,
        18,
        bottom + (isLight ? MediaQuery.paddingOf(this).bottom : 0),
      );
  TextStyle face(
    double size, [
    Color? color,
    FontWeight weight = FontWeight.w500,
  ]) => TextStyle(
    fontSize: size,
    color: color ?? ink,
    fontWeight: weight,
    height: isLight ? 1.32 : 1.4,
    letterSpacing: isLight && size >= 17 ? -.24 : null,
    fontFeatures: isLight ? const [FontFeature.tabularFigures()] : null,
  );
  Text heading(String s) => Text(s, style: face(18, ink, FontWeight.w700));
  Text sub(String s) => Text(
    s,
    style: isLight
        ? face(14, grey, FontWeight.w400).copyWith(height: 1.44)
        : face(13, grey),
  );
  Widget panel(List<Widget> children, {Color? color, double padding = 16}) =>
      Container(
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: color ?? card,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      );
  Widget badge(String text, {Color? color}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: (color ?? tint).withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Text(text, style: face(12, color ?? tint, FontWeight.w700)),
  );
  Widget rowTitle(String title, Widget action) => Row(
    children: [
      Expanded(child: heading(title)),
      action,
    ],
  );
  Widget message(String title, String body, VoidCallback onRetry) => panel([
    Icon(Icons.folder_off_outlined, color: warn, size: 30),
    g16,
    heading(title),
    g8,
    sub(body),
    g16,
    OutlinedButton(onPressed: onRetry, child: const Text('重试')),
  ]);
}

// Match Material's inherited text metrics during a live brightness change.
final _lightText = ThemeData.localize(
  ThemeData.light(),
  Typography.englishLike2021,
).textTheme;

ThemeData sportsTheme([Brightness brightness = Brightness.dark]) {
  final light = brightness == Brightness.light;
  final bg = light ? SigmaLight.canvas : const Color(0xff0b100f);
  final card = light ? SigmaLight.group : const Color(0xff171f1c);
  final well = light ? SigmaLight.fill : const Color(0xff222d29);
  final ink = light ? SigmaLight.label : const Color(0xfff1f7f6);
  final grey = light ? SigmaLight.secondaryLabel : const Color(0xffa6b7af);
  final primary = light ? SigmaLight.action : const Color(0xffb8f25a);
  final onAccent = light ? Colors.white : bg;
  final line = light ? SigmaLight.separator : const Color(0xff36433c);
  final nav = Color(light ? 0xffffffff : 0xff111815);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: light ? SigmaLight.blue : const Color(0xff61ad52),
        brightness: brightness,
      ).copyWith(
        primary: primary,
        primaryContainer: light ? const Color(0xffe4efff) : null,
        onPrimaryContainer: light ? primary : null,
        secondaryContainer: light ? const Color(0xffe7f1ff) : null,
        onSecondaryContainer: light ? primary : null,
        surfaceContainerLow: light ? card : null,
        surfaceContainerHigh: light ? card : null,
        surfaceTint: light ? Colors.transparent : null,
        onPrimary: onAccent,
        secondary: light ? SigmaLight.violet : const Color(0xff8bd8ff),
        onSecondary: onAccent,
        surface: card,
        surfaceContainer: card,
        surfaceContainerHighest: well,
        onSurface: ink,
        onSurfaceVariant: grey,
        outlineVariant: line,
        error: light ? SigmaLight.red : const Color(0xffffb97b),
        onError: onAccent,
      );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: bg,
    colorScheme: scheme,
    dividerColor: line,
    dividerTheme: light ? DividerThemeData(color: line, thickness: .6) : null,
    splashFactory: light ? NoSplash.splashFactory : null,
    listTileTheme: light
        ? ListTileThemeData(
            titleTextStyle: _lightText.bodyLarge!.copyWith(
              color: ink,
              fontSize: 17,
              height: 1.3,
              fontWeight: FontWeight.w500,
            ),
            subtitleTextStyle: _lightText.bodyMedium!.copyWith(
              color: grey,
              fontSize: 14,
            ),
            iconColor: grey,
          )
        : null,
    bottomSheetTheme: light
        ? BottomSheetThemeData(
            backgroundColor: card,
            modalBackgroundColor: card,
            dragHandleColor: line,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
          )
        : null,
    segmentedButtonTheme: light
        ? SegmentedButtonThemeData(
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: card,
              selectedForegroundColor: primary,
              backgroundColor: const Color(0xffe5e5eb),
              foregroundColor: ink,
              side: BorderSide.none,
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
              ),
              textStyle: _lightText.labelLarge!.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          )
        : null,
    outlinedButtonTheme: light
        ? OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: primary,
              backgroundColor: const Color(0xffe7f1ff),
              minimumSize: const Size(0, 46),
              side: BorderSide.none,
              textStyle: _lightText.labelLarge!.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
          )
        : null,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      scrolledUnderElevation: 0,
      foregroundColor: ink,
      centerTitle: light,
      titleTextStyle: light
          ? _lightText.titleLarge!.copyWith(
              color: ink,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            )
          : null,
      iconTheme: light ? IconThemeData(color: primary) : null,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: nav,
      elevation: 0,
      indicatorColor: primary.withValues(alpha: light ? .12 : .17),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? primary : grey,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final active = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 12,
          color: active ? primary : grey,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
        );
      }),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 50),
        shape: light
            ? const StadiumBorder()
            : RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        textStyle: light
            ? const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)
            : const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: well,
      border: OutlineInputBorder(
        borderSide: BorderSide.none,
        borderRadius: BorderRadius.circular(14),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: primary, width: 1.5),
        borderRadius: BorderRadius.circular(14),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: light ? ink : well,
      contentTextStyle: TextStyle(color: light ? Colors.white : ink),
    ),
  );
}

SystemUiOverlayStyle sportsOverlay(BuildContext context) {
  final style = context.isLight
      ? SystemUiOverlayStyle.dark
      : SystemUiOverlayStyle.light;
  return style.copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: context.isLight
        ? Colors.transparent
        : Theme.of(context).navigationBarTheme.backgroundColor,
    systemNavigationBarIconBrightness: context.isLight
        ? Brightness.dark
        : Brightness.light,
  );
}
