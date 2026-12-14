import 'package:flutter_test/flutter_test.dart';
import 'package:holool_app/data.dart';

void main() {
  test('client submission IDs are unique UUID v4 values', () {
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
}
