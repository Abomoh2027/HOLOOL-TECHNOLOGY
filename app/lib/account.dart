import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'strings.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.locale});
  final String locale;

  @override
  Widget build(BuildContext context) {
    if (!AppConfig.isConfigured) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(tr(locale, 'setupBody'))));
    }
    SupabaseClient client;
    try {
      client = Supabase.instance.client;
    } catch (_) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(tr(locale, 'accountBackendUnavailable'))));
    }
    return StreamBuilder<AuthState>(
      stream: client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final user = snapshot.data?.session?.user ?? client.auth.currentUser;
        if (user == null) return _SignInView(locale: locale);
        return _CustomerDashboard(locale: locale, user: user);
      },
    );
  }
}

class _SignInView extends StatefulWidget {
  const _SignInView({required this.locale});
  final String locale;

  @override
  State<_SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<_SignInView> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  String t(String key) => tr(widget.locale, key);

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = t('accountGenericError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = t('accountEmailFirst'));
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountResetSent'))),
        );
      }
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = t('accountGenericError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        const SizedBox(height: 24),
        Center(
          child: Container(
            width: 76, height: 76,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(Icons.lock_person_rounded, size: 38, color: colors.primary),
          ),
        ),
        const SizedBox(height: 22),
        Text(t('accountTitle'), textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(t('accountSubtitle'), textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant, height: 1.6)),
        const SizedBox(height: 26),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.username, AutofillHints.email],
                    decoration: InputDecoration(labelText: t('accountEmail'), prefixIcon: const Icon(Icons.email_outlined)),
                    validator: (value) => value == null || !value.contains('@') ? t('accountInvalidEmail') : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: t('accountPassword'),
                      prefixIcon: const Icon(Icons.password_rounded),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      ),
                    ),
                    validator: (value) => value == null || value.isEmpty ? t('accountPasswordRequired') : null,
                    onFieldSubmitted: (_) => _signIn(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: colors.error)),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _signIn,
                      icon: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.login_rounded),
                      label: Text(_busy ? t('accountSigningIn') : t('accountSignIn')),
                    ),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: _busy ? null : _resetPassword,
                      child: Text(t('accountForgotPassword')),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(t('accountInviteOnly'), textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.5)),
      ],
    );
  }
}

class _CustomerDashboard extends StatefulWidget {
  const _CustomerDashboard({required this.locale, required this.user});
  final String locale;
  final User user;

  @override
  State<_CustomerDashboard> createState() => _CustomerDashboardState();
}

class _CustomerDashboardState extends State<_CustomerDashboard> {
  late Future<Map<String, dynamic>> _data = _load();

  bool get _ar => widget.locale == 'ar';
  String t(String key) => tr(widget.locale, key);

  Future<Map<String, dynamic>> _load() async {
    final client = Supabase.instance.client;
    final userId = widget.user.id;
    final results = await Future.wait<dynamic>([
      client.from('profiles').select('display_name, phone, avatar_path, locale').eq('id', userId).maybeSingle(),
      client.from('v_projects').select('id, code, name_ar, name_en, status, progress, due_at, milestones, updates').order('updated_at', ascending: false).limit(30),
      client.from('quotes').select('id, quote_number, status, current_version, sent_at, accepted_at, rejected_at, created_at').order('created_at', ascending: false).limit(30),
      client.from('invoices').select('id, invoice_number, status, invoice_date, due_date, currency_code, total_amount, amount_paid, balance_due').neq('status', 'draft').order('created_at', ascending: false).limit(30),
      client.from('v_tickets').select('id, reference, subject, category, priority, status, created_at').order('created_at', ascending: false).limit(30),
      client.from('notifications').select('id, title, body, category, created_at, read_at, action_url').eq('user_id', userId).order('created_at', ascending: false).limit(30),
      client.from('user_notification_preferences').select('in_app_enabled, email_enabled, whatsapp_enabled, sms_enabled').eq('user_id', userId).maybeSingle(),
    ]);
    return {
      'profile': results[0],
      'projects': results[1] as List,
      'quotes': results[2] as List,
      'invoices': results[3] as List,
      'tickets': results[4] as List,
      'notifications': results[5] as List,
      'notificationPreferences': results[6] as Map<String, dynamic>?,
    };
  }

  Future<void> _refresh() async {
    setState(() => _data = _load());
    try { await _data; } catch (_) { /* FutureBuilder renders the error state. */ }
  }

  String _status(String value) {
    const ar = {
      'new': 'جديد', 'in_progress': 'قيد التنفيذ', 'completed': 'مكتمل',
      'on_hold': 'معلق', 'sent': 'مرسل', 'accepted': 'مقبول',
      'rejected': 'مرفوض', 'paid': 'مدفوع', 'partially_paid': 'مدفوع جزئيًا',
      'overdue': 'متأخر', 'open': 'مفتوح', 'resolved': 'تم الحل',
      'closed': 'مغلق', 'pending': 'قيد الانتظار',
    };
    const en = {
      'new': 'New', 'in_progress': 'In progress', 'completed': 'Completed',
      'on_hold': 'On hold', 'sent': 'Sent', 'accepted': 'Accepted',
      'rejected': 'Rejected', 'paid': 'Paid', 'partially_paid': 'Partially paid',
      'overdue': 'Overdue', 'open': 'Open', 'resolved': 'Resolved',
      'closed': 'Closed', 'pending': 'Pending',
    };
    return (_ar ? ar[value] : en[value]) ?? value.replaceAll('_', ' ');
  }

