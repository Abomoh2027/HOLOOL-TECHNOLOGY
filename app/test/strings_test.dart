import 'package:flutter_test/flutter_test.dart';
import 'package:holool_app/strings.dart';

void main() {
  test('Arabic and English app labels are available', () {
    expect(tr('ar', 'brand'), 'حُلول للتقنية');
    expect(tr('en', 'brand'), 'Holool Technology');
    expect(tr('en', 'requestQuote'), 'Request a quote');
  });

  test('unknown locale falls back to Arabic', () {
    expect(tr('fr', 'brand'), 'حُلول للتقنية');
  });
  test('customer portal and service discovery are fully bilingual', () {
    expect(tr('ar', 'customerPortal'), 'بوابة عملاء حُلول');
    expect(tr('en', 'customerPortal'), 'Holool customer portal');
    expect(tr('ar', 'searchServices'), 'ابحث عن خدمة...');
    expect(tr('en', 'searchServices'), 'Search services...');
    expect(tr('ar', 'myProjects'), 'مشاريعي');
    expect(tr('en', 'myProjects'), 'My projects');
  });

}
