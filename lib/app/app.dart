import 'package:material_ui/material_ui.dart';

import '../ui/home/home_route.dart';
import '../ui/watch/watch_view.dart';
import 'app_shell.dart';
import 'dependencies.dart';
import 'portfolio_content.dart';

class PortfolioApp extends StatefulWidget {
  const PortfolioApp({
    super.key,
    required this.dependencies,
    this.locale,
    this.initialRoute,
    this.hostname,
  });

  final AppDependencies dependencies;
  final Locale? locale;
  final String? initialRoute;
  final String? hostname;

  @override
  State<PortfolioApp> createState() => _PortfolioAppState();
}

class _PortfolioAppState extends State<PortfolioApp> {
  @override
  void didUpdateWidget(covariant PortfolioApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dependencies != widget.dependencies) {
      oldWidget.dependencies.dispose();
    }
  }

  @override
  void dispose() {
    widget.dependencies.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PortfolioAppShell(
    locale: widget.locale,
    initialRoute: widget.initialRoute,
    onGenerateRoute: (settings) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => _isWatchRoute(settings.name)
            ? WatchView(viewerUrl: widget.dependencies.watchViewerUrl)
            : HomeRoute(dependencies: widget.dependencies),
      );
    },
  );

  bool _isWatchRoute(String? routeName) {
    if (routeName == null) return false;
    final normalized = routeName == '/'
        ? routeName
        : routeName.replaceFirst(RegExp(r'/+$'), '');
    if (normalized == '/watch') return true;
    return normalized == '/' &&
        (widget.hostname ?? Uri.base.host) == PortfolioContent.watchHost;
  }
}
