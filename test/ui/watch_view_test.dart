import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/app/app.dart';
import 'package:meifagundesdotcom/app/bootstrap.dart';
import 'package:meifagundesdotcom/app/dependencies.dart';
import 'package:meifagundesdotcom/app/portfolio_content.dart';
import 'package:meifagundesdotcom/data/services/link_launcher.dart';
import 'package:meifagundesdotcom/ui/watch/watch_url.dart';
import 'package:meifagundesdotcom/ui/watch/watch_view.dart';
import 'package:meifagundesdotcom/ui/watch/widgets/stream_frame.dart';

import '../fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('watchEmbedUrl', () {
    test('returns null without a valid public HTTP viewer URL', () {
      expect(watchEmbedUrl(''), isNull);
      expect(watchEmbedUrl('   '), isNull);
      expect(watchEmbedUrl('not a URL'), isNull);
      expect(watchEmbedUrl('javascript:alert(1)'), isNull);
    });

    test('adds cleanoutput without changing existing parameters', () {
      final uri = watchEmbedUrl(
        'https://vdo.ninja/?view=publicViewer&scene&muted=false#stream',
      );

      expect(
        uri.toString(),
        'https://vdo.ninja/?view=publicViewer&scene&muted=false'
        '&cleanoutput#stream',
      );
    });

    test('does not duplicate an existing cleanoutput parameter', () {
      const url = 'https://vdo.ninja/?view=publicViewer&cleanoutput';
      expect(watchEmbedUrl(url).toString(), url);
    });
  });

  testWidgets('/watch explains when the viewer URL is not configured', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/watch';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);

    await tester.pumpWidget(
      PortfolioBootstrap(
        initialize: () async =>
            fakeDependencies(FakeProjectRepository(() async => [])),
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WatchView), findsOneWidget);
    expect(find.text('Stream unavailable'), findsOneWidget);
    expect(find.byType(StreamFrame), findsNothing);
  });

  testWidgets(
    '/watch embeds the configured viewer at desktop and mobile sizes',
    (tester) async {
      tester.platformDispatcher.defaultRouteNameTestValue = '/watch';
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1;

      final dependencies = AppDependencies(
        projectRepository: FakeProjectRepository(() async => []),
        linkLauncher: const UrlLauncherService(),
        watchViewerUrl: 'https://vdo.ninja/?view=publicViewer&label=Portfolio',
      );
      await tester.pumpWidget(
        PortfolioApp(dependencies: dependencies, locale: const Locale('en')),
      );
      await tester.pumpAndSettle();

      for (final size in [const Size(1440, 900), const Size(390, 844)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();

        expect(find.byType(WatchView), findsOneWidget);
        expect(find.text('Stream unavailable'), findsNothing);
        final frame = tester.widget<StreamFrame>(find.byType(StreamFrame));
        expect(
          frame.url.toString(),
          'https://vdo.ninja/?view=publicViewer&label=Portfolio&cleanoutput',
        );
        final frameSize = tester.getSize(find.byType(StreamFrame));
        expect(frameSize.width / frameSize.height, closeTo(16 / 9, 0.001));
        expect(frameSize.width, lessThanOrEqualTo(size.width));
        expect(frameSize.height, lessThanOrEqualTo(size.height));
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('live subdomain root shows watch and the main root stays home', (
    tester,
  ) async {
    tester.platformDispatcher.defaultRouteNameTestValue = '/';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    final dependencies = fakeDependencies(
      FakeProjectRepository(() async => []),
    );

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

    await tester.pumpWidget(
      PortfolioApp(
        dependencies: dependencies,
        locale: const Locale('en'),
        hostname: 'meifagundes.com',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WatchView), findsNothing);
    expect(find.text('Personal Projects'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
