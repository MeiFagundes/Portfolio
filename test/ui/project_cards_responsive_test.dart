@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/app/app.dart';
import 'package:meifagundesdotcom/data/repositories/project_repository.dart';
import 'package:meifagundesdotcom/data/services/project_service.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_card.dart';

import '../fakes.dart';

void main() {
  late List<ProjectModel> catalog;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final document = jsonDecode(
      await File('content/v3/projects.json').readAsString(),
    ) as Map<String, dynamic>;
    final documents = (document['projects'] as List)
        .cast<Map<String, dynamic>>();
    catalog = await DefaultProjectRepository(_CatalogService(documents))
        .loadProjects();
  });

  for (final language in ['pt', 'en']) {
    for (final (width, height) in [
      (320.0, 700.0),
      (1000.0, 900.0),
      (1440.0, 900.0),
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          '$language, ${width}x$height at $scale scale supports all cards',
          (tester) async {
            _setViewport(tester, Size(width, height), scale);
            await tester.pumpWidget(
              PortfolioApp(
                key: ValueKey('$language-$width-$height-$scale'),
                dependencies: fakeDependencies(
                  FakeProjectRepository(() async => catalog),
                ),
                locale: Locale(language),
              ),
            );
            await tester.pumpAndSettle();

            final cards = tester
                .widgetList<ProjectCard>(
                  find.byType(ProjectCard, skipOffstage: false),
                )
                .toList();
            expect(cards.map((card) => card.project.id), [
              for (final project in catalog) project.id,
            ]);
            expect(cards.where((card) => card.project.featured).length, 3);
            expect(
              find.text(
                language == 'pt' ? 'Destaque' : 'Featured',
                skipOffstage: false,
              ),
              findsNWidgets(3),
            );
            final desktopHome = width >= 1160 && height >= 700 && scale <= 1.2;
            expect(
              find.byType(Scrollable, skipOffstage: false),
              findsNWidgets(desktopHome ? 2 : 1),
            );
            for (final scrollable in tester.widgetList<Scrollable>(
              find.byType(Scrollable, skipOffstage: false),
            )) {
              expect(
                scrollable.axisDirection == AxisDirection.down ||
                    scrollable.axisDirection == AxisDirection.up,
                isTrue,
              );
            }

            final expectedHorizontal = scale <= 1.2 && width >= 1000;
            expect(
              find.byKey(
                ValueKey(
                  'project-card-${expectedHorizontal ? 'horizontal' : 'vertical'}-'
                  '${catalog.first.id}',
                ),
                skipOffstage: false,
              ),
              findsOneWidget,
            );
            if (width == 1440 && height == 900 && scale == 1) {
              await tester.ensureVisible(find.text(catalog.first.title));
              await tester.pumpAndSettle();
              final firstCard = find.byKey(ValueKey(catalog.first.id));
              expect(
                find.descendant(
                  of: firstCard,
                  matching: find.byType(Image, skipOffstage: false),
                ),
                findsOneWidget,
              );
            }

            final expandedIds = [
              for (final project in catalog)
                if (project
                    .descriptionForLanguage(language)
                    .technicalHighlights
                    .isNotEmpty)
                  project.id,
            ];
            expect(expandedIds, isNotEmpty);
            for (final id in expandedIds) {
              expect(
                find.byKey(
                  ValueKey('project-details-$id'),
                  skipOffstage: false,
                ),
                findsNothing,
              );
              final toggle = find.byKey(ValueKey('project-details-toggle-$id'));
              await tester.ensureVisible(toggle);
              await tester.pumpAndSettle();
              await tester.tap(toggle);
              await tester.pumpAndSettle();
              expect(
                find.byKey(
                  ValueKey('project-details-$id'),
                  skipOffstage: false,
                ),
                findsOneWidget,
              );
            }
            final first = expandedIds.first;
            final firstToggle = find.byKey(
              ValueKey('project-details-toggle-$first'),
            );
            await tester.ensureVisible(firstToggle);
            await tester.pumpAndSettle();
            await tester.tap(firstToggle);
            await tester.pumpAndSettle();
            expect(
              find.byKey(
                ValueKey('project-details-$first'),
                skipOffstage: false,
              ),
              findsNothing,
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('expanded state and focus survive layout and locale changes', (
    tester,
  ) async {
    _setViewport(tester, const Size(1000, 900), 1);
    final dependencies = fakeDependencies(
      FakeProjectRepository(() async => catalog),
    );
    const key = ValueKey('session');
    await tester.pumpWidget(
      PortfolioApp(
        key: key,
        dependencies: dependencies,
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    final expanded = [
      for (final project in catalog)
        if (project.descriptionForLanguage('en').technicalHighlights.isNotEmpty)
          project.id,
    ];
    expect(expanded.length, 2);
    for (final id in expanded) {
      final toggle = find.byKey(ValueKey('project-details-toggle-$id'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }
    final focusedId = expanded.last;
    final toggleFinder = find.byKey(
      ValueKey('project-details-toggle-$focusedId'),
    );
    final focusNode = tester.widget<TextButton>(toggleFinder).focusNode!;
    expect(focusNode.hasFocus, isTrue);
    await tester.ensureVisible(find.text(catalog.last.title));
    await tester.pumpAndSettle();
    for (final id in expanded) {
      expect(
        find.byKey(ValueKey('project-details-$id'), skipOffstage: false),
        findsOneWidget,
      );
    }
    await tester.ensureVisible(toggleFinder);
    await tester.pumpAndSettle();
    expect(focusNode.hasFocus, isTrue);

    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsNWidgets(2));
    for (final id in expanded) {
      expect(
        find.byKey(ValueKey('project-details-$id'), skipOffstage: false),
        findsOneWidget,
      );
    }
    var button = tester.widget<TextButton>(toggleFinder);
    expect(identical(button.focusNode, focusNode), isTrue);
    expect(focusNode.hasFocus, isTrue);
    await tester.ensureVisible(find.text(catalog.first.title));
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        ValueKey('project-card-horizontal-${catalog.first.id}'),
        skipOffstage: false,
      ),
      findsOneWidget,
    );

    tester.view.physicalSize = const Size(1000, 900);
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsOneWidget);
    for (final id in expanded) {
      expect(
        find.byKey(ValueKey('project-details-$id'), skipOffstage: false),
        findsOneWidget,
      );
    }
    button = tester.widget<TextButton>(toggleFinder);
    expect(identical(button.focusNode, focusNode), isTrue);
    expect(focusNode.hasFocus, isTrue);

    await tester.pumpWidget(
      PortfolioApp(
        key: key,
        dependencies: dependencies,
        locale: const Locale('pt'),
      ),
    );
    await tester.pumpAndSettle();
    for (final id in expanded) {
      expect(
        find.byKey(ValueKey('project-details-$id'), skipOffstage: false),
        findsOneWidget,
      );
    }
    button = tester.widget<TextButton>(toggleFinder);
    expect(identical(button.focusNode, focusNode), isTrue);
    expect(focusNode.hasFocus, isTrue);
    expect(find.text('Detalhes técnicos', skipOffstage: false), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('featured combinations keep one ordered list without sections', (
    tester,
  ) async {
    _setViewport(tester, const Size(320, 700), 1);
    for (final (name, flags, count) in [
      ('none', [false, false, false, false], 0),
      ('all', [true, true, true, true], 4),
      ('interleaved', [true, false, true, false], 2),
    ]) {
      final projects = [
        for (var index = 0; index < flags.length; index++)
          sampleProject(
            id: 'project-$index',
            title: 'Project $index',
            priority: index,
            featured: flags[index],
          ),
      ];
      await tester.pumpWidget(
        PortfolioApp(
          key: ValueKey(name),
          dependencies: fakeDependencies(
            FakeProjectRepository(() async => projects),
          ),
          locale: const Locale('pt'),
        ),
      );
      await tester.pumpAndSettle();
      final cards = tester
          .widgetList<ProjectCard>(
            find.byType(ProjectCard, skipOffstage: false),
          )
          .toList();
      expect(cards.map((card) => card.project.id), [
        for (final project in projects) project.id,
      ]);
      expect(find.text('Destaque', skipOffstage: false), findsNWidgets(count));
      expect(find.text('Projetos Pessoais'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  for (final (width, scale, language, finalSize) in [
    (320.0, 1.0, 'en', const Size(320, 1200)),
    (320.0, 2.0, 'pt', const Size(320, 3000)),
    (280.0, 1.0, 'en', const Size(480, 1200)),
  ]) {
    testWidgets('reflow without scrolling reveals an eligible deferred image '
        '($width, $scale scale, $language)', (tester) async {
      _setViewport(tester, Size(width, 260), scale);
      final projects = [
        sampleProject(id: 'one', title: 'One'),
        sampleProject(id: 'two', title: 'Two'),
      ];
      await tester.pumpWidget(
        PortfolioApp(
          dependencies: fakeDependencies(
            FakeProjectRepository(() async => projects),
          ),
          locale: Locale(language),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image, skipOffstage: false), findsNothing);
      tester.view.physicalSize = finalSize;
      await tester.pumpAndSettle();
      expect(find.byType(Image, skipOffstage: false), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('details toggle preserves mounted images and distant deferral', (
    tester,
  ) async {
    _setViewport(tester, const Size(320, 700), 1);
    final projects = [
      for (var index = 0; index < 5; index++)
        sampleProject(
          id: 'project-$index',
          title: 'Project $index',
          priority: index,
          highlights: ['Verified detail $index'],
        ),
    ];
    await tester.pumpWidget(
      PortfolioApp(
        dependencies: fakeDependencies(
          FakeProjectRepository(() async => projects),
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    final firstTitle = find.text('Project 0');
    await tester.ensureVisible(firstTitle);
    await tester.pumpAndSettle();
    final firstCard = find.byKey(const ValueKey('project-0'));
    final lastCard = find.byKey(const ValueKey('project-4'));
    final firstImage = find.descendant(
      of: firstCard,
      matching: find.byType(Image, skipOffstage: false),
    );
    expect(firstImage, findsOneWidget);
    expect(
      find.descendant(
        of: lastCard,
        matching: find.byType(Image, skipOffstage: false),
      ),
      findsNothing,
    );
    final imageElement = tester.element(firstImage);
    final toggle = find.byKey(
      const ValueKey('project-details-toggle-project-0'),
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('project-details-project-0')),
      findsOneWidget,
    );
    expect(identical(tester.element(firstImage), imageElement), isTrue);
    expect(
      find.descendant(
        of: lastCard,
        matching: find.byType(Image, skipOffstage: false),
      ),
      findsNothing,
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const ValueKey('project-details-project-0'),
        skipOffstage: false,
      ),
      findsNothing,
    );
    expect(identical(tester.element(firstImage), imageElement), isTrue);
    expect(tester.takeException(), isNull);
  });
}

void _setViewport(WidgetTester tester, Size size, double scale) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

class _CatalogService implements ProjectService {
  _CatalogService(this.documents);

  final List<Map<String, dynamic>> documents;

  @override
  Future<List<Map<String, dynamic>>> loadProjects({
    Future<void>? abortTrigger,
  }) => Future.value(documents);
}
