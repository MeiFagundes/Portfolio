import 'package:web/web.dart' as web;

Future<void> openWatchPage(Uri url) async {
  // Meshcast can mistake a referred top-level visit for an embed.
  final referrerPolicy = web.HTMLMetaElement()
    ..name = 'referrer'
    ..content = 'no-referrer';
  web.document.head?.appendChild(referrerPolicy);
  web.window.location.replace(url.toString());
}
