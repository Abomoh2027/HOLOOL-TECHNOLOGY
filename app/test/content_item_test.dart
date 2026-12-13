import 'package:flutter_test/flutter_test.dart';
import 'package:holool_app/data.dart';

void main() {
  group('ContentItem', () {
    test('maps nested Supabase translations into a display item', () {
      final item = ContentItem.fromRow(
        {
          'id': 'service-1',
          'slug': 'website-development',
          'status': 'published',
          'service_translations': [
            {
              'locale': 'ar',
              'name': 'تصميم وتطوير المواقع',
              'short_description': 'مواقع مؤسسية وتجارية.',
              'description': 'وصف تفصيلي للخدمة.',
            },
          ],
        },
        translationKey: 'service_translations',
        titleKey: 'name',
        descriptionKey: 'short_description',
        secondaryKey: 'description',
      );

      expect(item.id, 'service-1');
      expect(item.title, 'تصميم وتطوير المواقع');
      expect(item.description, 'مواقع مؤسسية وتجارية.');
      expect(item.secondary, 'وصف تفصيلي للخدمة.');
      expect(item.extra['status'], 'published');
    });

    test('round trips cached content through JSON', () {
      const original = ContentItem(
        id: 'faq-1',
        slug: 'support-hours',
        title: 'متى يتوفر الدعم؟',
        description: 'تواصل معنا لتحديد موعد.',
        extra: {'sort_order': 2},
      );

      final restored = ContentItem.fromJson(original.toJson());
      expect(restored.id, original.id);
      expect(restored.title, original.title);
      expect(restored.description, original.description);
      expect(restored.extra['sort_order'], 2);
    });
  });
}
