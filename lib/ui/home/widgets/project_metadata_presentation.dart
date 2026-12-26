import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/models/project_model.dart';

extension ProjectContextPresentation on ProjectContextType {
  String label(AppLocalizations strings) => switch (this) {
    ProjectContextType.personal => strings.contextPersonal,
    ProjectContextType.research => strings.contextResearch,
    ProjectContextType.academic => strings.contextAcademic,
    ProjectContextType.openSource => strings.contextOpenSource,
    ProjectContextType.experimental => strings.contextExperimental,
    ProjectContextType.professional => strings.contextProfessional,
  };
}

extension ProjectPlatformPresentation on ProjectPlatform {
  IconData get icon => switch (this) {
    ProjectPlatform.android => Icons.android,
    ProjectPlatform.ios => Icons.phone_iphone,
    ProjectPlatform.web => Icons.language,
    ProjectPlatform.windows => Icons.desktop_windows,
    ProjectPlatform.macos => Icons.laptop_mac,
    ProjectPlatform.linux => Icons.computer,
  };

  String label(AppLocalizations strings) => switch (this) {
    ProjectPlatform.android => strings.platformAndroid,
    ProjectPlatform.ios => strings.platformIos,
    ProjectPlatform.web => strings.platformWeb,
    ProjectPlatform.windows => strings.platformWindows,
    ProjectPlatform.macos => strings.platformMacos,
    ProjectPlatform.linux => strings.platformLinux,
  };
}
