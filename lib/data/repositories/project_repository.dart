import 'package:meifagundesdotcom/data/services/project_service.dart';
import 'package:meifagundesdotcom/models/project_model.dart';

abstract interface class ProjectRepository {
  Future<List<ProjectModel>> loadProjects({Future<void>? abortTrigger});
}

class DefaultProjectRepository implements ProjectRepository {
  static const _languages = ['pt', 'en'];

  final ProjectService _service;

  DefaultProjectRepository(this._service);

  @override
  Future<List<ProjectModel>> loadProjects({Future<void>? abortTrigger}) async {
    final documents = await _service.loadProjects(abortTrigger: abortTrigger);
    final ids = <String>{};
    for (final document in documents) {
      final id = _requiredString(document, 'id');
      if (id != id.trim()) {
        throw FormatException('Project id "$id" has surrounding whitespace.');
      }
      if (!ids.add(id)) throw FormatException('Duplicate project id "$id".');
      final priority = document['priority'];
      if (priority is! int) {
        throw FormatException('Project "$id" priority must be an integer.');
      }
    }
    final orderedDocuments = List<Map<String, dynamic>>.of(documents);
    orderedDocuments.sort((a, b) {
      final priority = (a['priority'] as int).compareTo(b['priority'] as int);
      return priority != 0
          ? priority
          : (a['id'] as String).compareTo(b['id'] as String);
    });
    final projects = orderedDocuments.map(_projectFromDocument).toList();
    return List.unmodifiable(projects);
  }

  ProjectModel _projectFromDocument(Map<String, dynamic> document) {
    final rawDescriptions = document['descriptions'];
    if (rawDescriptions is! Map ||
        !rawDescriptions.containsKey('pt') ||
        !rawDescriptions.containsKey('en')) {
      throw const FormatException(
        'Project field "descriptions" must contain Portuguese and English.',
      );
    }
    final descriptions = <String, ProjectDescription>{};
    for (final language in _languages) {
      final rawDescription = rawDescriptions[language];
      if (rawDescription is! Map) {
        throw FormatException(
          'Project description "$language" must be an object.',
        );
      }
      descriptions[language] = ProjectDescription(
        concept: _requiredString(rawDescription, 'concept'),
        implementation: _requiredString(rawDescription, 'implementation'),
        technicalHighlights: _technicalHighlights(rawDescription, language),
      );
    }
    final ptHighlights = descriptions['pt']!.technicalHighlights.length;
    final enHighlights = descriptions['en']!.technicalHighlights.length;
    if (ptHighlights != enHighlights) {
      throw const FormatException(
        'Project technical highlights must match in Portuguese and English.',
      );
    }

    final technologies = <String>[];
    final concepts = <String>[];
    final normalizedTags = <String>{};
    _readTags(
      document,
      'technologies',
      required: true,
      output: technologies,
      normalized: normalizedTags,
    );
    _readTags(
      document,
      'concepts',
      required: false,
      output: concepts,
      normalized: normalizedTags,
    );

    final rawLinks = document['links'];
    if (rawLinks is! List) {
      throw const FormatException('Project field "links" must be a list.');
    }
    final links = <ProjectLink>[];
    for (var index = 0; index < rawLinks.length; index++) {
      final rawLink = rawLinks[index];
      if (rawLink is! Map) {
        throw FormatException(
          'Project link at index $index must be an object.',
        );
      }
      final rawType = _requiredString(rawLink, 'type');
      final type = _linkType(rawType);
      final uri = _requiredString(rawLink, 'url');
      _requiredHttpUrl(uri, 'link URL');
      LocalizedText? label;
      if (rawLink.containsKey('label')) {
        label = _localizedText(rawLink['label'], 'Project link label');
      }
      links.add(ProjectLink(type: type, uri: uri, label: label));
    }

    final rawImage = document['image'];
    if (rawImage is! Map) {
      throw const FormatException('Project field "image" must be an object.');
    }
    final imageUrl = _requiredString(rawImage, 'url');
    _requiredHttpUrl(imageUrl, 'image URL');
    LocalizedText? alt;
    if (rawImage.containsKey('alt')) {
      alt = _localizedText(rawImage['alt'], 'Project image description');
    }

    final featured = document.containsKey('featured')
        ? document['featured']
        : false;
    if (featured is! bool) {
      throw const FormatException(
        'Project field "featured" must be a boolean.',
      );
    }

    final platforms = _platforms(document);
    final context = _context(document);

    return ProjectModel(
      id: _requiredString(document, 'id'),
      priority: document['priority'] as int,
      title: _requiredString(document, 'title'),
      featured: featured,
      context: context,
      platforms: platforms,
      descriptions: descriptions,
      technologies: technologies,
      concepts: concepts,
      image: ProjectImage(url: imageUrl, alt: alt),
      links: links,
    );
  }

