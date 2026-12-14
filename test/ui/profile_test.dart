@TestOn('vm')
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/app/app.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/ui/core/custom_icons.dart';
import 'package:meifagundesdotcom/ui/home/widgets/profile.dart';

import '../fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final openSans = FontLoader('OpenSans')
      ..addFont(rootBundle.load('assets/fonts/OpenSans-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/OpenSans-SemiBold.ttf'));
    await openSans.load();
  });

  for (final locale in [const Locale('en'), const Locale('pt')]) {
    testWidgets('contact layout and Bluesky action in $locale', (tester) async {
      final launcher = FakeLinkLauncher();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1440, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        PortfolioApp(
          locale: locale,
          dependencies: fakeDependencies(
            FakeProjectRepository(() async => []),
            launcher,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final profile = find.byType(Profile);
      final strings = AppLocalizations.of(tester.element(profile));
      final labels = [
        strings.email,
        strings.linkedin,
        strings.github,
        strings.bluesky,
      ];
      final buttons = [
        for (final label in labels) find.widgetWithText(TextButton, label),
      ];
      final icon = find.byIcon(CustomIcons.bluesky);
      expect(tester.widget<Icon>(icon).color, Colors.pinkAccent);
      expect(
        DefaultTextStyle.of(tester.element(find.text(strings.bluesky)))
            .style
            .color,
        Colors.pinkAccent,
      );
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Bluesky'), findsOneWidget);
      semantics.dispose();
      await tester.tap(icon);
      expect(launcher.lastUri, 'https://bsky.app/profile/meifagundes.com');

      double firstGap(List<Rect> bounds) => bounds[1].left - bounds[0].right;
      final wideGap = firstGap(buttons.map(tester.getRect).toList());
      expect(wideGap, 8);
      for (final (width, height, scale, oneLine) in [
        (336.0, 800.0, 1.0, true),
        (390.0, 800.0, 1.0, true),
        (1159.0, 800.0, 1.0, true),
        (1160.0, 800.0, 1.0, true),
        (1440.0, 900.0, 1.0, true),
        (320.0, 700.0, 1.0, false),
        (320.0, 700.0, 2.0, false),
      ]) {
        tester.view.physicalSize = Size(width, height);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await tester.pumpAndSettle();
        final bounds = buttons.map(tester.getRect).toList();
        final available = tester.getRect(profile);
        for (var index = 0; index < bounds.length; index++) {
          final rect = bounds[index];
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.left, greaterThanOrEqualTo(available.left));
          expect(rect.right, lessThanOrEqualTo(available.right));
          if (index == 0) continue;
          final previous = bounds[index - 1];
          expect(previous.overlaps(rect), isFalse);
          expect(
            rect.center.dy > previous.center.dy ||
                (rect.center.dy == previous.center.dy &&
                    rect.left >= previous.right),
            isTrue,
          );
        }
        if (oneLine) {
          expect(bounds.map((rect) => rect.center.dy).toSet(), hasLength(1));
          expect(
            (bounds.first.left + bounds.last.right) / 2,
            closeTo(available.center.dx, .01),
          );
        }
        if (width == 390) {
          expect(firstGap(bounds), inInclusiveRange(4, wideGap));
        }
        if (width == 336) {
          expect(firstGap(bounds), inInclusiveRange(0, 4));
        }
        expect(
          tester.getTopLeft(find.text(strings.bluesky)).dx -
              tester.getTopRight(icon).dx,
          closeTo(scale == 2 ? 2 : 4, .01),
        );
        expect(tester.takeException(), isNull);
      }
    });
  }
}
