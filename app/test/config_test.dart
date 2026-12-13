import 'package:flutter_test/flutter_test.dart';
import 'package:holool_app/config.dart';

void main() {
  test('Supabase build values are valid when supplied', () {
    // Local developers may run tests without deployment configuration.
    // CI supplies both values, so this assertion verifies they reach Dart.
    if (AppConfig.supabaseUrl.isEmpty &&
        AppConfig.supabasePublishableKey.isEmpty) {
      return;
    }

    expect(AppConfig.supabaseUrl, startsWith('https://'));
    expect(AppConfig.supabasePublishableKey, startsWith('sb_publishable_'));
    expect(AppConfig.isConfigured, isTrue);
  });
}
