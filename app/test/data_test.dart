import 'package:flutter_test/flutter_test.dart';
import 'package:holool_app/data.dart';

void main() {
  test('client submission identifiers are unique UUID v4 values', () {
    final first = createClientSubmissionId();
    final second = createClientSubmissionId();

    expect(first, isNot(second));
    expect(
      first,
      matches(RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        caseSensitive: false,
      )),
    );
  });

  test('service translation maps features and applications', () {
    final item = ContentItem.fromRow(
      {
        'id': 'service-1',
        'slug': 'engineering',
        'service_translations': [
          {
            'locale': 'ar',
            'name': 'خدمات هندسية',
            'short_description': 'وصف مختصر',
            'description': 'وصف كامل',
            'features': ['تصميم', 'تنفيذ'],
            'applications': ['مبانٍ', 'منشآت'],
          },
        ],
      },
      translationKey: 'service_translations',
      titleKey: 'name',
      descriptionKey: 'short_description',
      secondaryKey: 'description',
    );

    expect(item.title, 'خدمات هندسية');
    expect(item.extra['service_translations'], isA<List>());
  });

  test('article body remains available for full article rendering', () {
    final item = ContentItem.fromRow(
      {
        'id': 'article-1',
        'slug': 'technology',
        'article_translations': [
          {
            'locale': 'en',
            'title': 'Technology',
            'excerpt': 'Article summary',
            'body': [
              {'type': 'paragraph', 'children': [{'text': 'Full article body'}]},
            ],
          },
        ],
      },
      translationKey: 'article_translations',
      titleKey: 'title',
      descriptionKey: 'excerpt',
    );

    final translation = (item.extra['article_translations'] as List).first as Map;
    expect(translation['body'], isA<List>());
    expect(translation['body'][0]['children'][0]['text'], 'Full article body');
  });
}
