import 'package:flutter/material.dart';

class StreamFrame extends StatelessWidget {
  const StreamFrame({super.key, required this.url, required this.title});

  final Uri url;
  final String title;

  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
}
