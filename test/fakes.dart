import 'package:meifagundesdotcom/app/dependencies.dart';
import 'package:meifagundesdotcom/data/repositories/project_repository.dart';
import 'package:meifagundesdotcom/data/services/link_launcher.dart';
import 'package:meifagundesdotcom/models/project_model.dart';

class FakeProjectRepository implements ProjectRepository {
  FakeProjectRepository(this.loader);
  final Future<List<ProjectModel>> Function() loader;
  int calls = 0;
  Future<void>? lastAbortTrigger;

  @override
  Future<List<ProjectModel>> loadProjects({Future<void>? abortTrigger}) {
    calls++;
    lastAbortTrigger = abortTrigger;
    return loader();
  }
}

class FakeLinkLauncher implements LinkLauncher {
  bool result = true;
  String? lastUri;

  @override
  Future<bool> open(String uri) async {
    lastUri = uri;
    return result;
  }
}

AppDependencies fakeDependencies(
  FakeProjectRepository repository, [
  FakeLinkLauncher? links,
  void Function()? onDispose,
]) => AppDependencies(
  projectRepository: repository,
  linkLauncher: links ?? FakeLinkLauncher(),
  onDispose: onDispose,
);

ProjectModel sampleProject({
  String title = 'Projeto',
  String? id,
  int priority = 0,
  bool featured = false,
  ProjectContext? context,
  List<ProjectPlatform> platforms = const [],
  List<String> technologies = const ['Dart', 'Flutter'],
  List<String> concepts = const [],
  List<String> highlights = const [],
  LocalizedText? imageAlt,
  List<ProjectLink>? links,
}) => ProjectModel(
  id: id ?? 'sample-project',
  priority: priority,
  title: title,
  featured: featured,
  context: context,
  platforms: platforms,
  descriptions: {
    'pt': ProjectDescription(
      concept: 'Descrição preservada',
      implementation: 'Implementação técnica',
      technicalHighlights: highlights,
    ),
    'en': ProjectDescription(
      concept: 'Project concept',
      implementation: 'Technical implementation',
      technicalHighlights: highlights,
    ),
  },
  technologies: technologies,
  concepts: concepts,
  image: ProjectImage(url: 'https://example.com/image.png', alt: imageAlt),
  links:
      links ??
      [
        const ProjectLink(
          type: ProjectLinkType.source,
          uri: 'https://example.com',
        ),
      ],
);
