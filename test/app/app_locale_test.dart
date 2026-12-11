import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/app/app_locale.dart';

void main() {
  test('Browser language resolver chooses the first supported base code', () {
    expect(AppLocale.supportedLanguageCodes, containsAll(['pt', 'en']));
    expect(AppLocale.resolveLanguageCode(['pt-BR', 'en-US']), 'pt');
    expect(AppLocale.resolveLanguageCode(['fr-FR', 'en-US']), 'en');
    expect(AppLocale.resolveLanguageCode(['fr', 'es']), 'pt');
    expect(AppLocale.resolveLanguageCode(const []), 'pt');
  });

  test('Locale resolution preserves browser preference order', () {
    final locale = AppLocale.resolve(const [Locale('fr'), Locale('en', 'US')]);
    expect(locale, const Locale('en'));
  });
}
