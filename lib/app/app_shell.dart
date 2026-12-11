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
    initialRoute: initialRoute,
    onGenerateInitialRoutes: _generateInitialRoutes,
    onGenerateRoute: onGenerateRoute,
  );

  List<Route<dynamic>> _generateInitialRoutes(String route) {
    final path = portfolioRoutePath(route);
    if (path == null || path == '/') {
      return [
        ?onGenerateRoute(RouteSettings(name: path == null ? '/' : route)),
      ];
    }

    final names = <String>['/'];
    var name = '';
    for (final part in path.substring(1).split('/')) {
      name += '/$part';
      names.add(name);
    }
    // Match by path but keep the browser's original URL on the active route.
    names[names.length - 1] = route;
    return [
      for (final name in names) ?onGenerateRoute(RouteSettings(name: name)),
    ];
  }
}

final _trailingSlashes = RegExp(r'/+$');

String? portfolioRoutePath(String? name) {
  if (name == null) return null;
  final path = Uri.tryParse(name)?.path;
  if (path == null || !path.startsWith('/')) return null;
  final trimmed = path.replaceFirst(_trailingSlashes, '');
  return trimmed.isEmpty ? '/' : trimmed;
}
