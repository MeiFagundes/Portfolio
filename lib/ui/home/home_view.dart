import 'package:material_ui/material_ui.dart';
import 'package:meifagundesdotcom/ui/home/home_view_model.dart';
import 'package:meifagundesdotcom/l10n/generated/app_localizations.dart';
import 'package:meifagundesdotcom/app/portfolio_content.dart';
import 'package:meifagundesdotcom/ui/home/widgets/profile.dart';
import 'package:meifagundesdotcom/ui/home/widgets/project_list_view.dart';
import 'package:meifagundesdotcom/ui/core/padding_sizes.dart';

class Home extends StatelessWidget {
  const Home({super.key, required this.viewModel});
  final HomeViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return constraints.maxWidth >= 1160 &&
                    constraints.maxHeight >= 700 &&
                    MediaQuery.textScalerOf(context).scale(1) <= 1.2
                ? desktopLayout(context)
                : mobileLayout(context);
          },
        ),
      ),
    );
  }

  Widget mobileLayout(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth = constraints.maxWidth < 800
            ? constraints.maxWidth
            : 800.0;
        final horizontalPadding =
            (constraints.maxWidth - contentWidth) / 2 + 20;
        return CustomScrollView(
          scrollCacheExtent: const ScrollCacheExtent.pixels(600),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                20,
                horizontalPadding,
                20,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: Center(
                      child: Column(
                        children: [
                          Profile(onOpenLink: viewModel.openLink),
                          const Divider(),
                        ],
                      ),
                    ),
                  ),
                  projectList,
                  SliverToBoxAdapter(
                    child: Center(
                      child: Column(
                        children: [
                          sourceButton(context),
                          versionNumber(context),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget desktopLayout(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 1500),
        child: Row(
          children: [
            SizedBox(width: PaddingSizes.homePadding),
            Expanded(
              flex: 5,
              child: Container(
                constraints: const BoxConstraints(maxHeight: 700),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Profile(onOpenLink: viewModel.openLink),
                      sourceButton(context),
                      versionNumber(context),
                    ],
                  ),
                ),
              ),
            ),
            SizedBox(width: PaddingSizes.homePadding),
            Expanded(
              flex: 10,
              child: CustomScrollView(
                scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                slivers: [projectList],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget sourceButton(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppLocalizations.of(context).builtWith,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Colors.grey,
            letterSpacing: 0.7,
          ),
        ),
        const FlutterLogo(size: 58, style: FlutterLogoStyle.horizontal),
      ],
    );
  }

  Widget versionNumber(BuildContext context) {
    return Text(
      AppLocalizations.of(context).appVersion(PortfolioContent.version),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w400,
        color: Colors.grey,
        letterSpacing: 0.7,
      ),
    );
  }

  Widget get projectList => ListenableBuilder(
    listenable: viewModel,
    builder: (context, child) => ProjectListView(viewModel: viewModel),
  );
}
