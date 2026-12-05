import '../../data/services/link_launcher.dart';

Future<void> openWatchPage(Uri url) async {
  await const UrlLauncherService().open(url.toString());
}