  List<String> _technicalHighlights(Map document, String language) {
    if (!document.containsKey('technicalHighlights')) return const [];
    final raw = document['technicalHighlights'];
    if (raw is! List || raw.isEmpty || raw.length > 4) {
      throw FormatException(
        'Project "$language" technical highlights must contain 1 to 4 items.',
      );
    }
    final highlights = <String>[];
    final seen = <String>{};
    for (var index = 0; index < raw.length; index++) {
      final highlight = _requiredStringValue(raw[index], 'technicalHighlight');
      if (!seen.add(highlight)) {
        throw FormatException(
          'Project "$language" technical highlights contain a duplicate.',
        );
      }
      highlights.add(highlight);
    }
    return highlights;
  }

  void _readTags(
    Map document,
    String field, {
    required bool required,
    required List<String> output,
    required Set<String> normalized,
  }) {
    if (!document.containsKey(field)) {
      if (required) {
        throw FormatException('Project field "$field" must be a list.');
      }
      return;
    }
    final raw = document[field];
    if (raw is! List) {
      throw FormatException('Project field "$field" must be a list.');
    }
    for (final item in raw) {
      final tag = _requiredStringValue(item, field);
      if (!normalized.add(tag.trim().toLowerCase())) {
        throw FormatException('Project has duplicate tag "$tag".');
      }
      output.add(tag);
    }
  }

  List<ProjectPlatform> _platforms(Map document) {
    if (!document.containsKey('platforms')) return const [];
    final raw = document['platforms'];
    if (raw is! List) {
      throw const FormatException('Project field "platforms" must be a list.');
    }
    final platforms = <ProjectPlatform>[];
    final seen = <ProjectPlatform>{};
    for (final item in raw) {
      final name = _requiredStringValue(item, 'platform');
      final platform = switch (name) {
        'android' => ProjectPlatform.android,
        'ios' => ProjectPlatform.ios,
        'web' => ProjectPlatform.web,
        'windows' => ProjectPlatform.windows,
        'macos' => ProjectPlatform.macos,
        'linux' => ProjectPlatform.linux,
        _ => throw FormatException('Unsupported project platform "$name".'),
      };
      if (!seen.add(platform)) {
        throw FormatException('Project has duplicate platform "$name".');
      }
      platforms.add(platform);
    }
    return platforms;
  }

  ProjectContext? _context(Map document) {
    if (!document.containsKey('context')) return null;
    final raw = document['context'];
    if (raw is! Map) {
      throw const FormatException('Project field "context" must be an object.');
    }
    for (final key in raw.keys) {
      if (key != 'type' && key != 'organization') {
        throw FormatException('Unsupported project context field "$key".');
      }
    }
    final name = _requiredString(raw, 'type');
    final type = switch (name) {
      'personal' => ProjectContextType.personal,
      'research' => ProjectContextType.research,
      'academic' => ProjectContextType.academic,
      'openSource' => ProjectContextType.openSource,
      'experimental' => ProjectContextType.experimental,
      'professional' => ProjectContextType.professional,
      _ => throw FormatException('Unsupported project context type "$name".'),
    };
    final organization = raw.containsKey('organization')
        ? _requiredString(raw, 'organization')
        : null;
    return ProjectContext(type: type, organization: organization);
  }

  LocalizedText _localizedText(Object? value, String field) {
    if (value is! Map) {
      throw FormatException('$field must be an object.');
    }
    final versions = <String, String>{};
    for (final language in _languages) {
      if (!value.containsKey(language)) {
        throw FormatException('$field must contain Portuguese and English.');
      }
      versions[language] = _requiredString(value, language);
    }
    return LocalizedText(pt: versions['pt']!, en: versions['en']!);
  }

  void _requiredHttpUrl(String value, String field) {
    if (value.trim() != value ||
        RegExp(r'[\u0000-\u0020\u007f]').hasMatch(value) ||
        value.contains(r'\') ||
        RegExp(r'%(?![0-9A-Fa-f]{2})').hasMatch(value)) {
      throw FormatException('Project field "$field" must be an HTTP(S) URL.');
    }
    try {
      final uri = Uri.tryParse(value);
      if (uri == null ||
          !uri.hasScheme ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw const FormatException('Invalid HTTP(S) URL.');
      }
      if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
        throw const FormatException('Invalid HTTP(S) URL port.');
      }
      final authorityStart = value.indexOf('://') + 3;
      final authority = value
          .substring(authorityStart)
          .split(RegExp(r'[/?#]'))
          .first;
      if (authority.isEmpty ||
          authority.endsWith(':') ||
          authority.contains('@')) {
        throw const FormatException('Invalid HTTP(S) URL authority.');
      }
    } on FormatException {
      throw FormatException('Project field "$field" must be an HTTP(S) URL.');
    }
  }

  String _requiredString(Map document, String field) {
    return _requiredStringValue(document[field], field);
  }

  String _requiredStringValue(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(
        'Project field "$field" must be a non-empty string.',
      );
    }
    return value;
  }

  ProjectLinkType _linkType(String type) => switch (type) {
    'launch' => ProjectLinkType.launch,
    'download' => ProjectLinkType.download,
    'source' => ProjectLinkType.source,
    'documentation' => ProjectLinkType.documentation,
    'article' => ProjectLinkType.article,
    'tests' => ProjectLinkType.tests,
    _ => throw FormatException('Unsupported project link type "$type".'),
  };
}
