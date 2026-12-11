import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import 'home_view.dart';
import 'home_view_model.dart';

/// Creates the Home session only when its route becomes active.
class HomeRoute extends StatefulWidget {
  const HomeRoute({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<HomeRoute> createState() => _HomeRouteState();
}

class _HomeRouteState extends State<HomeRoute> {
  HomeViewModel? _viewModel;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _activateIfCurrent();
  }

  void _activateIfCurrent() {
    if (_viewModel == null && ModalRoute.isCurrentOf(context) != false) {
      _viewModel = HomeViewModel(
        repository: widget.dependencies.projectRepository,
        linkLauncher: widget.dependencies.linkLauncher,
      )..loadProjects();
    }
  }

  @override
  void didUpdateWidget(covariant HomeRoute oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dependencies != widget.dependencies) {
      _viewModel?.dispose();
      _viewModel = null;
      _activateIfCurrent();
    }
  }

  @override
  void dispose() {
    _viewModel?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = _viewModel;
    return viewModel == null
        ? const SizedBox.shrink()
        : Home(viewModel: viewModel);
  }
}
