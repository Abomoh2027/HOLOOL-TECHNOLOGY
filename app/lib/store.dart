import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data.dart';
import 'store_logic.dart';
import 'strings.dart';

class StoreItem {
  const StoreItem({
    required this.id,
    required this.type,
    required this.name,
    required this.description,
    this.price,
  });

  final String id;
  final String type;
  final String name;
  final String description;
  final num? price;

  String get key => '$type:$id';
}

/// Kept for the app session so leaving the store does not empty the cart.
final Map<String, ({StoreItem item, int quantity})> _cart = {};

/// A retry of the same order reuses its key, so a lost response cannot duplicate it.
final Map<String, String> _pendingOrderKeys = {};

SupabaseClient? _clientOrNull() {
  if (!AppConfig.isConfigured) return null;
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
}

Future<List<StoreItem>> _loadCatalog(String locale) async {
  final client = _clientOrNull();
  if (client == null) throw StateError('Supabase is unavailable.');
  final now = DateTime.now().toUtc();
  const priceColumns = 'amount, price_type, billing_period, currency_code, is_active, valid_from, valid_until';

  Future<List<Map<String, dynamic>>> published(String table, String columns) => client
      .from(table)
      .select(columns)
      .eq('status', 'published')
      .isFilter('archived_at', null)
      .not('published_at', 'is', null)
      .lte('published_at', now.toIso8601String())
      .order('sort_order', ascending: true);

  final results = await Future.wait([
    published('services', 'id, slug, pricing_model, service_translations(locale, name, short_description), service_prices($priceColumns)'),
    published('products', 'id, slug, pricing_model, product_translations(locale, name, short_description), product_prices($priceColumns)'),
    published('packages', 'id, slug, package_type, package_translations(locale, name, description), package_prices($priceColumns)'),
  ]);

  StoreItem build(Map<String, dynamic> row, String type, String descriptionKey, num? price) {
    final translations = (row['${type}_translations'] as List? ?? const []).whereType<Map>().toList();
    Map? translation;
    for (final wanted in [locale, 'ar']) {
      translation ??= translations.where((entry) => entry['locale'] == wanted).firstOrNull;
    }
    return StoreItem(
      id: '${row['id']}',
      type: type,
      name: '${translation?['name'] ?? row['slug']}',
      description: '${translation?[descriptionKey] ?? ''}',
      price: price,
    );
  }

  return [
    for (final row in results[0])
      build(row, 'service', 'short_description', pickPrice(row['service_prices'], now: now)?['amount'] as num?),
    for (final row in results[1])
      build(
        row,
        'product',
        'short_description',
        row['pricing_model'] == 'subscription'
            ? null
            : pickPrice(
                row['product_prices'],
                now: now,
                types: const {'fixed', 'per_user', 'per_branch'},
                preferredType: '${row['pricing_model']}',
              )?['amount'] as num?,
      ),
    for (final row in results[2])
      if (row['package_type'] != 'subscription')
        build(row, 'package', 'description', pickPrice(row['package_prices'], now: now)?['amount'] as num?),
  ];
}

class StorePage extends StatefulWidget {
  const StorePage({super.key, required this.locale, required this.onRequestQuote});
  final String locale;
  final void Function({String? serviceId}) onRequestQuote;

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  late Future<List<StoreItem>> _catalog = _loadCatalog(widget.locale);

  String t(String key) => tr(widget.locale, key);

  int get _count => _cart.values.fold(0, (total, line) => total + line.quantity);

