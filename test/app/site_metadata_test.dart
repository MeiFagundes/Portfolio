@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/app/app.dart';
import 'package:meifagundesdotcom/app/portfolio_content.dart';
import 'package:web/web.dart' as web;

import '../fakes.dart';

void main() {
  testWidgets(
    'localized history updates the live head without duplicate tags',
    (tester) async {
      final head = web.document.head!;
      void add(web.Element element) {
        head.appendChild(element);
        addTearDown(() => element.remove());
      }

      add(web.HTMLMetaElement()..name = 'description');
      add(web.HTMLMetaElement()..setAttribute('property', 'og:locale'));
      add(web.HTMLLinkElement()..rel = 'canonical');
      for (final (key, path) in [
        ('x-default', '/'),
        ('pt', '/pt/'),
        ('en', '/en/'),
      ]) {
        add(
          web.HTMLLinkElement()
            ..rel = 'alternate'
            ..hreflang = key
            ..href = 'https://meifagundes.com$path',
        );
      }

      tester.platformDispatcher.localesTestValue = const [
        Locale('fr'),
        Locale('en'),
      ];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.pumpWidget(
        PortfolioApp(
          initialRoute: '/',
          dependencies: fakeDependencies(FakeProjectRepository(() async => [])),
        ),
      );
      await tester.pumpAndSettle();

      void expectMetadata(
        String language,
        String cardLocale,
        String path,
        String prefix,
      ) {
        expect(web.document.documentElement?.getAttribute('lang'), language);
        expect(head.querySelectorAll('meta[name="description"]').length, 1);
        expect(
          head
              .querySelector('meta[name="description"]')
              ?.getAttribute('content'),
          startsWith(prefix),
        );
        expect(
          head
              .querySelector('meta[property="og:locale"]')
              ?.getAttribute('content'),
          cardLocale,
        );
        expect(
          head.querySelector('link[rel="canonical"]')?.getAttribute('href'),
          'https://meifagundes.com$path',
        );
      }

      expectMetadata('en', 'pt_BR', '/', 'Mobile developer');
      final navigator = Navigator.of(tester.element(find.text('Bluesky')));
      final english = navigator.pushNamed<void>('/en/?ref=card#projects');
      await tester.pumpAndSettle();
      expectMetadata('en', 'en_US', '/en/', 'Mobile developer');
      navigator.pop();
      await english;
      await tester.pumpAndSettle();
      expectMetadata('en', 'pt_BR', '/', 'Mobile developer');

      tester.platformDispatcher.localesTestValue = const [Locale('fr')];
      await tester.pumpAndSettle();
      expectMetadata('pt', 'pt_BR', '/', 'Desenvolvedora mobile');
    },
  );

  testWidgets('live runtime removes portfolio metadata only on the live root', (
    tester,
  ) async {
    final head = web.document.head!;
    final image = web.HTMLMetaElement()..setAttribute('property', 'og:image');
    final canonical = web.HTMLLinkElement()..rel = 'canonical';
    head
      ..appendChild(image)
      ..appendChild(canonical);
    addTearDown(() => image.remove());
    addTearDown(() => canonical.remove());

    await tester.pumpWidget(
      PortfolioApp(
        initialRoute: '/?ref=live',
        hostname: PortfolioContent.watchHost,
        locale: const Locale('en'),
        dependencies: fakeDependencies(FakeProjectRepository(() async => [])),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stream unavailable'), findsOneWidget);
    expect(web.document.title, 'Live stream');
    expect(image.parentNode, isNull);
    expect(canonical.parentNode, isNull);

    final navigator = Navigator.of(
      tester.element(find.text('Stream unavailable')),
    );
    final retired = navigator.pushNamed<void>('/watch');
    await tester.pumpAndSettle();
    expect(find.text('Stream unavailable'), findsNothing);
    expect(web.document.title, 'Mei Fagundes');
    expect(head.querySelector('meta[property="og:image"]'), isNotNull);
    navigator.pop();
    await retired;
    await tester.pumpAndSettle();
    expect(web.document.title, 'Live stream');
    expect(head.querySelector('meta[property="og:image"]'), isNull);
    // Restore the captured test tags before teardown.
    navigator.pushNamed<void>('/watch');
    await tester.pumpAndSettle();
  });
}
