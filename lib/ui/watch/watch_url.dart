final _meshcastViewerPath = RegExp(r'^/view/st_[A-Za-z0-9_-]+/?$');

Uri? watchPageUrl(String configuredUrl) {
  final uri = Uri.tryParse(configuredUrl.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'app.meshcast.io' ||
      uri.port != 443 ||
      !_meshcastViewerPath.hasMatch(uri.path) ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}
