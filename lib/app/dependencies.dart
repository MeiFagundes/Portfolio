import 'package:http/http.dart' as http;

import '../data/repositories/project_repository.dart';
import '../data/services/http_project_service.dart';
import '../data/services/link_launcher.dart';

class AppDependencies {
  const AppDependencies({
    required this.projectRepository,
    required this.linkLauncher,
    this.watchViewerUrl = '',
  });

  final ProjectRepository projectRepository;
  final LinkLauncher linkLauncher;
  final String watchViewerUrl;
}

/// The composition root is the only place that resolves plugin singletons.
Future<AppDependencies> createAppDependencies() async {
  return AppDependencies(
    projectRepository: DefaultProjectRepository(
      HttpProjectService(
        client: http.Client(),
        endpoint: Uri.parse(
          const String.fromEnvironment(
            'PORTFOLIO_CONTENT_URL',
            defaultValue:
                'https://meifagundesdotcom-content.web.app/v2/projects.json',
          ),
        ),
      ),
    ),
    linkLauncher: const UrlLauncherService(),
    watchViewerUrl: const String.fromEnvironment('PORTFOLIO_WATCH_URL'),
  );
}
