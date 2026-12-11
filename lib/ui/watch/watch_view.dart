import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'watch_navigation.dart';
import 'watch_url.dart';

class WatchView extends StatefulWidget {
  const WatchView({
    super.key,
    required this.viewerUrl,
    this.openViewer = openWatchPage,
  });

  final String viewerUrl;
  final Future<void> Function(Uri) openViewer;

  @override
  State<WatchView> createState() => _WatchViewState();
}

class _WatchViewState extends State<WatchView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.isCurrentOf(context) == false) return;
      final url = watchPageUrl(widget.viewerUrl);
      if (url != null) widget.openViewer(url);
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final url = watchPageUrl(widget.viewerUrl);

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(strings.watchTitle),
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: url == null
                ? Text(
                    strings.streamUnavailable,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, color: Colors.grey[400]),
                  )
                : FilledButton(
                    onPressed: () => widget.openViewer(url),
                    child: Text(strings.openStream),
                  ),
          ),
        ),
      ),
    );
  }
}
