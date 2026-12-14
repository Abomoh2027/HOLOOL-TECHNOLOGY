/// Catalogue pricing rules shared by the store screen and its tests.
///
/// The server recalculates every price in `create_mobile_order`; these rules only
/// decide what the app may offer for direct ordering.
library;

const String storeCurrency = 'YER';

/// Returns the price row that applies now, or null when the item must be quoted.
Map<String, dynamic>? pickPrice(
  dynamic rows, {
  required DateTime now,
  Set<String> types = const {'fixed'},
  String? preferredType,
}) {
  if (rows is! List) return null;
  Map<String, dynamic>? best;
  var bestRank = 3;
  DateTime? bestFrom;
  for (final raw in rows.whereType<Map>()) {
    final row = Map<String, dynamic>.from(raw);
    final type = '${row['price_type']}';
    if (row['is_active'] != true ||
        row['currency_code'] != storeCurrency ||
        row['billing_period'] != null ||
        !types.contains(type)) {
      continue;
    }
    final from = DateTime.tryParse('${row['valid_from']}');
    final until = DateTime.tryParse('${row['valid_until']}');
    if (from != null && from.isAfter(now)) continue;
    if (until != null && !until.isAfter(now)) continue;
    final rank = type == preferredType ? 0 : (type == 'fixed' ? 1 : 2);
    final newer = from != null && (bestFrom == null || from.isAfter(bestFrom));
    if (best == null || rank < bestRank || (rank == bestRank && newer)) {
      best = row;
      bestRank = rank;
      bestFrom = from;
    }
  }
  return best;
}

String formatAmount(num value, {String currency = storeCurrency}) {
  final digits = value.round().abs().toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write(',');
    grouped.write(digits[i]);
  }
  return '${value < 0 ? '-' : ''}$grouped $currency';
}
