import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/core/custom_icons.dart';

extension ProjectLinkPresentation on ProjectLinkType {
  IconData get icon => switch (this) {
    ProjectLinkType.launch => Icons.launch_rounded,
    ProjectLinkType.download => Icons.download,
    ProjectLinkType.source => CustomIcons.github,
    ProjectLinkType.documentation => Icons.menu_book_outlined,
    ProjectLinkType.article => Icons.article_outlined,
    ProjectLinkType.tests => Icons.fact_check_outlined,
  };

  String label(AppLocalizations localizations, {String? customLabel}) {
    if (customLabel != null) return customLabel;
    return switch (this) {
      ProjectLinkType.launch => localizations.openProject,
      ProjectLinkType.download => localizations.downloadProject,
      ProjectLinkType.source => localizations.viewSource,
      ProjectLinkType.documentation => localizations.viewProjectDocumentation,
      ProjectLinkType.article => localizations.readProjectArticle,
      ProjectLinkType.tests => localizations.viewProjectTests,
    };
  }
}
