import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:notify_scope/notify_scope.dart';

/// Whether the app speaks Arabic. Starts with the phone's language.
final ValueNotifier<bool> arabic = ValueNotifier<bool>(
  WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'ar',
);

String tr(String en, String ar) => arabic.value ? ar : en;
String money(num value) =>
    '${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)} ${tr('SAR', 'ر.س')}';

final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();

void openPage(Widget page) =>
    navigator.currentState?.push(MaterialPageRoute<void>(builder: (_) => page));

/// What the four apps share: one [NotifyScope] above a [MaterialApp]. When the
/// language changes, the channel names in the system settings change too.
class DemoApp extends StatelessWidget {
  const DemoApp({
    super.key,
    required this.seed,
    required this.channels,
    required this.routes,
    required this.home,
    this.background = const Color(0xFFF7F7F8),
    this.optionalTopics,
    this.onAction,
  });

  final Color seed;
  final Color background;
  final List<NotifyChannel> Function() channels;
  final List<NotifyTopic> Function()? optionalTopics;
  final Map<String, NotifyRouteHandler> routes;
  final Widget home;
  final NotifyActionHandler? onAction;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: arabic,
    builder: (context, isArabic, _) => NotifyScope(
      channels: channels(),
      optionalTopics: optionalTopics?.call() ?? const [],
      routes: routes,
      onAction: onAction,
      androidSmallIcon: '@drawable/ic_notify',
      requestPermissionOnStart: true,
      child: MaterialApp(
        navigatorKey: navigator,
        debugShowCheckedModeBanner: false,
        locale: Locale(isArabic ? 'ar' : 'en'),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: _theme(),
        home: home,
      ),
    ),
  );

  ThemeData _theme() {
    final colors = ColorScheme.fromSeed(
      seedColor: seed,
      primary: seed,
      surface: Colors.white,
    );
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        systemOverlayStyle: darkBarIcons,
        titleTextStyle: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: seed.withValues(alpha: .12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}

const SystemUiOverlayStyle darkBarIcons = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
);
final SystemUiOverlayStyle lightBarIcons = darkBarIcons.copyWith(
  statusBarIconBrightness: Brightness.light,
);

const Color ink = Color(0xFF1B1C20);
const Color faint = Color(0xFF6E717A);

/// White rounded surface.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr('العربية', 'English'),
    icon: Icon(Icons.language, color: color),
    onPressed: () => arabic.value = !arabic.value,
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}
