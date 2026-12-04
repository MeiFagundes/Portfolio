import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import 'watch_url.dart';
import 'widgets/stream_frame.dart';

class WatchView extends StatelessWidget {
  const WatchView({super.key, required this.viewerUrl});

  final String viewerUrl;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final embedUrl = watchEmbedUrl(viewerUrl);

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
            child: embedUrl == null
                ? Text(
                    strings.streamUnavailable,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, color: Colors.grey[400]),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1280),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: StreamFrame(
                        url: embedUrl,
                        title: strings.watchTitle,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
