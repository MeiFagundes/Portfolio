import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/ui/home/home_view_model.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_card.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_list_view.dart';

import '../fakes.dart';

void main() {
  testWidgets('project cards build lazily and remain reachable by scrolling', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final projects = List.generate(
      8,
      (index) => sampleProject(id: 'project-$index', title: 'Project $index'),
    );
    final viewModel = HomeViewModel(
      repository: FakeProjectRepository(() async => projects),
      linkLauncher: FakeLinkLauncher(),
    );
    addTearDown(viewModel.dispose);
    await viewModel.loadProjects();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CustomScrollView(
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            slivers: [ProjectListView(viewModel: viewModel)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getCenter(find.text('Personal Projects')).dx,
      tester.getCenter(find.byType(CustomScrollView)).dx,
    );
    expect(find.byKey(const ValueKey('project-7')), findsNothing);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('project-7')),
      400,
    );

    expect(find.byKey(const ValueKey('project-7')), findsOneWidget);
    expect(find.text('Project 7'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all project links remain reachable with keyboard traversal', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final projects = List.generate(
      8,
      (index) => sampleProject(id: 'project-$index', title: 'Project $index'),
    );
    final viewModel = HomeViewModel(
      repository: FakeProjectRepository(() async => projects),
      linkLauncher: FakeLinkLauncher(),
    );
    addTearDown(viewModel.dispose);
    await viewModel.loadProjects();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CustomScrollView(
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            slivers: [ProjectListView(viewModel: viewModel)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    String? lastProject;
    for (var index = 0; index < 40; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final context = FocusManager.instance.primaryFocus?.context;
      final card = context?.findAncestorWidgetOfExactType<ProjectCard>();
      if (card != null) lastProject = card.project.id;
    }

    expect(lastProject, 'project-7');

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 10000));
    await tester.pumpAndSettle();
    final focusedCard = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<ProjectCard>();
    expect(focusedCard?.project.id, 'project-7');
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard traversal reaches all links at 200% text scale', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final projects = List.generate(
      8,
      (index) => sampleProject(
        id: 'project-$index',
        title: List.filled(6, 'Project $index').join(' '),
      ),
    );
    final viewModel = HomeViewModel(
      repository: FakeProjectRepository(() async => projects),
      linkLauncher: FakeLinkLauncher(),
    );
    addTearDown(viewModel.dispose);
    await viewModel.loadProjects();

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CustomScrollView(
            scrollCacheExtent: const ScrollCacheExtent.pixels(600),
            slivers: [ProjectListView(viewModel: viewModel)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    String? lastProject;
    for (var index = 0; index < 40; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final context = FocusManager.instance.primaryFocus?.context;
      final card = context?.findAncestorWidgetOfExactType<ProjectCard>();
      if (card != null) lastProject = card.project.id;
    }

    expect(lastProject, 'project-7');
    expect(tester.takeException(), isNull);
  });
}
