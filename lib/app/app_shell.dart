import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import '../ui/core/app_theme.dart';
import 'app_locale.dart';

class PortfolioAppShell extends StatelessWidget {
  const PortfolioAppShell({
    super.key,
    required this.onGenerateRoute,
    this.locale,
    this.initialRoute,
  });

  final RouteFactory onGenerateRoute;
  final Locale? locale;
  final String? initialRoute;

  @override
  Widget build(BuildContext context) => MaterialApp(
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    theme: buildAppTheme(),
    locale: locale,
    localeListResolutionCallback: (locales, supportedLocales) =>
        AppLocale.resolve(locales),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    initialRoute: _normalizeInitialRoute(initialRoute),
    onGenerateInitialRoutes: _generateInitialRoutes,
    onGenerateRoute: onGenerateRoute,
  );

  List<Route<dynamic>> _generateInitialRoutes(String route) {
    final normalized = _normalizeInitialRoute(route) ?? route;
    final names = <String>['/'];
    if (normalized != '/' && normalized.startsWith('/')) {
      var name = '';
      for (final part in normalized.substring(1).split('/')) {
        name += '/$part';
        names.add(name);
      }
    }
    return [
      for (final name in names) ?onGenerateRoute(RouteSettings(name: name)),
    ];
  }

  String? _normalizeInitialRoute(String? route) {
    if (route == null || route == '/' || !route.endsWith('/')) return route;
    return route.replaceFirst(RegExp(r'/+$'), '');
  }
}
