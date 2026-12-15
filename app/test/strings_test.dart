import 'package:flutter_test/flutter_test.dart';
import 'package:holool_app/strings.dart';

void main() {
  test('Arabic and English app labels are available', () {
    expect(tr('ar', 'brand'), 'حُلول للتقنية');
    expect(tr('en', 'brand'), 'Holool Technology');
    expect(tr('en', 'requestQuote'), 'Request a quote');
    expect(tr('ar', 'account'), 'حسابي');
    expect(tr('en', 'account'), 'Account');
    expect(tr('ar', 'darkTheme'), 'الوضع الداكن');
    expect(tr('en', 'violetPalette'), 'Violet');
    expect(tr('ar', 'accountProjects'), 'مشاريعي');
    expect(tr('en', 'accountNotificationSettings'), 'Notification preferences');
    expect(tr('ar', 'searchServices'), 'ابحث عن خدمة...');
  });

  test('unknown locale falls back to Arabic', () {
    expect(tr('fr', 'brand'), 'حُلول للتقنية');
  });
  test('customer portal and service filters support both languages', () {
    expect(tr('ar', 'accountRequests'), 'طلبات عروض الأسعار');
    expect(tr('en', 'accountRequests'), 'Quote requests');
    expect(tr('ar', 'allCategories'), 'كل التصنيفات');
    expect(tr('en', 'allCategories'), 'All categories');
  });
}
