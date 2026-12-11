import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/app/app.dart';
import 'package:meifagundesdotcom/app/bootstrap.dart';
import 'package:meifagundesdotcom/app/portfolio_content.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/ui/watch/watch_url.dart';
import 'package:meifagundesdotcom/ui/watch/watch_view.dart';

import '../fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('watchPageUrl', () {
    test('only accepts public Meshcast watch pages over HTTPS', () {
      expect(watchPageUrl(''), isNull);
      expect(watchPageUrl('   '), isNull);
      expect(watchPageUrl('not a URL'), isNull);
      expect(watchPageUrl('javascript:alert(1)'), isNull);
      expect(watchPageUrl('http://app.meshcast.io/view/st_example'), isNull);
      expect(watchPageUrl('https://example.com/view/st_example'), isNull);
      expect(
        watchPageUrl('https://app.meshcast.io/api/gateway/whip/pk_example'),
        isNull,
      );
      expect(
        watchPageUrl('https://user@app.meshcast.io/view/st_example'),
        isNull,
      );
    });

    test('keeps existing viewer URL parameters and fragment', () {
      const url = 'https://app.meshcast.io/view/st_example?quality=high#stream';
      expect(watchPageUrl(url).toString(), url);
    });
  });

  testWidgets('/watch explains when the viewer URL is not configured', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/watch';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);

    final repository = FakeProjectRepository(() async => []);
    await tester.pumpWidget(
      PortfolioBootstrap(
        initialize: () async => fakeDependencies(repository),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WatchView), findsOneWidget);
    expect(find.text('Stream unavailable'), findsOneWidget);
    expect(find.text('Open stream'), findsNothing);
    expect(repository.calls, 0);

    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(WatchView), findsNothing);
    await tester.scrollUntilVisible(find.text('Personal Projects'), 160);
    expect(find.text('Personal Projects'), findsOneWidget);
    expect(repository.calls, 1);
  });

  testWidgets('an unmatched path keeps the existing Home fallback', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/projects';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final repository = FakeProjectRepository(() async => []);
    await tester.pumpWidget(
      PortfolioBootstrap(
        initialize: () async => fakeDependencies(repository),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WatchView), findsNothing);
    await tester.scrollUntilVisible(find.text('Personal Projects'), 160);
    expect(find.text('Personal Projects'), findsOneWidget);
    expect(repository.calls, 1);
  });

  testWidgets('/watch/ also resolves to Watch without loading Home', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/watch/';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final repository = FakeProjectRepository(() async => []);
    await tester.pumpWidget(
      PortfolioBootstrap(
        initialize: () async => fakeDependencies(repository),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WatchView), findsOneWidget);
    expect(find.text('Stream unavailable'), findsOneWidget);
    expect(repository.calls, 0);

    expect(find.byType(BackButton), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(WatchView), findsNothing);
    expect(repository.calls, 1);
  });

  for (final route in ['/watch?ref=test', '/watch/?next=/projects/']) {
    testWidgets('$route preserves Watch and its single Back step', (
      tester,
    ) async {
      tester.platformDispatcher.defaultRouteNameTestValue = route;
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      final repository = FakeProjectRepository(() async => []);
      await tester.pumpWidget(
        PortfolioBootstrap(
          initialize: () async => fakeDependencies(repository),
          locale: const Locale('en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Stream unavailable'), findsOneWidget);
      expect(
        ModalRoute.of(tester.element(find.byType(WatchView)))?.settings.name,
        route,
      );
      expect(repository.calls, 0);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(WatchView), findsNothing);
      expect(repository.calls, 1);
    });
  }

  testWidgets('a query on the live root does not add a Back route', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/?ref=test';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final repository = FakeProjectRepository(() async => []);
    await tester.pumpWidget(
      PortfolioApp(
        dependencies: fakeDependencies(repository),
        hostname: PortfolioContent.watchHost,
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Stream unavailable'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(repository.calls, 0);
  });

  testWidgets(
    'watch redirects once and offers a button if the page stays open',
    (tester) async {
      const viewerUrl = 'https://app.meshcast.io/view/st_example?quality=high';
      final destinations = <Uri>[];
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: WatchView(
            viewerUrl: viewerUrl,
            openViewer: (url) async => destinations.add(url),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(destinations, [Uri.parse(viewerUrl)]);
      await tester.tap(find.text('Open stream'));
      expect(destinations, [Uri.parse(viewerUrl), Uri.parse(viewerUrl)]);
    },
  );

  testWidgets('live subdomain root shows watch and the main root stays home', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final repository = FakeProjectRepository(() async => []);
    final dependencies = fakeDependencies(repository);

    await tester.pumpWidget(
      PortfolioApp(
        dependencies: dependencies,
        locale: const Locale('en'),
        hostname: PortfolioContent.watchHost,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WatchView), findsOneWidget);
    expect(find.text('Stream unavailable'), findsOneWidget);
    expect(find.text('Personal Projects'), findsNothing);
    expect(find.byType(BackButton), findsNothing);
    expect(repository.calls, 0);

    await tester.pumpWidget(
      PortfolioApp(
        dependencies: dependencies,
        locale: const Locale('en'),
        hostname: 'meifagundes.com',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WatchView), findsNothing);
    await tester.scrollUntilVisible(find.text('Personal Projects'), 160);
    expect(find.text('Personal Projects'), findsOneWidget);
    expect(repository.calls, 1);
    expect(tester.takeException(), isNull);
  });
}
