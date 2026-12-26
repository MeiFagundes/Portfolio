@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_link_presentation.dart';

void main() {
  test(
    'all six action types resolve the validator ARB keys in both languages',
    () {
      const keys = {
        ProjectLinkType.launch: 'openProject',
        ProjectLinkType.download: 'downloadProject',
        ProjectLinkType.source: 'viewSource',
        ProjectLinkType.documentation: 'viewProjectDocumentation',
        ProjectLinkType.article: 'readProjectArticle',
        ProjectLinkType.tests: 'viewProjectTests',
      };
      expect(keys.keys.toSet(), ProjectLinkType.values.toSet());
      for (final language in ['pt', 'en']) {
        final messages = jsonDecode(
          File('lib/l10n/app_$language.arb').readAsStringSync(),
        ) as Map<String, dynamic>;
        final localizations = lookupAppLocalizations(Locale(language));
        for (final MapEntry(key: type, value: key) in keys.entries) {
          expect(
            type.label(localizations),
            messages[key],
            reason: '$language $type',
          );
          expect(
            type.label(localizations, customLabel: 'Custom'),
            'Custom',
            reason: '$language $type custom label',
          );
        }
      }
    },
  );
}
