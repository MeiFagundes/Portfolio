import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/models/project_model.dart';
import 'package:meifagundesdotcom/ui/core/button_icon_label.dart';
import 'package:meifagundesdotcom/ui/core/shared.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_link_presentation.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_metadata_presentation.dart';

import 'technology_tags.dart';

class ProjectCard extends StatefulWidget {
  const ProjectCard(
    this.project, {
    super.key,
    required this.onOpenLink,
    required this.isExpanded,
    required this.onToggleDetails,
    this.deferImage = false,
  });

  final ProjectModel project;
  final Future<bool> Function(String) onOpenLink;
  final bool isExpanded;
  final VoidCallback onToggleDetails;
  final bool deferImage;

  @override
  State<ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<ProjectCard> {
  ProjectModel get project => widget.project;
  Future<bool> Function(String) get onOpenLink => widget.onOpenLink;
  late bool _showImage = !widget.deferImage;
  late final FocusNode _detailsFocusNode;
  ScrollPosition? _position;
  bool _checkScheduled = false;

  @override
  void initState() {
    super.initState();
    _detailsFocusNode = FocusNode(debugLabel: 'project-details-${project.id}');
  }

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
        (_showImage && oldWidget.project.image.url == project.image.url);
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
    _detailsFocusNode.dispose();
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
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Card(
        elevation: project.featured ? 4 : 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(BorderRadiusSizes.level1),
          side: project.featured
              ? BorderSide(color: colors.primary, width: 1.2)
              : BorderSide.none,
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
      key: ValueKey('project-card-vertical-${project.id}'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        textContent(context),
        const SizedBox(height: 15),
        SizedBox(height: 200, width: double.infinity, child: image(context)),
        const SizedBox(height: 15),
        links(context),
      ],
    );
  }

  Widget desktopLayout(BuildContext context) {
    return Row(
      key: ValueKey('project-card-horizontal-${project.id}'),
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
        SizedBox(width: 260, height: 200, child: image(context)),
      ],
    );
  }

  Widget textContent(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final description = project.descriptionForLanguage(
      Localizations.localeOf(context).languageCode,
    );
    final metadata = _metadata(context, strings);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(context, strings),
        if (metadata != null) ...[const SizedBox(height: 5), metadata],
        const SizedBox(height: 5),
        Text(description.concept, style: TextStyles.projectDescription),
        const SizedBox(height: 10),
        Text(description.implementation, style: TextStyles.projectDescription),
        if (description.technicalHighlights.isNotEmpty) ...[
          const SizedBox(height: 6),
          _detailsButton(context, strings),
          if (widget.isExpanded) _highlights(description.technicalHighlights),
        ],
        if (project.technologies.isNotEmpty || project.concepts.isNotEmpty) ...[
          const SizedBox(height: 12),
          TechnologyTags(
            technologies: project.technologies,
            concepts: project.concepts,
          ),
        ],
      ],
    );
  }

  Widget _title(BuildContext context, AppLocalizations strings) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            header: true,
            child: Text(
              project.title,
              style: TextStyles.projectTitle,
              softWrap: true,
            ),
          ),
          if (project.featured)
            DecoratedBox(
              key: ValueKey('featured-${project.id}'),
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  strings.featuredProject,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colors.onSecondaryContainer,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget? _metadata(BuildContext context, AppLocalizations strings) {
    final colors = Theme.of(context).colorScheme;
    final info = project.context;
    final parts = <String>[
      if (info != null) info.type.label(strings),
      if (info?.organization case final organization?
          when organization.isNotEmpty)
        organization,
    ];
    if (parts.isEmpty && project.platforms.isEmpty) return null;
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (parts.isNotEmpty)
          Text(
            parts.join(' · '),
            key: ValueKey('context-${project.id}'),
            softWrap: true,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        if (project.platforms.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final platform in project.platforms)
                _platformBadge(context, strings, platform),
            ],
          ),
      ],
    );
  }

  Widget _platformBadge(
    BuildContext context,
    AppLocalizations strings,
    ProjectPlatform platform,
  ) {
    final label = platform.label(strings);
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        key: ValueKey('platform-${platform.name}'),
        container: true,
        label: label,
        child: ExcludeSemantics(
          child: Icon(platform.icon, size: 18, color: colors.onSurfaceVariant),
        ),
      ),
    );
  }

  Widget _detailsButton(BuildContext context, AppLocalizations strings) {
    final colors = Theme.of(context).colorScheme;
    final semanticLabel = strings.projectActionLabel(
      strings.technicalDetails,
      project.title,
    );
    final style =
        TextButton.styleFrom(
          foregroundColor: colors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(BorderRadiusSizes.level2),
          ),
        ).copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: colors.primary, width: 2)
                : BorderSide.none,
          ),
        );
    return MergeSemantics(
      child: Semantics(
        expanded: widget.isExpanded,
        child: TextButton(
          key: ValueKey('project-details-toggle-${project.id}'),
          focusNode: _detailsFocusNode,
          style: style,
          onPressed: _toggleDetails,
          child: ButtonIconLabel(
            icon: Icon(
              widget.isExpanded ? Icons.expand_less : Icons.expand_more,
              color: colors.primary,
            ),
            label: Text(
              strings.technicalDetails,
              semanticsLabel: semanticLabel,
            ),
          ),
        ),
      ),
    );
  }

  void _toggleDetails() {
    widget.onToggleDetails();
    if (!_detailsFocusNode.hasFocus) _detailsFocusNode.requestFocus();
  }

  Widget _highlights(List<String> highlights) {
    return Padding(
      key: ValueKey('project-details-${project.id}'),
      padding: const EdgeInsets.only(top: 2, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final highlight in highlights)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text('•  ', style: TextStyles.projectDescription),
                  ),
                  Expanded(
                    child: Text(
                      highlight,
                      style: TextStyles.projectDescription,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget links(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final firstLaunchIndex = project.links.indexWhere(
      (link) => link.type == ProjectLinkType.launch,
    );
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      runAlignment: WrapAlignment.start,
      children: [
        for (var index = 0; index < project.links.length; index++)
          _linkButton(
            context,
            strings,
            project.links[index],
            index: index,
            primary: index == firstLaunchIndex,
          ),
      ],
    );
  }

  Widget _linkButton(
    BuildContext context,
    AppLocalizations strings,
    ProjectLink link, {
    required int index,
    required bool primary,
  }) {
    final customLabel = link.labelForLanguage(
      Localizations.localeOf(context).languageCode,
    );
    final label = link.type.label(strings, customLabel: customLabel);
    final semanticLabel = strings.projectActionLabel(label, project.title);
    final key = ValueKey('project-link-${project.id}-$index');
    if (primary) {
      return ElevatedButton(
        key: key,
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
      key: key,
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

  Widget image(BuildContext context) {
    if (!_showImage) return const SizedBox.shrink();
    final alt = project.image.alt?.forLanguage(
      Localizations.localeOf(context).languageCode,
    );
    final visual = Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BorderRadiusSizes.level2),
        child: Image.network(
          project.image.url,
          excludeFromSemantics: true,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => SizedBox(
            key: ValueKey('project-image-fallback-${project.id}'),
            height: 150,
            child: const Center(child: Icon(Icons.broken_image_outlined)),
          ),
        ),
      ),
    );
    if (alt == null) return ExcludeSemantics(child: visual);
    return Semantics(
      key: ValueKey('project-image-semantics-${project.id}'),
      container: true,
      image: true,
      label: alt,
      child: ExcludeSemantics(child: visual),
    );
  }
}
