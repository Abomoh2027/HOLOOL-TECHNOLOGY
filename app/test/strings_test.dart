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
}
