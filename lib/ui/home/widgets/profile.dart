import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/app/portfolio_content.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/ui/core/button_icon_label.dart';
import 'package:meifagundesdotcom/ui/core/custom_icons.dart';
import 'package:meifagundesdotcom/ui/core/text_styles.dart';

class Profile extends StatelessWidget {
  final Future<bool> Function(String) onOpenLink;

  const Profile({super.key, required this.onOpenLink});

  @override
  Widget build(BuildContext context) {
    final localizations = AppLocalizations.of(context);
    const spacer = SizedBox(height: 10);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircleAvatar(
          backgroundImage: AssetImage(PortfolioContent.imageAsset),
          backgroundColor: Colors.transparent,
          maxRadius: 100,
        ),
        spacer,
        Text(PortfolioContent.name, style: TextStyles.profileName),
        spacer,
        const Row(
          children: [
            Spacer(),
            Expanded(flex: 8, child: Divider()),
            Spacer(),
          ],
        ),
        spacer,
        Center(
          child: Text(
            localizations.profileDescription,
            style: TextStyles.profileDescription,
            textAlign: TextAlign.center,
          ),
        ),
        spacer,
        const Row(
          children: [
            Spacer(),
            Expanded(flex: 8, child: Divider()),
            Spacer(),
          ],
        ),
        spacer,
        _contactButtons(context, localizations),
        spacer,
      ],
    );
  }

  Widget _contactButtons(BuildContext context, AppLocalizations strings) {
    final contacts = [
      (strings.email, Icons.email, PortfolioContent.emailUrl),
      (strings.linkedin, CustomIcons.linkedin, PortfolioContent.linkedinUrl),
      (strings.github, CustomIcons.github, PortfolioContent.githubUrl),
      (strings.bluesky, CustomIcons.bluesky, PortfolioContent.blueskyUrl),
    ];
    final theme = Theme.of(context);
    final style = (theme.textTheme.labelLarge ?? const TextStyle(fontSize: 14))
        .merge(theme.textButtonTheme.style?.textStyle?.resolve({}));
    final scaler = MediaQuery.textScalerOf(context);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: Localizations.localeOf(context),
      maxLines: 1,
    );
    final labelWidths = [
      for (final (label, _, _) in contacts)
        (painter
              ..text = TextSpan(text: label, style: style)
              ..layout())
            .width,
    ];
    painter.dispose();
    const targetSize = 48.0;
    const iconSize = 18.0;
    const preferredPadding = 8.0;
    const preferredSpacing = 8.0;
    const compactSpacing = 4.0;
    final iconGap = ButtonIconLabel.spacingFor(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        double buttonWidth(double labelWidth, double padding) => math.max(
          targetSize,
          labelWidth.ceilToDouble() + iconSize + iconGap + padding * 2,
        );

        double rowWidth(double padding) => labelWidths.fold(
          0.0,
          (sum, labelWidth) => sum + buttonWidth(labelWidth, padding),
        );

        final width = constraints.maxWidth;
        var padding = preferredPadding;
        var gap = preferredSpacing;
        final gaps = contacts.length - 1;
        final tightestRow = rowWidth(0);
        if (tightestRow <= width) {
          // Keep a visible gap when possible before compacting button padding.
          final reservedSpace = math.min(
            compactSpacing * gaps,
            width - tightestRow,
          );
          while (padding > 0 && rowWidth(padding) + reservedSpace > width) {
            padding--;
          }
          gap = ((width - rowWidth(padding)) / gaps).clamp(
            0.0,
            preferredSpacing,
          );
        }
        final buttonStyle = TextButton.styleFrom(
          minimumSize: const Size.square(targetSize),
          tapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          padding: EdgeInsets.symmetric(horizontal: padding, vertical: 15),
          textStyle: style,
        );

        return Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: gap,
          children: [
            for (final (index, contact) in contacts.indexed)
              SizedBox(
                width: math.min(
                  width,
                  buttonWidth(labelWidths[index], padding),
                ),
                child: TextButton(
                  style: buttonStyle,
                  onPressed: () => _open(context, contact.$3),
                  child: ButtonIconLabel(
                    icon: Icon(
                      contact.$2,
                      color: Colors.pinkAccent,
                      size: iconSize,
                    ),
                    label: Text(contact.$1),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _open(BuildContext context, String uri) async {
    if (!await onOpenLink(uri) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).linkOpenError)),
      );
    }
  }
}
