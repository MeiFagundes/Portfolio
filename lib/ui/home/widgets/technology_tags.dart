import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';

/// Project labels are content, not links or interactive filters.
class TechnologyTags extends StatelessWidget {
  const TechnologyTags({
    super.key,
    required this.technologies,
    this.concepts = const [],
  });

  final List<String> technologies;
  final List<String> concepts;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (technologies.isNotEmpty)
          _group(
            context,
            key: const ValueKey('technologies-group'),
            label: strings.projectTechnologies,
            tags: technologies,
            keyPrefix: 'technology',
            filled: true,
          ),
        if (technologies.isNotEmpty && concepts.isNotEmpty)
          const SizedBox(height: 10),
        if (concepts.isNotEmpty)
          _group(
            context,
            key: const ValueKey('concepts-group'),
            label: strings.projectConcepts,
            tags: concepts,
            keyPrefix: 'concept',
            filled: false,
          ),
      ],
    );
  }

  Widget _group(
    BuildContext context, {
    required Key key,
    required String label,
    required List<String> tags,
    required String keyPrefix,
    required bool filled,
  }) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            label,
            style: textTheme.labelLarge?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) => Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in tags)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                  child: DecoratedBox(
                    key: ValueKey('$keyPrefix-$tag'),
                    decoration: ShapeDecoration(
                      color: filled ? colors.secondaryContainer : null,
                      shape: StadiumBorder(
                        side: filled
                            ? BorderSide.none
                            : BorderSide(color: colors.outline),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        tag,
                        softWrap: true,
                        style: textTheme.labelLarge?.copyWith(
                          color: filled
                              ? colors.onSecondaryContainer
                              : colors.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