  Widget _section(String title, IconData icon, List rows, Widget Function(Map row) tile) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Icon(icon, color: colors.primary), const SizedBox(width: 9),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
              Text('${rows.length}', style: TextStyle(color: colors.onSurfaceVariant, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 10),
            if (rows.isEmpty)
              Text(t('accountNoItems'), style: TextStyle(color: colors.onSurfaceVariant))
            else
              ...rows.take(5).map((row) => tile(Map<String, dynamic>.from(row as Map))),
          ],
        ),
      ),
    );
  }

  Future<void> _saveNotificationPreference(String key, bool value) async {
    try {
      await Supabase.instance.client.from('user_notification_preferences').upsert({
        'user_id': widget.user.id,
        key: value,
      }, onConflict: 'user_id');
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountPreferenceError'))),
        );
      }
    }
  }

  Widget _notificationSettings(Map<String, dynamic>? preferences) {
    final values = preferences ?? const <String, dynamic>{};
    final colors = Theme.of(context).colorScheme;
    Widget toggle(String key, String label, IconData icon, bool fallback) {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: Icon(icon, color: colors.primary),
        title: Text(label),
        value: values[key] is bool ? values[key] as bool : fallback,
        onChanged: (value) => _saveNotificationPreference(key, value),
      );
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('accountNotificationSettings'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          toggle('in_app_enabled', t('accountInApp'), Icons.notifications_active_outlined, true),
          toggle('email_enabled', t('accountEmailUpdates'), Icons.email_outlined, true),
          toggle('whatsapp_enabled', t('accountWhatsAppUpdates'), Icons.chat_outlined, false),
          toggle('sms_enabled', t('accountSmsUpdates'), Icons.sms_outlined, false),
        ]),
      ),
    );
  }

  Widget _simpleTile(String title, String subtitle, String status) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: colors.secondaryContainer, borderRadius: BorderRadius.circular(20)),
        child: Text(_status(status), style: TextStyle(fontSize: 11, color: colors.onSecondaryContainer)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder<Map<String, dynamic>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ListView(padding: const EdgeInsets.all(22), children: [
            Text(t('accountLoadError'), style: TextStyle(color: colors.error)),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: Text(t('accountRetry'))),
            OutlinedButton(onPressed: () => Supabase.instance.client.auth.signOut(), child: Text(t('accountSignOut'))),
          ]);
        }
        final data = snapshot.data!;
        final profile = data['profile'] as Map<String, dynamic>?;
        final displayName = (profile?['display_name'] ?? widget.user.email ?? t('accountCustomer')).toString();
        final projects = data['projects'] as List;
        final quotes = data['quotes'] as List;
        final invoices = data['invoices'] as List;
        final tickets = data['tickets'] as List;
        final notifications = data['notifications'] as List;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(18),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(children: [
                    CircleAvatar(radius: 26, backgroundColor: colors.primaryContainer,
                      child: Icon(Icons.person_rounded, color: colors.primary, size: 28)),
                    const SizedBox(width: 13),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t('accountWelcome'), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                      Text(displayName, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      Text(widget.user.email ?? '', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                    ])),
                    IconButton(tooltip: t('accountSignOut'), onPressed: () => Supabase.instance.client.auth.signOut(),
                      icon: const Icon(Icons.logout_rounded)),
                  ]),
                ),
              ),
              _section(t('accountProjects'), Icons.work_outline_rounded, projects, (row) =>
                _simpleTile(_ar ? (row['name_ar'] ?? row['code']).toString() : (row['name_en'] ?? row['code']).toString(),
                  '${t('accountProgress')}: ${row['progress'] ?? 0}%', row['status']?.toString() ?? 'new')),
              _section(t('accountQuotes'), Icons.request_quote_outlined, quotes, (row) =>
                _simpleTile(row['quote_number']?.toString() ?? '', '${t('accountVersion')}: ${row['current_version'] ?? 1}', row['status']?.toString() ?? 'pending')),
              _section(t('accountInvoices'), Icons.receipt_long_outlined, invoices, (row) =>
                _simpleTile(row['invoice_number']?.toString() ?? '',
                  '${row['currency_code'] ?? ''} ${row['total_amount'] ?? 0} · ${t('accountBalance')}: ${row['balance_due'] ?? 0}',
                  row['status']?.toString() ?? 'pending')),
              _section(t('accountTickets'), Icons.support_agent_rounded, tickets, (row) =>
                _simpleTile(row['reference']?.toString() ?? row['subject']?.toString() ?? '',
                  row['subject']?.toString() ?? '', row['status']?.toString() ?? 'open')),
              _section(t('accountNotifications'), Icons.notifications_none_rounded, notifications, (row) =>
                _simpleTile(row['title']?.toString() ?? '', row['body']?.toString() ?? '',
                  row['read_at'] == null ? 'new' : 'completed')),
              _notificationSettings(data['notificationPreferences'] as Map<String, dynamic>?),
            ],
          ),
        );
      },
    );
  }
}
