import 'package:flutter/widgets.dart';

import '../l10n/generated/app_localizations.dart';

abstract final class AppLocale {
  static Iterable<String> get supportedLanguageCodes =>
      AppLocalizations.supportedLocales.map((locale) => locale.languageCode);

  static Locale resolve(Iterable<Locale>? preferredLocales) => Locale(
    resolveLanguageCode(
      preferredLocales?.map((locale) => locale.languageCode) ?? const [],
    ),
  );

  static String resolveLanguageCode(Iterable<String> languageCodes) {
    final supported = supportedLanguageCodes.toSet();
    for (final languageCode in languageCodes) {
      final baseCode = languageCode.split(RegExp('[-_]')).first.toLowerCase();
      if (supported.contains(baseCode)) return baseCode;
    }
    return 'pt';
  }
}
