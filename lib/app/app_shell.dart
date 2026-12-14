import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import '../ui/core/app_theme.dart';
import 'app_locale.dart';
import 'portfolio_content.dart';
import 'site_metadata.dart';

class PortfolioAppShell extends StatefulWidget {
  const PortfolioAppShell({
    super.key,
    required this.pageBuilder,
    this.locale,
    this.initialRoute,
    this.hostname,
  });

  final Widget Function(RouteSettings) pageBuilder;
  final Locale? locale;
  final String? initialRoute;
  final String? hostname;

  @override
  State<PortfolioAppShell> createState() => _PortfolioAppShellState();
}

class _PortfolioAppShellState extends State<PortfolioAppShell> {
  late final _routeProvider = PlatformRouteInformationProvider(
    initialRouteInformation: RouteInformation(
      uri: Uri.parse(
        widget.initialRoute ??
            WidgetsBinding.instance.platformDispatcher.defaultRouteName,
      ),
    ),
  );
  late final _router = _PortfolioRouter(_buildRoute, _generateInitialRoutes);

  bool get _isLiveHost =>
      (widget.hostname ?? Uri.base.host) == PortfolioContent.watchHost;

  @override
  void dispose() {
    _routeProvider.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
    theme: buildAppTheme(),
    locale: widget.locale,
    localeListResolutionCallback: (locales, supportedLocales) =>
        AppLocale.resolve(locales),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routeInformationProvider: _routeProvider,
    routeInformationParser: const _PortfolioRouteParser(),
    routerDelegate: _router,
  );

  Route<void> _buildRoute(RouteSettings settings) {
    final path = portfolioRoutePath(settings.name);
    return MaterialPageRoute<void>(
      settings: settings,
      builder: (context) {
        final pathLocale = portfolioPathLocale(path);
        final page = _RouteMetadata(
          watch: _isLiveHost && path == '/',
          entryLanguage: pathLocale?.languageCode,
          child: widget.pageBuilder(settings),
        );
        return pathLocale == null
            ? page
            : Localizations.override(
                context: context,
                locale: widget.locale ?? pathLocale,
                child: page,
              );
      },
    );
  }

  List<Route<dynamic>> _generateInitialRoutes(String route) {
    final path = portfolioRoutePath(route);
    if (path == null ||
        path == '/' ||
        portfolioPathLocale(path) != null ||
        _isLiveHost ||
        const {'/watch', '/pt/watch', '/en/watch'}.contains(path)) {
      return [_buildRoute(RouteSettings(name: path == null ? '/' : route))];
    }

    final names = <String>['/'];
    var name = '';
    for (final part in path.substring(1).split('/')) {
      name += '/$part';
      names.add(name);
    }
    // Match by path but keep the browser's original URL on the active route.
    names[names.length - 1] = route;
    return [for (final name in names) _buildRoute(RouteSettings(name: name))];
  }
}

class _PortfolioRouteParser extends RouteInformationParser<Uri> {
  const _PortfolioRouteParser();

  @override
  Future<Uri> parseRouteInformation(RouteInformation routeInformation) =>
      SynchronousFuture(routeInformation.uri);

  @override
  RouteInformation restoreRouteInformation(Uri configuration) =>
      RouteInformation(uri: configuration);
}

// Leave browser history to Router; Navigator manages the in-document routes.
class _PortfolioRouter extends RouterDelegate<Uri>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Uri> {
  _PortfolioRouter(this.buildRoute, this.initialRoutes);

  final RouteFactory buildRoute;
  final List<Route<dynamic>> Function(String) initialRoutes;
  Uri _address = Uri(path: '/');
  @override
  GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  Uri get currentConfiguration => _address;

  @override
  Future<void> setNewRoutePath(Uri configuration) {
    if (_address != configuration) {
      _address = configuration;
      navigatorKey = GlobalKey<NavigatorState>();
    }
    return SynchronousFuture(null);
  }

  @override
  Widget build(BuildContext context) => Navigator(
    key: navigatorKey,
    clipBehavior: Clip.none,
    routeTraversalEdgeBehavior: kIsWeb
        ? TraversalEdgeBehavior.leaveFlutterView
        : TraversalEdgeBehavior.parentScope,
    initialRoute: _address.toString(),
    onGenerateInitialRoutes: (_, route) => initialRoutes(route),
    onGenerateRoute: buildRoute,
  );
}

class _RouteMetadata extends StatefulWidget {
  const _RouteMetadata({
    required this.watch,
    required this.entryLanguage,
    required this.child,
  });

  final bool watch;
  final String? entryLanguage;
  final Widget child;

  @override
  State<_RouteMetadata> createState() => _RouteMetadataState();
}

class _RouteMetadataState extends State<_RouteMetadata> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final strings = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final entryLanguage = widget.entryLanguage;
    final cardStrings = lookupAppLocalizations(Locale(entryLanguage ?? 'pt'));
    if (ModalRoute.isCurrentOf(context) == false) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      if (Localizations.localeOf(context).languageCode != language) return;
      updateSiteMetadata(
        language: language,
        title: widget.watch ? strings.watchTitle : strings.appTitle,
        description: widget.watch ? null : strings.siteDescription,
        entryLanguage: entryLanguage,
        cardDescription: cardStrings.siteDescription,
        cardImageAlt: cardStrings.sitePreviewImageAlt,
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Locale? portfolioPathLocale(String? path) => switch (path) {
  '/pt' => const Locale('pt'),
  '/en' => const Locale('en'),
  _ => null,
};

final _trailingSlashes = RegExp(r'/+$');

String? portfolioRoutePath(String? name) {
  if (name == null) return null;
  final path = Uri.tryParse(name)?.path;
  if (path == null || !path.startsWith('/')) return null;
  final trimmed = path.replaceFirst(_trailingSlashes, '');
  return trimmed.isEmpty ? '/' : trimmed;
}