  void _add(StoreItem item) {
    setState(() {
      final quantity = (_cart[item.key]?.quantity ?? 0) + 1;
      _cart[item.key] = (item: item, quantity: quantity);
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('storeTitle')),
        actions: [
          IconButton(
            tooltip: t('storeOrders'),
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => _open(_OrdersPage(locale: widget.locale)),
          ),
          IconButton(
            tooltip: t('storeCart'),
            icon: Badge(isLabelVisible: _count > 0, label: Text('$_count'), child: const Icon(Icons.shopping_cart_outlined)),
            onPressed: () => _open(_CartPage(locale: widget.locale)),
          ),
        ],
      ),
      body: FutureBuilder<List<StoreItem>>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _Message(
              text: t('storeLoadError'),
              action: t('accountRetry'),
              onAction: () => setState(() {
                _catalog = _loadCatalog(widget.locale);
              }),
            );
          }
          final items = snapshot.data ?? const <StoreItem>[];
          if (items.isEmpty) return _Message(text: t('accountNoItems'));
          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final price = item.price;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(t('storeType_${item.type}'), style: TextStyle(color: colors.onSurfaceVariant)),
                      if (item.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(item.description),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              price == null ? t('storeQuoteOnly') : formatAmount(price),
                              style: TextStyle(color: colors.primary, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (price != null)
                            FilledButton.icon(
                              onPressed: () => _add(item),
                              icon: const Icon(Icons.add_shopping_cart_rounded),
                              label: Text(t('storeAdd')),
                            )
                          else
                            OutlinedButton(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onRequestQuote(serviceId: item.type == 'service' ? item.id : null);
                              },
                              child: Text(t('requestQuote')),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _CartPage extends StatefulWidget {
  const _CartPage({required this.locale});
  final String locale;

  @override
  State<_CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<_CartPage> {
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _orderNumber;

  String t(String key) => tr(widget.locale, key);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _setQuantity(String key, int quantity) {
    setState(() {
      final line = _cart[key];
      if (line == null) return;
      if (quantity <= 0) {
        _cart.remove(key);
      } else {
        _cart[key] = (item: line.item, quantity: quantity);
      }
    });
  }

  Future<void> _checkout() async {
    final client = _clientOrNull();
    if (client?.auth.currentUser == null) {
      setState(() => _error = t('storeSignInFirst'));
      return;
    }
    final items = [
      for (final line in _cart.values) {'type': line.item.type, 'id': line.item.id, 'quantity': line.quantity},
    ];
    final signature = '${client!.auth.currentUser!.id}|${jsonEncode(items)}';
    final idempotencyKey = _pendingOrderKeys.putIfAbsent(signature, createClientSubmissionId);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await client.rpc('create_mobile_order', params: {
        'p_currency_code': storeCurrency,
        'p_items': items,
        'p_organization_id': null,
        'p_coupon_code': null,
        'p_idempotency_key': idempotencyKey,
        'p_customer_note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      });
      if (result is! Map || result['ok'] != true) throw StateError('Order was not created.');
      _pendingOrderKeys.remove(signature);
      _cart.clear();
      if (mounted) setState(() => _orderNumber = '${result['order_number']}');
    } catch (error) {
      debugPrint('Order could not be submitted: $error');
      if (mounted) setState(() => _error = t('storeOrderError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final total = _cart.values.fold<num>(0, (sum, line) => sum + (line.item.price ?? 0) * line.quantity);
    return Scaffold(
      appBar: AppBar(title: Text(t('storeCart'))),
      body: _orderNumber != null
          ? _Message(text: '${t('storeOrderSent')}\n$_orderNumber')
          : _cart.isEmpty
              ? _Message(text: t('storeCartEmpty'))
              : ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    for (final entry in _cart.entries)
                      Card(
                        child: ListTile(
                          title: Text(entry.value.item.name),
                          subtitle: Text(formatAmount((entry.value.item.price ?? 0) * entry.value.quantity)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                onPressed: _busy ? null : () => _setQuantity(entry.key, entry.value.quantity - 1),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              Text('${entry.value.quantity}'),
                              IconButton(
                                onPressed: _busy ? null : () => _setQuantity(entry.key, entry.value.quantity + 1),
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    TextField(controller: _note, maxLines: 3, decoration: InputDecoration(labelText: t('accountOptionalComment'))),
                    const SizedBox(height: 14),
                    Text('${t('storeTotal')}: ${formatAmount(total)}', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(t('storePaymentNote'), style: TextStyle(color: colors.onSurfaceVariant)),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(_error!, style: TextStyle(color: colors.error)),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: _busy ? null : _checkout,
                      child: Text(_busy ? t('sending') : t('storeConfirm')),
                    ),
                  ],
                ),
    );
  }
}

class _OrdersPage extends StatefulWidget {
  const _OrdersPage({required this.locale});
  final String locale;

  @override
  State<_OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<_OrdersPage> {
  late Future<List<Map<String, dynamic>>> _orders = _load();

  String t(String key) => tr(widget.locale, key);

  Future<List<Map<String, dynamic>>> _load() async {
    final client = _clientOrNull();
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return const [];
    return client
        .from('orders_api')
        .select('id, order_number, status, currency_code, total_amount, created_at')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = _clientOrNull()?.auth.currentUser != null;
    return Scaffold(
      appBar: AppBar(title: Text(t('storeOrders'))),
      body: !signedIn
          ? _Message(text: t('storeSignInFirst'))
          : FutureBuilder<List<Map<String, dynamic>>>(
              future: _orders,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _Message(
                    text: t('accountLoadError'),
                    action: t('accountRetry'),
                    onAction: () => setState(() {
                      _orders = _load();
                    }),
                  );
                }
                final rows = snapshot.data ?? const <Map<String, dynamic>>[];
                if (rows.isEmpty) return _Message(text: t('accountNoItems'));
                return ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    for (final row in rows)
                      Card(
                        child: ListTile(
                          title: Text('${row['order_number']}'),
                          subtitle: Text('${t('orderStatus_${row['status']}')} · ${'${row['created_at']}'.split('T').first}'),
                          trailing: Text(formatAmount(
                            num.tryParse('${row['total_amount']}') ?? 0,
                            currency: '${row['currency_code']}',
                          )),
                        ),
                      ),
                  ],
                );
              },
            ),
    );
  }
}

class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, required this.locale});
  final String locale;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _input = TextEditingController();
  final List<({bool mine, String text})> _messages = [];
  String? _conversationId;
  String? _error;
  bool _busy = false;

  String t(String key) => tr(widget.locale, key);

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final prompt = _input.text.trim();
    if (prompt.isEmpty || _busy) return;
    final client = _clientOrNull();
    if (client?.auth.currentUser == null) {
      setState(() => _error = t('storeSignInFirst'));
      return;
    }
    setState(() {
      _messages.add((mine: true, text: prompt));
      _busy = true;
      _error = null;
    });
    _input.clear();
    try {
      final response = await client!.functions.invoke('ai-assistant-chat', body: {
        'message': prompt,
        'locale': widget.locale,
        'conversation_id': ?_conversationId,
      });
      final data = response.data;
      if (data is! Map || data['answer'] == null) throw StateError('No answer.');
      if (!mounted) return;
      setState(() {
        _conversationId = data['conversation_id'] as String?;
        _messages.add((mine: false, text: '${data['answer']}'));
      });
    } on FunctionException catch (error) {
      if (mounted) setState(() => _error = error.status == 429 ? t('assistantBusy') : t('assistantError'));
    } catch (_) {
      if (mounted) setState(() => _error = t('assistantError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('assistantTitle'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              // Newest message stays in view: the list is reversed.
              child: ListView(
                reverse: true,
                padding: const EdgeInsets.all(14),
                children: [
                  if (_busy) const LinearProgressIndicator(),
                  for (final message in _messages.reversed)
                    Align(
                      alignment: message.mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                      child: Card(
                        color: message.mine ? colors.primaryContainer : null,
                        child: Padding(padding: const EdgeInsets.all(12), child: SelectableText(message.text)),
                      ),
                    ),
                  Card(child: Padding(padding: const EdgeInsets.all(12), child: Text(t('assistantWelcome')))),
                ],
              ),
            ),
            if (_error != null) Text(_error!, style: TextStyle(color: colors.error)),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 6000,
                      decoration: InputDecoration(hintText: t('assistantHint'), counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(onPressed: _busy ? null : _send, icon: const Icon(Icons.send_rounded)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, textAlign: TextAlign.center),
              if (action != null) ...[
                const SizedBox(height: 12),
                OutlinedButton(onPressed: onAction, child: Text(action!)),
              ],
            ],
          ),
        ),
      );
}
