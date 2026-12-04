import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

class StreamFrame extends StatefulWidget {
  const StreamFrame({super.key, required this.url, required this.title});

  final Uri url;
  final String title;

  @override
  State<StreamFrame> createState() => _StreamFrameState();
}

class _StreamFrameState extends State<StreamFrame> {
  late final String _viewType;
  late final web.HTMLIFrameElement _iframe;

  @override
  void initState() {
    super.initState();
    _viewType = 'portfolio-stream-${identityHashCode(this)}';
    _iframe = web.HTMLIFrameElement()
      ..allow = 'fullscreen'
      ..allowFullscreen = true
      ..src = widget.url.toString()
      ..setAttribute('title', widget.title)
      ..style.border = '0'
      ..style.display = 'block'
      ..style.width = '100%'
      ..style.height = '100%';
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _iframe,
    );
  }

  @override
  void didUpdateWidget(covariant StreamFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _iframe.src = widget.url.toString();
    if (oldWidget.title != widget.title) {
      _iframe.setAttribute('title', widget.title);
    }
  }

  @override
  void dispose() {
    _iframe.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
