Uri? watchEmbedUrl(String configuredUrl) {
  final value = configuredUrl.trim();
  if (value.isEmpty) return null;

  final uri = Uri.tryParse(value);
  if (uri == null ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty) {
    return null;
  }

  if (uri.queryParametersAll.containsKey('cleanoutput')) return uri;
  return uri.replace(
    query: uri.query.isEmpty ? 'cleanoutput' : '${uri.query}&cleanoutput',
  );
}
