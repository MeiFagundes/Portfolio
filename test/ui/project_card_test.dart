import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/core/custom_icons.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_card.dart';
import 'package:meifagundesdotcom/ui/home/widgets/technology_tags.dart';

void main() {
  testWidgets('technology labels expose text rather than checkbox controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: TechnologyTags(technologies: ['Dart'], concepts: ['MVVM']),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Technologies'), findsOneWidget);
      expect(find.text('Concepts'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Dart')),
        matchesSemantics(label: 'Dart'),
      );
      expect(
        tester.getSemantics(find.text('MVVM')),
        matchesSemantics(label: 'MVVM'),
      );
    } finally {
      semantics.dispose();
    }
  });

  for (final language in ['pt', 'en']) {
    for (final width in [320.0, 1000.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final expanded in [false, true]) {
          testWidgets('$language card wraps at width $width, scale $scale, '
              'expanded $expanded', (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width, 900);
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final project = _project(
              technologies: [
                'Dart',
                'Flutter',
                'Fixed-point arithmetic',
                List.filled(20, 'Technology').join(),
              ],
              concepts: ['MVVM', List.filled(12, 'Concept').join()],
              highlights: [
                'A verified engineering detail that can wrap across lines.',
                'Another detail.',
              ],
              featured: true,
              context: const ProjectContext(
                type: ProjectContextType.research,
                organization: 'CEFET-MG',
              ),
              platforms: const [ProjectPlatform.android, ProjectPlatform.web],
              imageAlt: const LocalizedText(
                pt: 'Captura informativa',
                en: 'Informative screenshot',
              ),
              links: const [
                ProjectLink(
                  type: ProjectLinkType.source,
                  uri: 'https://example.test',
                ),
                ProjectLink(
                  type: ProjectLinkType.launch,
                  uri: 'https://example.test/demo',
                ),
                ProjectLink(
                  type: ProjectLinkType.article,
                  uri: 'https://example.test/article',
                  label: LocalizedText(
                    pt: 'Leia o artigo técnico completo sobre o experimento',
                    en: 'Read the complete technical article about the experiment',
                  ),
                ),
              ],
            );
            await tester.pumpWidget(
              _CardHarness(
                key: ValueKey('$language-$width-$scale-$expanded'),
                project: project,
                language: language,
                scale: scale,
                initialExpanded: expanded,
              ),
            );
            await tester.pumpAndSettle();
            final description = project.descriptionForLanguage(language);
            expect(find.text(description.concept), findsOneWidget);
            expect(find.text(description.implementation), findsOneWidget);
            for (final technology in project.technologies) {
              expect(
                find.byKey(ValueKey('technology-$technology')),
                findsOneWidget,
              );
            }
            for (final concept in project.concepts) {
              expect(find.byKey(ValueKey('concept-$concept')), findsOneWidget);
            }
            if (expanded) {
              expect(
                find.text(description.technicalHighlights.first),
                findsOneWidget,
              );
            } else {
              expect(
                find.text(
                  description.technicalHighlights.first,
                  skipOffstage: false,
                ),
                findsNothing,
              );
            }
            final strings = AppLocalizations.of(
              tester.element(find.text(description.concept)),
            );
            final action = find.text(strings.viewSource);
            expect(action, findsOneWidget);
            for (final (label, icon) in [
              (strings.viewSource, CustomIcons.github),
              (strings.openProject, Icons.launch_rounded),
            ]) {
              expect(
                tester.getTopLeft(find.text(label)).dx -
                    tester.getTopRight(find.byIcon(icon)).dx,
                closeTo(scale == 2 ? 2 : 4, .01),
              );
            }
            expect(
              tester.getTopLeft(action).dy,
              greaterThan(
                tester
                    .getBottomLeft(
                      find.byKey(ValueKey('concept-${project.concepts.last}')),
                    )
                    .dy,
              ),
            );
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  }

  testWidgets('card preserves width and text-scale breakpoints', (
    tester,
  ) async {
    for (final (width, scale, desktop) in [
      (705.0, 1.0, true),
      (704.0, 1.0, false),
      (1000.0, 1.2, true),
      (1000.0, 1.21, false),
    ]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final project = _project(technologies: ['Dart']);
      await tester.pumpWidget(
        _CardHarness(
          key: ValueKey('$width-$scale'),
          project: project,
          language: 'en',
          scale: scale,
        ),
      );
      await tester.pumpAndSettle();
      final imageTop = tester.getTopLeft(find.byType(Image)).dy;
      final descriptionBottom = tester
          .getBottomLeft(
            find.text(project.descriptionForLanguage('en').concept),
          )
          .dy;
      expect(
        desktop ? imageTop < descriptionBottom : imageTop > descriptionBottom,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('empty skill lists omit groups and keep actions', (tester) async {
    await tester.pumpWidget(
      _CardHarness(
        project: _project(technologies: [], concepts: []),
        language: 'pt',
        scale: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TechnologyTags), findsNothing);
    expect(find.text('Ver no GitHub'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (language, featuredText, contextText, techText, conceptsText) in [
    ('pt', 'Destaque', 'Pesquisa · CEFET-MG', 'Tecnologias', 'Conceitos'),
    ('en', 'Featured', 'Research · CEFET-MG', 'Technologies', 'Concepts'),
  ]) {
    testWidgets('$language exposes featured, context, platforms and groups', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final project = _project(
          technologies: ['Dart'],
          concepts: ['Random Sampling'],
          featured: true,
          context: const ProjectContext(
            type: ProjectContextType.research,
            organization: 'CEFET-MG',
          ),
          platforms: const [ProjectPlatform.android, ProjectPlatform.web],
        );
        await tester.pumpWidget(
          _CardHarness(project: project, language: language, scale: 1),
        );
        await tester.pumpAndSettle();
        expect(find.text(featuredText), findsOneWidget);
        expect(find.text(contextText), findsOneWidget);
        expect(find.text(techText), findsOneWidget);
        expect(find.text(conceptsText), findsOneWidget);
        expect(
          tester.getSemantics(find.byKey(const ValueKey('platform-android'))),
          isSemantics(label: 'Android'),
        );
        expect(
          tester.getSemantics(find.byKey(const ValueKey('platform-web'))),
          isSemantics(label: 'Web'),
        );
        final technology = tester.widget<DecoratedBox>(
          find.byKey(const ValueKey('technology-Dart')),
        );
        final concept = tester.widget<DecoratedBox>(
          find.byKey(const ValueKey('concept-Random Sampling')),
        );
        final technologyShape = technology.decoration as ShapeDecoration;
        final conceptShape = concept.decoration as ShapeDecoration;
        expect(technologyShape.color, isNotNull);
        expect((technologyShape.shape as StadiumBorder).side, BorderSide.none);
        expect(conceptShape.color, isNull);
        expect(
          (conceptShape.shape as StadiumBorder).side.width,
          greaterThan(0),
        );
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets('minimal project omits empty metadata, groups and details', (
    tester,
  ) async {
    final project = _project(technologies: [], concepts: [], highlights: []);
    await tester.pumpWidget(
      _CardHarness(project: project, language: 'en', scale: 1),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('context-${project.id}')), findsNothing);
    expect(find.byKey(const ValueKey('platform-web')), findsNothing);
    expect(find.text('Technologies'), findsNothing);
    expect(find.text('Concepts'), findsNothing);
    expect(
      find.byKey(ValueKey('project-details-toggle-${project.id}')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('technical details toggle semantics, keyboard and focus', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final project = _project(
        title: 'Project with details',
        highlights: ['First verified detail.', 'Second verified detail.'],
      );
      await tester.pumpWidget(
        _CardHarness(project: project, language: 'en', scale: 1),
      );
      await tester.pumpAndSettle();
      final toggle = find.byKey(
        ValueKey('project-details-toggle-${project.id}'),
      );
      expect(toggle, findsOneWidget);
      expect(
        tester.getSemantics(toggle),
        isSemantics(
          label: 'Technical details: Project with details',
          isButton: true,
          hasTapAction: true,
          hasExpandedState: true,
          isExpanded: false,
        ),
      );
      expect(
        find.text('First verified detail.', skipOffstage: false),
        findsNothing,
      );
      expect(find.bySemanticsLabel('First verified detail.'), findsNothing);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('First verified detail.'), findsOneWidget);
      expect(find.text('Second verified detail.'), findsOneWidget);
      expect(
        tester.getSemantics(toggle),
        isSemantics(
          label: 'Technical details: Project with details',
          isExpanded: true,
        ),
      );
      var button = tester.widget<TextButton>(toggle);
      expect(button.focusNode!.hasFocus, isTrue);
      expect(button.style?.side?.resolve({WidgetState.focused})?.width, 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.text('First verified detail.', skipOffstage: false),
        findsNothing,
      );
      expect(tester.getSemantics(toggle), isSemantics(isExpanded: false));
      button = tester.widget<TextButton>(toggle);
      expect(button.focusNode!.hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('First verified detail.'), findsOneWidget);
      expect(tester.getSemantics(toggle), isSemantics(isExpanded: true));
      button = tester.widget<TextButton>(toggle);
      expect(button.focusNode!.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('actions keep JSON order, labels and one primary launch', (
    tester,
  ) async {
    final opened = <String>[];
    final project = _project(
      technologies: [],
      concepts: [],
      links: const [
        ProjectLink(type: ProjectLinkType.launch, uri: 'https://e.test/demo'),
        ProjectLink(type: ProjectLinkType.launch, uri: 'https://e.test/again'),
        ProjectLink(
          type: ProjectLinkType.source,
          uri: 'https://e.test/backend',
          label: LocalizedText(pt: 'Backend', en: 'Backend'),
        ),
        ProjectLink(
          type: ProjectLinkType.source,
          uri: 'https://e.test/android',
          label: LocalizedText(pt: 'App Android', en: 'Android app'),
        ),
        ProjectLink(
          type: ProjectLinkType.source,
          uri: 'https://e.test/web',
          label: LocalizedText(pt: 'Cliente web', en: 'Web client'),
        ),
        ProjectLink(
          type: ProjectLinkType.documentation,
          uri: 'https://e.test/docs',
        ),
        ProjectLink(
          type: ProjectLinkType.article,
          uri: 'https://e.test/article',
        ),
        ProjectLink(type: ProjectLinkType.tests, uri: 'https://e.test/tests'),
      ],
      highlights: const ['A detail'],
    );
    for (final (language, labels) in [
      (
        'pt',
        [
          'Acessar',
          'Acessar',
          'Backend',
          'App Android',
          'Cliente web',
          'Ver documentação',
          'Ler artigo',
          'Ver testes',
        ],
      ),
      (
        'en',
        [
          'Open',
          'Open',
          'Backend',
          'Android app',
          'Web client',
          'View documentation',
          'Read article',
          'View tests',
        ],
      ),
    ]) {
      opened.clear();
      await tester.pumpWidget(
        _CardHarness(
          key: ValueKey(language),
          project: project,
          language: language,
          scale: 1,
          onOpenLink: (uri) async {
            opened.add(uri);
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ElevatedButton), findsOneWidget);
      expect(
        find.byType(TextButton),
        findsNWidgets(project.links.length),
        reason: 'one details toggle and every non-primary action',
      );
      for (final label in labels) {
        expect(find.text(label), findsWidgets);
      }
      for (var index = 0; index < project.links.length; index++) {
        final button = find.byKey(
          ValueKey('project-link-${project.id}-$index'),
        );
        await tester.ensureVisible(button);
        await tester.tap(button, warnIfMissed: false);
        await tester.pumpAndSettle();
      }
      expect(opened, project.links.map((link) => link.uri).toList());
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('link failure keeps the card and shows localized feedback', (
    tester,
  ) async {
    final project = _project(
      technologies: [],
      concepts: [],
      links: const [
        ProjectLink(type: ProjectLinkType.launch, uri: 'https://e.test/demo'),
      ],
    );
    await tester.pumpWidget(
      _CardHarness(
        project: project,
        language: 'pt',
        scale: 1,
        onOpenLink: (_) async => false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acessar'));
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível abrir o link.'), findsOneWidget);
    expect(find.text(project.title), findsOneWidget);
  });

  testWidgets('informative image alt is announced once in both languages', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final project = _project(
        technologies: [],
        concepts: [],
        imageAlt: const LocalizedText(
          pt: 'Captura do laboratório',
          en: 'Laboratory screenshot',
        ),
      );
      await tester.pumpWidget(
        _CardHarness(
          key: const ValueKey('image'),
          project: project,
          language: 'en',
          scale: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('project-image-fallback-${project.id}')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Laboratory screenshot'), findsOneWidget);
      expect(
        tester.getSemantics(
          find.byKey(ValueKey('project-image-semantics-${project.id}')),
        ),
        isSemantics(label: 'Laboratory screenshot', isImage: true),
      );
      final semanticsWidgets = tester.widgetList<Semantics>(
        find.byType(Semantics),
      );
      expect(
        semanticsWidgets
            .where((widget) => widget.properties.image == true)
            .length,
        1,
      );

      await tester.pumpWidget(
        _CardHarness(
          key: const ValueKey('image'),
          project: project,
          language: 'pt',
          scale: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Captura do laboratório'), findsOneWidget);
      expect(find.bySemanticsLabel('Laboratory screenshot'), findsNothing);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('decorative images are silent even when loading fails', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      final project = _project(technologies: [], concepts: []);
      await tester.pumpWidget(
        _CardHarness(project: project, language: 'en', scale: 1),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('project-image-fallback-${project.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('project-image-semantics-${project.id}')),
        findsNothing,
      );
      expect(
        tester
            .widgetList<Semantics>(find.byType(Semantics))
            .where((widget) => widget.properties.image == true),
        isEmpty,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('informative image alt is announced once when it succeeds', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    const url = 'https://images.example.test/success.png';
    final provider = NetworkImage(url);
    addTearDown(() => PaintingBinding.instance.imageCache.evict(provider));
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
    );
    final codec = await tester.runAsync(() => ui.instantiateImageCodec(bytes));
    final frame = await tester.runAsync(() => codec!.getNextFrame());
    PaintingBinding.instance.imageCache.putIfAbsent(
      provider,
      () => OneFrameImageStreamCompleter(
        SynchronousFuture<ImageInfo>(ImageInfo(image: frame!.image)),
      ),
    );
    try {
      final project = _project(
        technologies: [],
        concepts: [],
        imageUrl: url,
        imageAlt: const LocalizedText(
          pt: 'Captura do laboratório',
          en: 'Laboratory screenshot',
        ),
      );
      await tester.pumpWidget(
        _CardHarness(project: project, language: 'en', scale: 1),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('project-image-fallback-${project.id}')),
        findsNothing,
      );
      expect(find.byType(Image), findsOneWidget);
      expect(find.bySemanticsLabel('Laboratory screenshot'), findsOneWidget);
      expect(
        tester.getSemantics(
          find.byKey(ValueKey('project-image-semantics-${project.id}')),
        ),
        isSemantics(label: 'Laboratory screenshot', isImage: true),
      );
      expect(
        tester
            .widgetList<Semantics>(find.byType(Semantics))
            .where((widget) => widget.properties.image == true)
            .length,
        1,
      );
    } finally {
      semantics.dispose();
    }
  });
}

ProjectModel _project({
  String title = 'A project with a long descriptive title',
  List<String> technologies = const ['Dart', 'Flutter'],
  List<String> concepts = const [],
  List<String> highlights = const [],
  bool featured = false,
  ProjectContext? context,
  List<ProjectPlatform> platforms = const [],
  LocalizedText? imageAlt,
  List<ProjectLink>? links,
  String imageUrl = 'https://example.test/image.png',
}) => ProjectModel(
  id: 'project',
  title: title,
  featured: featured,
  context: context,
  platforms: platforms,
  descriptions: {
    'pt': ProjectDescription(
      concept: 'Um projeto para explorar conceitos técnicos e apresentar uma experiência acessível em diferentes tamanhos de tela.',
      implementation: 'A implementação separa apresentação e acesso a dados, com uma descrição detalhada que pode ocupar várias linhas.',
      technicalHighlights: highlights,
    ),
    'en': ProjectDescription(
      concept: 'A project exploring technical concepts and presenting an accessible experience across different screen sizes.',
      implementation: 'The implementation separates presentation and data access, with a detailed description that can occupy several lines.',
      technicalHighlights: highlights,
    ),
  },
  technologies: technologies,
  concepts: concepts,
  image: ProjectImage(url: imageUrl, alt: imageAlt),
  links:
      links ??
      const [
        ProjectLink(type: ProjectLinkType.source, uri: 'https://example.test'),
        ProjectLink(
          type: ProjectLinkType.launch,
          uri: 'https://example.test/demo',
        ),
      ],
);

class _CardHarness extends StatefulWidget {
  const _CardHarness({
    super.key,
    required this.project,
    required this.language,
    required this.scale,
    this.initialExpanded = false,
    this.onOpenLink,
  });

  final ProjectModel project;
  final String language;
  final double scale;
  final bool initialExpanded;
  final Future<bool> Function(String)? onOpenLink;

  @override
  State<_CardHarness> createState() => _CardHarnessState();
}

class _CardHarnessState extends State<_CardHarness> {
  late bool _expanded = widget.initialExpanded;

  @override
  Widget build(BuildContext context) => MaterialApp(
    locale: Locale(widget.language),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(widget.scale)),
        child: Scaffold(
          body: SingleChildScrollView(
            child: ProjectCard(
              widget.project,
              isExpanded: _expanded,
              onToggleDetails: () => setState(() => _expanded = !_expanded),
              onOpenLink: widget.onOpenLink ?? (_) async => true,
            ),
          ),
        ),
      ),
    ),
  );
}
