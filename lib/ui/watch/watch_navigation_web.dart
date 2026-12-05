import 'package:web/web.dart' as web;

Future<void> openWatchPage(Uri url) async {
  web.window.location.replace(url.toString());
}
