import 'package:flutter_test/flutter_test.dart';
import 'package:holool_app/store_logic.dart';

Map<String, dynamic> price(
  String type,
  num amount, {
  bool active = true,
  String currency = 'YER',
  String from = '2026-01-01T00:00:00Z',
  String? until,
  String? period,
}) =>
    {
      'price_type': type,
      'amount': amount,
      'is_active': active,
      'currency_code': currency,
      'valid_from': from,
      'valid_until': until,
      'billing_period': period,
    };

void main() {
  final now = DateTime.utc(2026, 12, 15);

  test('ignores inactive, foreign, expired, future and recurring prices', () {
    final rows = [
      price('fixed', 1, active: false),
      price('fixed', 2, currency: 'USD'),
      price('fixed', 3, until: '2026-02-01T00:00:00Z'),
      price('fixed', 4, from: '2027-01-01T00:00:00Z'),
      price('fixed', 5, period: 'monthly'),
    ];
    expect(pickPrice(rows, now: now), isNull);
  });

  test('prefers the pricing model, then the newest price', () {
    final rows = [
      price('fixed', 10),
      price('fixed', 20, from: '2026-06-01T00:00:00Z'),
      price('per_user', 30),
    ];
    expect(pickPrice(rows, now: now)?['amount'], 20);
    expect(
      pickPrice(rows, now: now, types: {'fixed', 'per_user'}, preferredType: 'per_user')?['amount'],
      30,
    );
  });

  test('formats amounts with thousands separators', () {
    expect(formatAmount(1234567), '1,234,567 YER');
    expect(formatAmount(950), '950 YER');
  });
}
