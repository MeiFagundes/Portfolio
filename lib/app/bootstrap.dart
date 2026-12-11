import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import 'app.dart';
import 'app_shell.dart';
import 'bootstrap_view_model.dart';
import 'dependencies.dart';

class PortfolioBootstrap extends StatefulWidget {
  const PortfolioBootstrap({super.key, required this.initialize, this.locale});

  final Future<AppDependencies> Function() initialize;
  final Locale? locale;

  @override
  State<PortfolioBootstrap> createState() => _PortfolioBootstrapState();
}

class _PortfolioBootstrapState extends State<PortfolioBootstrap> {
  late BootstrapViewModel _viewModel;
  late final String _initialRoute;

  @override
  void initState() {
    super.initState();
    _initialRoute = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    _viewModel = BootstrapViewModel(initialize: widget.initialize)
      ..initialize();
  }

  void _createViewModel() {
    _viewModel = BootstrapViewModel(initialize: widget.initialize)
      ..initialize();
  }

  @override
  void didUpdateWidget(covariant PortfolioBootstrap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialize != widget.initialize) {
      _viewModel.dispose();
      _createViewModel();
    }
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _viewModel,
    builder: (context, child) {
      if (_viewModel.status == BootstrapStatus.ready) {
        return PortfolioApp(
          dependencies: _viewModel.dependencies!,
          locale: widget.locale,
          initialRoute: _initialRoute,
        );
      }
      return PortfolioAppShell(
        locale: widget.locale,
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (context) {
            final strings = AppLocalizations.of(context);
            return Scaffold(
              body: Center(
                child: _viewModel.status == BootstrapStatus.error
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(strings.portfolioLoadError),
                          TextButton(
                            onPressed: _viewModel.initialize,
                            child: Text(strings.retry),
                          ),
                        ],
                      )
                    : const CircularProgressIndicator(),
              ),
            );
          },
        ),
      );
    },
  );
}
