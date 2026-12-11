import 'package:http/http.dart' as http;

import '../data/repositories/project_repository.dart';
import '../data/services/http_project_service.dart';
import '../data/services/link_launcher.dart';

class AppDependencies {
  AppDependencies({
    required this.projectRepository,
    required this.linkLauncher,
    this.watchViewerUrl = '',
    this.onDispose,
  });

  final ProjectRepository projectRepository;
  final LinkLauncher linkLauncher;
  final String watchViewerUrl;
  final void Function()? onDispose;
  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    onDispose?.call();
  }
}

/// The composition root is the only place that resolves plugin singletons.
Future<AppDependencies> createAppDependencies() async {
  final projectService = HttpProjectService(
    client: http.Client(),
    ownsClient: true,
    endpoint: Uri.parse(
      const String.fromEnvironment(
        'PORTFOLIO_CONTENT_URL',
        defaultValue:
            'https://meifagundesdotcom-content.web.app/v2/projects.json',
      ),
    ),
  );
  return AppDependencies(
    projectRepository: DefaultProjectRepository(projectService),
    linkLauncher: const UrlLauncherService(),
    watchViewerUrl: const String.fromEnvironment('PORTFOLIO_WATCH_URL'),
    onDispose: projectService.dispose,
  );
}
