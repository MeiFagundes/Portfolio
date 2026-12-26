import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/app/app.dart';
import 'package:meifagundesdotcom/app/portfolio_content.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_card.dart';

import '../fakes.dart';

void main() {
  testWidgets('a short first viewport defers images without removing cards', (
    tester,
  ) async {
    _setViewport(tester, const Size(320, 260), 1);
    final projects = _projects();
    await tester.pumpWidget(
      PortfolioApp(
        dependencies: fakeDependencies(
          FakeProjectRepository(() async => projects),
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    final heading = find.text('Personal Projects', skipOffstage: false);
    expect(tester.getCenter(heading).dx, 160);
    expect(
      find.byType(ProjectCard, skipOffstage: false),
      findsNWidgets(projects.length),
    );
    expect(find.byType(Image, skipOffstage: false), findsNothing);

    final lastTitle = find.text(projects.last.title, skipOffstage: false);
    await tester.ensureVisible(lastTitle);
    await tester.pumpAndSettle();
    final lastCard = find.byKey(
      ValueKey(projects.last.id),
      skipOffstage: false,
    );
    final image = find.descendant(of: lastCard, matching: find.byType(Image));
    expect(image, findsOneWidget);
    expect(tester.getSize(image).height, lessThanOrEqualTo(200));
    expect(tester.takeException(), isNull);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('all actions work in both Tab directions at $scale scale', (
      tester,
    ) async {
      _setViewport(tester, const Size(320, 480), scale);
      final projects = _projects();
      final launcher = FakeLinkLauncher();
      await tester.pumpWidget(
        PortfolioApp(
          dependencies: fakeDependencies(
            FakeProjectRepository(() async => projects),
            launcher,
          ),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      final expected = [
        PortfolioContent.emailUrl,
        PortfolioContent.linkedinUrl,
        PortfolioContent.githubUrl,
        'https://bsky.app/profile/meifagundes.com',
        for (final project in projects)
          for (final link in project.links) link.uri,
      ];
      for (final uri in expected) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await _activate(tester, launcher, uri);
      }

      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel('View on GitHub: ${projects.last.title}'),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
      tester.view.physicalSize = const Size(390, 480);
      await tester.pumpAndSettle();
      await _activate(tester, launcher, expected.last);

      for (final uri in expected.reversed.skip(1)) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await _activate(tester, launcher, uri);
      }
    });
  }
}

void _setViewport(WidgetTester tester, Size size, double scale) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _activate(
  WidgetTester tester,
  FakeLinkLauncher launcher,
  String uri,
) async {
  await tester.pumpAndSettle();
  launcher.lastUri = null;
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  expect(launcher.lastUri, uri);
}

List<ProjectModel> _projects() => [
  for (var index = 0; index < 7; index++)
    ProjectModel(
      id: 'project-$index',
      priority: index,
      title: 'Project $index',
      descriptions: {
        'pt': ProjectDescription(
          concept: 'Descrição preservada',
          implementation: 'Implementação técnica',
        ),
        'en': ProjectDescription(
          concept: 'Project concept',
          implementation: index == 6
              ? List.filled(20, 'A long description that wraps.').join(' ')
              : 'Technical implementation',
        ),
      },
      technologies: const ['Dart', 'Flutter'],
      image: ProjectImage(url: 'https://example.test/image-$index.png'),
      links: [
        if (index.isEven)
          ProjectLink(
            type: ProjectLinkType.launch,
            uri: 'https://example.test/project-$index',
          ),
        ProjectLink(
          type: ProjectLinkType.source,
          uri: 'https://example.test/source-$index',
        ),
      ],
    ),
];
