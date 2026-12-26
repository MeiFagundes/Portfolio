import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/data/repositories/project_repository.dart';
import 'package:meifagundesdotcom/data/services/project_service.dart';
import 'package:meifagundesdotcom/models/project_model.dart';

void main() {
  group('DefaultProjectRepository', () {
    test('maps v3 project fields and all known link types', () async {
      final repository = DefaultProjectRepository(
        FakeProjectService([
          _document(
            title: 'Project',
            featured: true,
            context: {'type': 'research', 'organization': 'CEFET-MG'},
            platforms: ['android', 'web'],
            concepts: ['Random Sampling'],
            descriptions: {
              'pt': {
                'concept': 'Portuguese concept',
                'implementation': 'Portuguese implementation',
                'technicalHighlights': ['Fato um.'],
              },
              'en': {
                'concept': 'English concept',
                'implementation': 'English implementation',
                'technicalHighlights': ['Fact one.'],
              },
            },
            image: {
              'url': 'https://example.com/image.png',
              'alt': {'pt': 'Captura', 'en': 'Screenshot'},
            },
            links: [
              {'type': 'launch', 'url': 'https://example.com'},
              {'type': 'download', 'url': 'https://example.com/download'},
              {'type': 'source', 'url': 'https://example.com/source'},
              {
                'type': 'documentation',
                'url': 'https://example.com/docs',
                'label': {'pt': 'Guia', 'en': 'Guide'},
              },
              {'type': 'article', 'url': 'https://example.com/article'},
              {'type': 'tests', 'url': 'https://example.com/tests'},
            ],
          ),
        ]),
      );

      final projects = await repository.loadProjects();

      expect(projects, hasLength(1));
      final project = projects.single;
      expect(project.id, 'Project-id');
      expect(project.priority, 0);
      expect(project.title, 'Project');
      expect(project.featured, isTrue);
      expect(project.context?.type, ProjectContextType.research);
      expect(project.context?.organization, 'CEFET-MG');
      expect(project.platforms, [ProjectPlatform.android, ProjectPlatform.web]);
      expect(project.technologies, ['Dart', 'Flutter']);
      expect(project.concepts, ['Random Sampling']);
      expect(project.image.url, 'https://example.com/image.png');
      expect(project.image.alt?.forLanguage('pt'), 'Captura');
      expect(project.image.alt?.forLanguage('en-US'), 'Screenshot');
      expect(project.image.alt?.forLanguage('es'), 'Captura');
      expect(project.descriptions['pt']!.concept, 'Portuguese concept');
      expect(project.descriptions['pt']!.technicalHighlights, ['Fato um.']);
      expect(
        project.descriptionForLanguage('en-US').implementation,
        'English implementation',
      );
      expect(
        project.descriptionForLanguage('es').concept,
        'Portuguese concept',
      );
      expect(project.links.map((link) => link.type), ProjectLinkType.values);
      expect(project.links[3].label?.forLanguage('pt'), 'Guia');
      expect(project.links[3].labelForLanguage('en'), 'Guide');
      expect(project.links[3].labelForLanguage('fr'), 'Guia');
    });

    test('accepts a minimum project and optional fields absent', () async {
      final repository = DefaultProjectRepository(
        FakeProjectService([_document()]),
      );
      final project = (await repository.loadProjects()).single;
      expect(project.featured, isFalse);
      expect(project.context, isNull);
      expect(project.platforms, isEmpty);
      expect(project.concepts, isEmpty);
      expect(project.image.alt, isNull);
      expect(project.descriptionForLanguage('pt').technicalHighlights, isEmpty);
    });

    test('sorts by priority and ID and returns an immutable list', () async {
      final repository = DefaultProjectRepository(
        FakeProjectService([
          _document(title: 'Second', id: 'second', priority: 2),
          _document(title: 'First', id: 'first', priority: 1),
          _document(title: 'Tie B', id: 'b', priority: 3),
          _document(title: 'Tie A', id: 'a', priority: 3),
        ]),
      );

      final projects = await repository.loadProjects();

      expect(projects.map((project) => project.title), [
        'First',
        'Second',
        'Tie A',
        'Tie B',
      ]);
      expect(projects.map((project) => project.priority), [1, 2, 3, 3]);
      expect(() => projects.add(_model('Third')), throwsUnsupportedError);
    });

    test('copies every model collection into an immutable value', () {
      final links = <ProjectLink>[
        const ProjectLink(
          type: ProjectLinkType.launch,
          uri: 'https://example.com',
        ),
      ];
      final platforms = <ProjectPlatform>[ProjectPlatform.web];
      final technologies = <String>['Dart'];
      final concepts = <String>['MVVM'];
      final highlights = <String>['Highlight'];
      final descriptions = <String, ProjectDescription>{
        'pt': ProjectDescription(
          concept: 'C',
          implementation: 'I',
          technicalHighlights: highlights,
        ),
        'en': ProjectDescription(concept: 'C', implementation: 'I'),
      };
      final project = ProjectModel(
        id: 'project',
        title: 'Project',
        platforms: platforms,
        descriptions: descriptions,
        technologies: technologies,
        concepts: concepts,
        image: const ProjectImage(url: 'https://example.com/image.png'),
        links: links,
      );
      links.clear();
      platforms.clear();
      technologies.clear();
      concepts.clear();
      highlights.clear();
      descriptions.clear();

      expect(project.links, hasLength(1));
      expect(project.platforms, [ProjectPlatform.web]);
      expect(project.technologies, ['Dart']);
      expect(project.concepts, ['MVVM']);
      expect(project.descriptions, hasLength(2));
      expect(project.descriptions['pt']!.technicalHighlights, ['Highlight']);
      expect(() => project.links.clear(), throwsUnsupportedError);
      expect(() => project.platforms.clear(), throwsUnsupportedError);
      expect(() => project.technologies.clear(), throwsUnsupportedError);
      expect(() => project.concepts.clear(), throwsUnsupportedError);
      expect(() => project.descriptions.clear(), throwsUnsupportedError);
      expect(
        () => project.descriptions['pt']!.technicalHighlights.clear(),
        throwsUnsupportedError,
      );
    });

    test('ignores unknown fields outside context', () async {
      final document =
          _document(
            descriptions: {
              'pt': {
                'concept': 'Concept',
                'implementation': 'Implementation',
                'extra': true,
              },
              'en': {'concept': 'Concept', 'implementation': 'Implementation'},
              'fr': {'concept': 'Concept', 'implementation': 'Implementation'},
            },
            image: {
              'url': 'https://example.com/image.png',
              'alt': {'pt': 'Captura', 'en': 'Screenshot', 'es': 'Captura'},
              'extra': true,
            },
            links: [
              {
                'type': 'source',
                'url': 'https://example.com',
                'label': {'pt': 'Código', 'en': 'Code', 'es': 'Código'},
                'extra': true,
              },
            ],
          )..addAll({
            'futureField': {'nested': true},
          });
      final repository = DefaultProjectRepository(
        FakeProjectService([document]),
      );
      final project = (await repository.loadProjects()).single;
      expect(project.links.single.labelForLanguage('en'), 'Code');
    });

    test(
      'rejects malformed project fields, translations, links, and images',
      () async {
        final malformedDocuments = <List<Map<String, dynamic>>>[
          [_document()..['id'] = ' project'],
          [_document()..['title'] = ''],
          [_document()..['priority'] = 'zero'],
          [_document()..['priority'] = 1.5],
          [_document()..['featured'] = 'yes'],
          [
            _document()..['descriptions'] = {'pt': {}},
          ],
          [
            _document()
              ..['descriptions'] = {
                'pt': {'concept': 'Concept', 'implementation': ' '},
                'en': {
                  'concept': 'Concept',
                  'implementation': 'Implementation',
                },
              },
          ],
          [
            _document()
              ..['descriptions'] = {
                'pt': {
                  'concept': 'C',
                  'implementation': 'I',
                  'technicalHighlights': ['One'],
                },
                'en': {'concept': 'C', 'implementation': 'I'},
              },
          ],
          [
            _document()
              ..['descriptions'] = {
                'pt': {
                  'concept': 'C',
                  'implementation': 'I',
                  'technicalHighlights': ['One'],
                },
                'en': {
                  'concept': 'C',
                  'implementation': 'I',
                  'technicalHighlights': ['One', 'Two'],
                },
              },
          ],
          [
            _document()
              ..['descriptions'] = {
                'pt': {
                  'concept': 'C',
                  'implementation': 'I',
                  'technicalHighlights': [],
                },
                'en': {
                  'concept': 'C',
                  'implementation': 'I',
                  'technicalHighlights': [],
                },
              },
          ],
          [
            _document()
              ..['descriptions'] = {
                'pt': {
                  'concept': 'C',
                  'implementation': 'I',
                  'technicalHighlights': ['One', 'One'],
                },
                'en': {
                  'concept': 'C',
                  'implementation': 'I',
                  'technicalHighlights': ['One', 'Two'],
                },
              },
          ],
          [
            _document()..['technologies'] = ['Dart', ' dart '],
          ],
          [
            _document()..['technologies'] = ['  '],
          ],
          [_document()..['technologies'] = null],
          [
            _document()..['concepts'] = ['MVVM', ' mvvm '],
          ],
          [
            _document()
              ..['technologies'] = ['Dart']
              ..['concepts'] = ['DART'],
          ],
          [_document()..['concepts'] = 'MVVM'],
          [_document()..['links'] = null],
          [
            _document()..['links'] = ['not a link map'],
          ],
          [
            _document()
              ..['links'] = [
                {'type': 'launch', 'url': 'javascript:alert(1)'},
              ],
          ],
          [
            _document()
              ..['links'] = [
                {'type': 'preview', 'url': 'https://example.com'},
              ],
          ],
          [
            _document()
              ..['links'] = [
                {
                  'type': 'launch',
                  'url': 'https://example.com',
                  'label': {'pt': 'Abrir'},
                },
              ],
          ],
          [_document()..['image'] = null],
          [_document()..['image'] = 'https://example.com/image.png'],
          [
            _document()..['image'] = {'url': 'https://example.com:70000/a'},
          ],
          [
            _document()
              ..['image'] = {
                'url': 'https://example.com/image.png',
                'alt': {'pt': 'Captura', 'en': ' '},
              },
          ],
          [
            _document()
              ..['image'] = {
                'url': 'https://example.com/image.png',
                'alt': null,
              },
          ],
          [_document()..['featured'] = null],
          [
            _document()..['context'] = {'type': 'personal', 'date': '2026'},
          ],
          [
            _document()..['context'] = {'type': 'personal', 'endDate': 2026},
          ],
          [
            _document()..['context'] = {'type': 'unknown'},
          ],
          [_document()..['context'] = 'personal'],
          [
            _document()
              ..['context'] = {'type': 'professional', 'organization': ' '},
          ],
          [
            _document()..['platforms'] = ['web', 'web'],
          ],
          [
            _document()..['platforms'] = ['beos'],
          ],
          [_document()..['platforms'] = 'web'],
          [_document(), _document()],
        ];

        for (final documents in malformedDocuments) {
          final repository = DefaultProjectRepository(
            FakeProjectService(documents),
          );
          await expectLater(
            repository.loadProjects(),
            throwsFormatException,
            reason: '$documents',
          );
        }
      },
    );

    test('rejects unsafe or malformed HTTP URLs in links', () async {
      for (final url in [
        'https://user:pass@example.com',
        'https://example.com:',
        'https://example.com:0/',
        'https://example.com:99999/',
        'https://example.com/a b',
        'https://example.com/%oops',
        'https://example.com\\path',
        'ftp://example.com/file',
        'https:///path',
        'https://exa mple.com',
        ' https://example.com',
      ]) {
        final repository = DefaultProjectRepository(
          FakeProjectService([
            _document(
              links: [
                {'type': 'source', 'url': url},
              ],
            ),
          ]),
        );
        await expectLater(
          repository.loadProjects(),
          throwsFormatException,
          reason: url,
        );
      }
      final repository = DefaultProjectRepository(
        FakeProjectService([
          _document(
            links: [
              {'type': 'source', 'url': 'http://example.com:8080/a?b=c#d'},
            ],
          ),
        ]),
      );
      expect((await repository.loadProjects()).single.links, hasLength(1));
    });

    test('propagates service failures', () async {
      final error = StateError('service unavailable');
      final repository = DefaultProjectRepository(
        FakeProjectService.failure(error),
      );

      await expectLater(repository.loadProjects(), throwsA(same(error)));
    });
  });
}

