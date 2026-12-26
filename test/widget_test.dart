import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/app/app.dart';
import 'package:meifagundesdotcom/app/dependencies.dart';
import 'package:meifagundesdotcom/app/bootstrap.dart';
import 'package:meifagundesdotcom/app/portfolio_content.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_link_presentation.dart';

import 'fakes.dart';

void main() {
  for (final (route, language) in [
    ('/pt/', 'pt'),
    ('/pt', 'pt'),
    ('/en', 'en'),
    ('/en/?ref=test#projects', 'en'),
  ]) {
    testWidgets('$route selects $language without stacking Home', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = [
        Locale(language == 'en' ? 'pt' : 'en'),
      ];
      tester.platformDispatcher.defaultRouteNameTestValue = route;
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      final repository = FakeProjectRepository(() async => []);
      await tester.pumpWidget(
        PortfolioBootstrap(
          initialize: () async => fakeDependencies(repository),
        ),
      );
      await tester.pumpAndSettle();

      final context = tester.element(find.text('Bluesky'));
      expect(Localizations.localeOf(context).languageCode, language);
      expect(ModalRoute.of(context)?.settings.name, route);
      expect(Navigator.of(context).canPop(), isFalse);
      expect(repository.calls, 1);

      final navigator = Navigator.of(context);
      final otherLanguage = language == 'en' ? 'pt' : 'en';
      final otherRoute = navigator.pushNamed<void>('/$otherLanguage/');
      await tester.pumpAndSettle();
      var active = tester.element(find.text('Bluesky'));
      expect(Localizations.localeOf(active).languageCode, otherLanguage);
      navigator.pop();
      await otherRoute;
      await tester.pumpAndSettle();
      active = tester.element(find.text('Bluesky'));
      expect(Localizations.localeOf(active).languageCode, language);
    });
  }

  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => binding.platformDispatcher.localesTestValue = [const Locale('pt')],
  );
  tearDown(binding.platformDispatcher.clearLocalesTestValue);
  testWidgets('Initialization failures offer retry and can recover', (
    tester,
  ) async {
    var calls = 0;
    final dependencies = fakeDependencies(
      FakeProjectRepository(() async => []),
    );
    await tester.pumpWidget(
      PortfolioBootstrap(
        initialize: () async {
          calls++;
          if (calls == 1) throw StateError('unavailable');
          return dependencies;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível carregar o portfólio.'), findsOneWidget);
    await tester.ensureVisible(find.text('Tentar novamente'));
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Projetos Pessoais'));
    expect(find.text('Projetos Pessoais'), findsOneWidget);
    expect(calls, 2);
  });

  testWidgets('Replacing the initializer ignores the old pending startup', (
    tester,
  ) async {
    final pending = Completer<AppDependencies>();
    final oldRepository = FakeProjectRepository(() async => []);
    await tester.pumpWidget(
      PortfolioBootstrap(initialize: () => pending.future),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final newRepository = FakeProjectRepository(() async => []);
    final dependencies = fakeDependencies(newRepository);
    await tester.pumpWidget(
      PortfolioBootstrap(initialize: () async => dependencies),
    );
    await tester.pumpAndSettle();
    var oldDependenciesDisposed = false;
    pending.complete(
      fakeDependencies(
        oldRepository,
        null,
        () => oldDependenciesDisposed = true,
      ),
    );
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Projetos Pessoais'));
    expect(find.text('Projetos Pessoais'), findsOneWidget);
    expect(newRepository.calls, 1);
    expect(oldRepository.calls, 0);
    expect(oldDependenciesDisposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Loading, failure, failed retry and recovery to empty results', (
    tester,
  ) async {
    final pending = Completer<List<ProjectModel>>();
    var calls = 0;
    final repository = FakeProjectRepository(() {
      calls++;
      if (calls == 1) return pending.future;
      if (calls == 2) throw StateError('still offline');
      return Future.value([]);
    });
    await tester.pumpWidget(
      PortfolioApp(dependencies: fakeDependencies(repository)),
    );
    await tester.pump();
    await reveal(tester, find.byType(CircularProgressIndicator));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    pending.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível carregar os projetos.'), findsOneWidget);
    await reveal(tester, find.text('Tentar novamente'));
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível carregar os projetos.'), findsOneWidget);
    await reveal(tester, find.text('Tentar novamente'));
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhum projeto disponível no momento.'), findsOneWidget);
    expect(repository.calls, 3);
  });

  testWidgets('Successful projects preserve content and handle long titles', (
    tester,
  ) async {
    final project = sampleProject(title: List.filled(20, 'Projeto').join(' '));
    final repository = FakeProjectRepository(() async => [project]);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 900);
    await tester.pumpWidget(
      PortfolioApp(dependencies: fakeDependencies(repository)),
    );
    await tester.pumpAndSettle();
    expect(find.text(project.title), findsOneWidget);
    expect(
      find.text(project.descriptionForLanguage('pt').concept),
      findsOneWidget,
    );
    expect(
      find.text(project.descriptionForLanguage('pt').implementation),
      findsOneWidget,
    );
    expect(find.text('Ver no GitHub'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Layouts and locale changes preserve the home request', (
    tester,
  ) async {
    final repository = FakeProjectRepository(() async => []);
    final dependencies = fakeDependencies(repository);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpWidget(PortfolioApp(dependencies: dependencies));
    await tester.pumpAndSettle();
    for (final size in [
      const Size(320, 700),
      const Size(1200, 400),
      const Size(1400, 900),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(
      PortfolioApp(dependencies: dependencies, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Personal Projects'));
    expect(find.text('Personal Projects'), findsOneWidget);
    expect(repository.calls, 1);
    final context = tester.element(find.text('Personal Projects'));
    expect(Localizations.localeOf(context), const Locale('en'));
    final strings = AppLocalizations.of(context);
    expect(strings.appVersion(PortfolioContent.version), 'v2.1.0');
    expect(ProjectLinkType.download.label(strings), 'Download');
    expect(ProjectLinkType.launch.label(strings), 'Open');
    expect(ProjectLinkType.source.label(strings), 'View on GitHub');
    expect(ProjectLinkType.documentation.label(strings), 'View documentation');
    expect(ProjectLinkType.article.label(strings), 'Read article');
    expect(ProjectLinkType.tests.label(strings), 'View tests');
    expect(
      ProjectLinkType.source.label(strings, customLabel: 'Backend'),
      'Backend',
    );
  });

  testWidgets(
    'Enlarged text and link failure feedback work with localization',
    (tester) async {
      final links = FakeLinkLauncher()..result = false;
      final dependencies = fakeDependencies(
        FakeProjectRepository(() async => []),
        links,
      );
      await tester.pumpWidget(PortfolioApp(dependencies: dependencies));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Bluesky'));
      await tester.tap(find.text('Bluesky'));
      await tester.pumpAndSettle();
      expect(links.lastUri, 'https://bsky.app/profile/meifagundes.com');
      expect(find.text('Não foi possível abrir o link.'), findsOneWidget);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Replacing injected dependencies replaces the view model', (
    tester,
  ) async {
    final first = FakeProjectRepository(() async => []);
    await tester.pumpWidget(
      PortfolioApp(dependencies: fakeDependencies(first)),
    );
    await tester.pumpAndSettle();
    final second = FakeProjectRepository(() async => []);
    await tester.pumpWidget(
      PortfolioApp(dependencies: fakeDependencies(second)),
    );
    await tester.pumpAndSettle();
    expect(first.calls, 1);
    expect(second.calls, 1);
  });

  testWidgets('home preserves width, height and text-scale breakpoints', (
    tester,
  ) async {
    final dependencies = fakeDependencies(
      FakeProjectRepository(() async => []),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(PortfolioApp(dependencies: dependencies));
    await tester.pumpAndSettle();

    for (final (size, scrollables) in [
      (const Size(1160, 700), 2),
      (const Size(1159, 700), 1),
      (const Size(1160, 699), 1),
      (const Size(1160, 700), 2),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.byType(Scrollable), findsNWidgets(scrollables));
    }

    tester.platformDispatcher.textScaleFactorTestValue = 1.21;
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsOneWidget);
    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    await tester.pumpAndSettle();
    expect(find.byType(Scrollable), findsNWidgets(2));
  });

  testWidgets('Replacing a ready bootstrap disposes dependencies once', (
    tester,
  ) async {
    var disposals = 0;
    final first = fakeDependencies(
      FakeProjectRepository(() async => []),
      null,
      () => disposals++,
    );
    final second = fakeDependencies(FakeProjectRepository(() async => []));
    await tester.pumpWidget(PortfolioBootstrap(initialize: () async => first));
    await tester.pumpAndSettle();

    await tester.pumpWidget(PortfolioBootstrap(initialize: () async => second));
    await tester.pumpAndSettle();
    expect(disposals, 1);
  });

  testWidgets('Disposing the app releases its dependencies', (tester) async {
    var disposals = 0;
    final dependencies = fakeDependencies(
      FakeProjectRepository(() async => []),
      null,
      () => disposals++,
    );
    await tester.pumpWidget(PortfolioApp(dependencies: dependencies));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    expect(disposals, 1);
  });

  testWidgets('language is automatic and the selector is hidden', (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = [const Locale('en', 'US')];
    await tester.pumpWidget(
      PortfolioApp(
        dependencies: fakeDependencies(FakeProjectRepository(() async => [])),
      ),
    );
    await tester.pumpAndSettle();
    await reveal(tester, find.text('Personal Projects'));
    expect(find.text('Personal Projects'), findsOneWidget);
    expect(find.byType(DropdownButton<String>), findsNothing);
  });

  testWidgets(
    'browser preferences use first supported language and unsupported languages fall back to Portuguese',
    (tester) async {
      tester.platformDispatcher.localesTestValue = [
        const Locale('fr'),
        const Locale('en', 'US'),
      ];
      final dependencies = fakeDependencies(
        FakeProjectRepository(() async => []),
      );
      await tester.pumpWidget(PortfolioApp(dependencies: dependencies));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Personal Projects'));
      expect(find.text('Personal Projects'), findsOneWidget);
      tester.platformDispatcher.localesTestValue = [const Locale('fr')];
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Projetos Pessoais'));
      expect(find.text('Projetos Pessoais'), findsOneWidget);
    },
  );
}

Future<void> reveal(WidgetTester tester, Finder finder) {
  return tester.scrollUntilVisible(
    finder,
    160,
    scrollable: find.byType(Scrollable).last,
  );
}
