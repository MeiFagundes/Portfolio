import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_web_plugins/url_strategy.dart';

import 'app/bootstrap.dart';
import 'app/dependencies.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    // Include the fragment so the first route report preserves shared links.
    setUrlStrategy(PathUrlStrategy(BrowserPlatformLocation(), true));
  }
  runApp(PortfolioBootstrap(initialize: createAppDependencies));
}
