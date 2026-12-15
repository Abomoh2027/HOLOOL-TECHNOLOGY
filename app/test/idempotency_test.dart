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
  test('quote response is allowed for the owning user or an active organization member', () {
    expect(
      canCustomerRespondToQuote(
        userId: 'user-a',
        customerUserId: 'user-a',
        organizationId: null,
        activeOrganizationIds: {},
      ),
      isTrue,
    );
    expect(
      canCustomerRespondToQuote(
        userId: 'user-a',
        customerUserId: null,
        organizationId: 'org-a',
        activeOrganizationIds: {'org-a'},
      ),
      isTrue,
    );
    expect(
      canCustomerRespondToQuote(
        userId: 'user-a',
        customerUserId: null,
        organizationId: 'org-a',
        activeOrganizationIds: {},
      ),
      isFalse,
    );
  });
}