Map<String, dynamic> _document({
  String id = 'Project-id',
  int priority = 0,
  String title = 'Project',
  bool featured = false,
  Map<String, dynamic>? context,
  List<dynamic>? platforms,
  Map<String, dynamic>? descriptions,
  List<dynamic> technologies = const ['Dart', 'Flutter'],
  List<dynamic>? concepts,
  Map<String, dynamic>? image,
  List<dynamic> links = const [],
}) {
  final document = <String, dynamic>{
    'id': id,
    'priority': priority,
    'title': title,
    if (featured) 'featured': featured,
    'descriptions':
        descriptions ??
        {
          'pt': {
            'concept': 'Portuguese concept for $title',
            'implementation': 'Portuguese implementation for $title',
          },
          'en': {
            'concept': 'English concept for $title',
            'implementation': 'English implementation for $title',
          },
        },
    'technologies': technologies,
    'image': image ?? {'url': 'https://example.com/image.png'},
    'links': links,
  };
  if (context != null) document['context'] = context;
  if (platforms != null) document['platforms'] = platforms;
  if (concepts != null) document['concepts'] = concepts;
  return document;
}

ProjectModel _model(String title) => ProjectModel(
  id: title.toLowerCase().replaceAll(' ', '-'),
  title: title,
  descriptions: {
    'pt': ProjectDescription(concept: 'Concept', implementation: 'Build'),
    'en': ProjectDescription(concept: 'Concept', implementation: 'Build'),
  },
  image: const ProjectImage(url: 'https://example.com/image.png'),
);

class FakeProjectService implements ProjectService {
  FakeProjectService(this.documents) : error = null;

  FakeProjectService.failure(this.error) : documents = const [];

  final List<Map<String, dynamic>> documents;
  final Object? error;

  @override
  Future<List<Map<String, dynamic>>> loadProjects({
    Future<void>? abortTrigger,
  }) {
    final error = this.error;
    if (error != null) return Future.error(error);
    return Future.value(documents);
  }
}
