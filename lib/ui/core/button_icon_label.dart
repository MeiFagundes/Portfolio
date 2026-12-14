import 'package:material_ui/material_ui.dart';

class ButtonIconLabel extends StatelessWidget {
  const ButtonIconLabel({super.key, required this.icon, required this.label});

  final Widget icon;
  final Widget label;

  static double spacingFor(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    // Half the default Material icon gap, including at enlarged text sizes.
    return 4 - (scale.clamp(1.0, 2.0) - 1) * 2;
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: spacingFor(context),
    children: [
      icon,
      Flexible(child: label),
    ],
  );
}
