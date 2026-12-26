enum ProjectLinkType { launch, download, source, documentation, article, tests }

enum ProjectContextType {
  personal,
  research,
  academic,
  openSource,
  experimental,
  professional,
}

enum ProjectPlatform { android, ios, web, windows, macos, linux }

String _baseLanguage(String languageCode) =>
    languageCode.toLowerCase().split(RegExp('[-_]')).first;

class LocalizedText {
  const LocalizedText({required this.pt, required this.en});

  final String pt;
  final String en;

  String forLanguage(String languageCode) =>
      _baseLanguage(languageCode) == 'en' ? en : pt;
}

class ProjectModel {
  final String id;
  final int priority;
  final String title;
  final bool featured;
  final ProjectContext? context;
  final List<ProjectPlatform> platforms;
  final Map<String, ProjectDescription> descriptions;
  final List<String> technologies;
  final List<String> concepts;
  final ProjectImage image;
  final List<ProjectLink> links;

  ProjectModel({
    required this.id,
    this.priority = 0,
    required this.title,
    this.featured = false,
    this.context,
    List<ProjectPlatform> platforms = const [],
    required Map<String, ProjectDescription> descriptions,
    List<String> technologies = const [],
    List<String> concepts = const [],
    required this.image,
    List<ProjectLink> links = const [],
  }) : platforms = List.unmodifiable(platforms),
       descriptions = Map.unmodifiable(descriptions),
       technologies = List.unmodifiable(technologies),
       concepts = List.unmodifiable(concepts),
       links = List.unmodifiable(links);

  ProjectDescription descriptionForLanguage(String languageCode) {
    final normalized = _baseLanguage(languageCode);
    return descriptions[normalized] ?? descriptions['pt']!;
  }
}

class ProjectContext {
  final ProjectContextType type;
  final String? organization;

  const ProjectContext({required this.type, this.organization});
}

class ProjectDescription {
  final String concept;
  final String implementation;
  final List<String> technicalHighlights;

  ProjectDescription({
    required this.concept,
    required this.implementation,
    List<String> technicalHighlights = const [],
  }) : technicalHighlights = List.unmodifiable(technicalHighlights);
}

class ProjectImage {
  final String url;
  final LocalizedText? alt;

  const ProjectImage({required this.url, this.alt});
}

class ProjectLink {
  final ProjectLinkType type;
  final String uri;
  final LocalizedText? label;

  const ProjectLink({required this.type, required this.uri, this.label});

  String? labelForLanguage(String languageCode) =>
      label?.forLanguage(languageCode);
}
