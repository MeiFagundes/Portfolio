import 'package:web/web.dart' as web;

final _portfolioTags = <web.Node>[];

void updateSiteMetadata({
  required String language,
  required String title,
  required String? description,
  required String? entryLanguage,
  required String cardDescription,
  required String cardImageAlt,
}) {
  final document = web.document;
  document.documentElement?.setAttribute('lang', language);
  document.title = title;
  final head = document.head;
  if (head == null) return;

  if (description == null) {
    const selector =
        'meta[name="description"], meta[property^="og:"], '
        'link[rel="canonical"], link[rel="alternate"][hreflang]';
    final tags = head.querySelectorAll(selector);
    for (var index = 0; index < tags.length; index++) {
      final tag = tags.item(index);
      if (tag != null) _portfolioTags.add(head.removeChild(tag));
    }
    return;
  }

  for (final tag in _portfolioTags) {
    head.appendChild(tag);
  }
  _portfolioTags.clear();
  head
      .querySelector('meta[name="description"]')
      ?.setAttribute('content', description);
  final alternateLanguage = entryLanguage ?? 'x-default';
  final url = head
      .querySelector('link[rel="alternate"][hreflang="$alternateLanguage"]')
      ?.getAttribute('href');
  if (url != null) {
    head.querySelector('link[rel="canonical"]')?.setAttribute('href', url);
    head.querySelector('meta[property="og:url"]')?.setAttribute('content', url);
  }
  final englishCard = entryLanguage == 'en';
  for (final (property, value) in [
    ('description', cardDescription),
    ('image:alt', cardImageAlt),
    ('locale', englishCard ? 'en_US' : 'pt_BR'),
    ('locale:alternate', englishCard ? 'pt_BR' : 'en_US'),
  ]) {
    head
        .querySelector('meta[property="og:$property"]')
        ?.setAttribute('content', value);
  }
}
