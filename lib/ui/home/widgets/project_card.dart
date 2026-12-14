import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/core/button_icon_label.dart';
import 'package:meifagundesdotcom/ui/core/shared.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_link_presentation.dart';

import 'technology_tags.dart';

class ProjectCard extends StatefulWidget {
  const ProjectCard(
    this.project, {
    super.key,
    required this.onOpenLink,
    this.deferImage = false,
  });

  final ProjectModel project;
  final Future<bool> Function(String) onOpenLink;
  final bool deferImage;

  @override
  State<ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<ProjectCard> {
  ProjectModel get project => widget.project;
  Future<bool> Function(String) get onOpenLink => widget.onOpenLink;
  late bool _showImage = !widget.deferImage;
  ScrollPosition? _position;
  bool _checkScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_showImage) _watchViewport();
  }

  @override
  void didUpdateWidget(covariant ProjectCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _showImage =
        !widget.deferImage ||
        (_showImage && oldWidget.project.imagePath == project.imagePath);
    _watchViewport();
  }

  void _watchViewport() {
    final position = _showImage ? null : Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_scheduleImageCheck);
      _position = position;
      position?.addListener(_scheduleImageCheck);
    }
    if (!_showImage) _scheduleImageCheck();
  }

  void _scheduleImageCheck() {
    if (_checkScheduled) return;
    _checkScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkScheduled = false;
      if (!mounted || _showImage) return;

      final position = _position;
      final card = context.findRenderObject();
      if (position != null && card is RenderBox) {
        if (!position.hasContentDimensions || !card.hasSize) return;
        final viewport = RenderAbstractViewport.of(card);
        final top = viewport.getOffsetToReveal(card, 0).offset;
        final height = position.viewportDimension;
        final distanceAhead = top - (position.pixels + height);
        if (distanceAhead > math.min(600, height) ||
            top + card.size.height < position.pixels) {
          return;
        }
      }

      // Once requested, keep the image mounted so scrolling back never
      // changes card geometry or restarts an in-flight image load.
      position?.removeListener(_scheduleImageCheck);
      _position = null;
      setState(() => _showImage = true);
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_scheduleImageCheck);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_showImage) {
      // A resized viewport or reflowed text can bring in a card without a
      // change to the scroll position.
      MediaQuery.sizeOf(context);
      MediaQuery.textScalerOf(context);
      Localizations.localeOf(context);
      _scheduleImageCheck();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Card(
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BorderRadiusSizes.level1),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 665 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.2) {
                return desktopLayout(context);
              } else {
                return mobileLayout(context);
              }
            },
          ),
        ),
      ),
    );
  }

  Widget mobileLayout(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        textContent(context),
        const SizedBox(height: 15),
        SizedBox(height: 200, child: image),
        const SizedBox(height: 15),
        links(context),
      ],
    );
  }

  Widget desktopLayout(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              textContent(context),
              const SizedBox(height: 15),
              links(context),
            ],
          ),
        ),
        const SizedBox(width: 15),
        SizedBox(width: 260, child: image),
      ],
    );
  }

  Widget textContent(BuildContext context) {
    final description = project.descriptionForLanguage(
      Localizations.localeOf(context).languageCode,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        Text(description.concept, style: TextStyles.projectDescription),
        const SizedBox(height: 10),
        Text(description.implementation, style: TextStyles.projectDescription),
        if (project.technologies.isNotEmpty) ...[
          const SizedBox(height: 12),
          TechnologyTags(technologies: project.technologies),
        ],
      ],
    );
  }

  Widget get title => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Semantics(
      header: true,
      child: Text(
        project.title,
        style: TextStyles.projectTitle,
        softWrap: true,
      ),
    ),
  );

  Widget links(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      runAlignment: WrapAlignment.start,
      children: [
        for (final link in project.links) _linkButton(context, strings, link),
      ],
    );
  }

  Widget _linkButton(
    BuildContext context,
    AppLocalizations strings,
    ProjectLink link,
  ) {
    final label = link.type.label(strings);
    final semanticLabel = strings.projectActionLabel(label, project.title);
    if (link.type.isHighlighted) {
      return ElevatedButton(
        onPressed: () => _open(context, link.uri),
        child: ButtonIconLabel(
          icon: Icon(link.type.icon, color: Colors.white),
          label: Text(
            label,
            semanticsLabel: semanticLabel,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
    return TextButton(
      onPressed: () => _open(context, link.uri),
      child: ButtonIconLabel(
        icon: Icon(link.type.icon, color: Colors.pinkAccent),
        label: Text(label, semanticsLabel: semanticLabel),
      ),
    );
  }

  Future<void> _open(BuildContext context, String uri) async {
    if (!await onOpenLink(uri) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).linkOpenError)),
      );
    }
  }

  Widget get image {
    if (!_showImage) return const SizedBox.shrink();
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BorderRadiusSizes.level2),
        child: Image.network(
          project.imagePath,
          excludeFromSemantics: true,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => const SizedBox(
            height: 150,
            child: Center(child: Icon(Icons.broken_image_outlined)),
          ),
        ),
      ),
    );
  }
}
