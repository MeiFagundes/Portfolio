import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../core/text_styles.dart';
import '../home_view_model.dart';
import 'project_card.dart';

/// Rendering only: data loading and retries belong to the home view model.
class ProjectListView extends StatelessWidget {
  const ProjectListView({super.key, required this.viewModel});

  final HomeViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final Widget content;
    switch (viewModel.status) {
      case ProjectLoadStatus.initial:
      case ProjectLoadStatus.loading:
        content = const SliverToBoxAdapter(
          child: Center(
            child: SizedBox(
              width: 50,
              height: 50,
              child: CircularProgressIndicator(),
            ),
          ),
        );
      case ProjectLoadStatus.error:
        content = SliverToBoxAdapter(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(strings.projectsLoadError),
              TextButton(
                onPressed: viewModel.retry,
                child: Text(strings.retry),
              ),
            ],
          ),
        );
      case ProjectLoadStatus.ready:
        content = viewModel.projects.isEmpty
            ? SliverToBoxAdapter(child: Center(child: Text(strings.noProjects)))
            : SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final project = viewModel.projects[index];
                  return ProjectCard(
                    project,
                    key: ValueKey(project.id),
                    onOpenLink: viewModel.openLink,
                  );
                }, childCount: viewModel.projects.length),
              );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      sliver: SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 20),
                child: Text(strings.personalProjects, style: TextStyles.title),
              ),
            ),
          ),
          content,
        ],
      ),
    );
  }
}
