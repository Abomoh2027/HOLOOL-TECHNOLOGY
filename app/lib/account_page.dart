import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'strings.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.locale});
  final String locale;
  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  SupabaseClient get _db => Supabase.instance.client;
  User? get _user => _db.auth.currentUser;
  String t(String key) => tr(widget.locale, key);

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _ticketSubject = TextEditingController();
  final _ticketBody = TextEditingController();

  StreamSubscription<AuthState>? _authSubscription;
  dynamic _notificationChannel;
  bool _register = false;
  bool _busy = false;
  bool _loading = false;
  bool _inAppNotificationsEnabled = true;
  String? _notice;
  String? _error;

  List<Map<String, dynamic>> _requests = [];
  List<Map<String, dynamic>> _quotes = [];
  List<Map<String, dynamic>> _versions = [];
  List<Map<String, dynamic>> _projects = [];
  List<Map<String, dynamic>> _tasks = [];
  List<Map<String, dynamic>> _invoices = [];
  List<Map<String, dynamic>> _payments = [];
  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _documents = [];

  @override
  void initState() {
    super.initState();
    try {
      _authSubscription = _db.auth.onAuthStateChange.listen((state) {
        if (!mounted) return;
        setState(() { _notice = null; _error = null; });
        if (state.session == null) {
          _stopNotificationRealtime();
          _clearData();
        } else {
          _loadData();
          _startNotificationRealtime();
        }
      });
      if (_user != null) {
        _loadData();
        _startNotificationRealtime();
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant AccountPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.locale != widget.locale && _user != null) _syncLocale();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _stopNotificationRealtime();
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _phone.dispose();
    _ticketSubject.dispose();
    _ticketBody.dispose();
    super.dispose();
  }

  void _stopNotificationRealtime() {
    final channel = _notificationChannel;
    _notificationChannel = null;
    try {
      channel?.unsubscribe();
    } catch (error) {
      debugPrint('Could not stop notification subscription: $error');
    }
  }

  void _startNotificationRealtime() {
    final user = _user;
    if (user == null || !_isConfigured) return;
    _stopNotificationRealtime();
    try {
      _notificationChannel = _db
          .channel('customer-notifications-${user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            callback: (payload) {
              final record = payload.newRecord;
              if (record['user_id']?.toString() == user.id &&
                  record['channel']?.toString() == 'in_app' &&
                  mounted) {
                _loadData();
              }
            },
          )
          .subscribe();
    } catch (error) {
      debugPrint('Notification realtime subscription failed: $error');
    }
  }

  Future<List<Map<String, dynamic>>> _rows(Future<dynamic> Function() query) async {
    try {
      final value = await query();
      if (value is! List) return [];
      return value.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList();
    } catch (error) {
      debugPrint('Customer portal read failed: $error');
      return [];
    }
  }

  dynamic _scopeToCustomer(dynamic query, {
    required String ownerField,
    required String userId,
    required List<String> organizationIds,
  }) {
    if (organizationIds.isEmpty) return query.eq(ownerField, userId);
    return query.or(
      '$ownerField.eq.$userId,organization_id.in.(${organizationIds.join(',')})',
    );
  }

  Future<void> _loadData() async {
    final user = _user;
    if (user == null) { _clearData(); return; }
    if (mounted) setState(() => _loading = true);
    try {
      final profile = await _db.from('profiles')
          .select('display_name,phone,locale').eq('id', user.id).maybeSingle();
      if (profile != null) {
        _name.text = (profile['display_name'] ?? '').toString();
        _phone.text = (profile['phone'] ?? '').toString();
      }
      final notificationPreferences = await _db
          .from('user_notification_preferences')
          .select('in_app_enabled')
          .eq('user_id', user.id)
          .maybeSingle();
      if (notificationPreferences != null) {
        _inAppNotificationsEnabled =
            notificationPreferences['in_app_enabled'] == true;
      }
      final membershipRows = await _rows(() => _db
          .from('organization_memberships')
          .select('organization_id')
          .eq('user_id', user.id)
          .eq('status', 'active'));
      final organizationIds = membershipRows
          .map((row) => row['organization_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList(growable: false);

      final result = await Future.wait<List<Map<String, dynamic>>>([
        _rows(() => _scopeToCustomer(
              _db.from('quote_requests').select(
                  'id,reference_code,status,description,created_at,expected_timeline'),
              ownerField: 'customer_user_id',
              userId: user.id,
              organizationIds: organizationIds,
            ).order('created_at', ascending: false).limit(30)),
        _rows(() => _scopeToCustomer(
              _db.from('quotes').select(
                  'id,quote_number,status,current_version,sent_at,accepted_at,customer_user_id'),
              ownerField: 'customer_user_id',
              userId: user.id,
              organizationIds: organizationIds,
            ).order('created_at', ascending: false).limit(30)),
        _rows(() => _scopeToCustomer(
              _db.from('projects').select(
                  'id,project_code,name,description,status,progress_percent,target_end_date'),
              ownerField: 'customer_user_id',
              userId: user.id,
              organizationIds: organizationIds,
            ).order('created_at', ascending: false).limit(30)),
        _rows(() => _scopeToCustomer(
              _db.from('invoices').select(
                  'id,invoice_number,status,due_date,currency_code,total_amount,amount_paid,balance_due'),
              ownerField: 'customer_user_id',
              userId: user.id,
              organizationIds: organizationIds,
            ).neq('status', 'draft').order('created_at', ascending: false).limit(30)),
        _rows(() => _scopeToCustomer(
              _db.from('payments').select(
                  'id,payment_number,amount,currency_code,method,status,submitted_at'),
              ownerField: 'customer_user_id',
              userId: user.id,
              organizationIds: organizationIds,
            ).order('submitted_at', ascending: false).limit(30)),
        _rows(() => _scopeToCustomer(
              _db.from('support_tickets').select(
                  'id,ticket_number,subject,description,status,priority,created_at,requester_user_id'),
              ownerField: 'requester_user_id',
              userId: user.id,
              organizationIds: organizationIds,
            ).order('created_at', ascending: false).limit(30)),
        _rows(() => _db.from('notifications')
            .select('id,title,body,category,created_at,read_at')
            .eq('user_id', user.id).eq('channel', 'in_app')
            .order('created_at', ascending: false).limit(40)),
        _rows(() {
          final query = _db.from('files_metadata').select(
              'id,bucket_id,object_name,original_file_name,mime_type,byte_size,created_at');
          final scope = organizationIds.isEmpty
              ? query.or('uploaded_by.eq.${user.id},owner_user_id.eq.${user.id}')
              : query.or('uploaded_by.eq.${user.id},owner_user_id.eq.${user.id},organization_id.in.(${organizationIds.join(',')})');
          return scope.order('created_at', ascending: false).limit(40);
        }),
      ]);
      final quoteIds = result[1].map((row) => row['id']).whereType<String>().toList();
      final projectIds = result[2].map((row) => row['id']).whereType<String>().toList();
      final ticketIds = result[5].map((row) => row['id']).whereType<String>().toList();
      final extras = await Future.wait<List<Map<String, dynamic>>>([
        quoteIds.isEmpty ? Future.value(<Map<String, dynamic>>[]) :
          _rows(() => _db.from('quote_versions')
            .select('id,quote_id,version_number,status,currency_code,total_amount,valid_until,terms,customer_notes')
            .inFilter('quote_id', quoteIds).order('version_number', ascending: false)),
        projectIds.isEmpty ? Future.value(<Map<String, dynamic>>[]) :
          _rows(() => _db.from('tasks')
            .select('id,project_id,title,status,due_date')
            .inFilter('project_id', projectIds).eq('is_customer_visible', true)
            .order('sort_order', ascending: true)),
        ticketIds.isEmpty ? Future.value(<Map<String, dynamic>>[]) :
          _rows(() => _db.from('ticket_messages')
            .select('id,ticket_id,sender_user_id,body,created_at')
            .inFilter('ticket_id', ticketIds).eq('is_internal', false)
            .order('created_at', ascending: true)),
      ]);
      if (!mounted) return;
      setState(() {
        _requests = result[0]; _quotes = result[1]; _projects = result[2];
        _invoices = result[3]; _payments = result[4]; _tickets = result[5];
        _notifications = result[6]; _documents = result[7];
        _versions = extras[0]; _tasks = extras[1]; _messages = extras[2];
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() { _loading = false; _error = t('accountLoadFailed'); });
    }
  }

  void _clearData() {
    if (!mounted) return;
    setState(() {
      _requests = []; _quotes = []; _versions = []; _projects = []; _tasks = [];
      _invoices = []; _payments = []; _tickets = []; _messages = [];
      _notifications = []; _documents = []; _loading = false;
    });
  }

  Future<void> _syncLocale() async {
    final user = _user;
    if (user == null) return;
    try { await _db.from('profiles').update({'locale': widget.locale}).eq('id', user.id); } catch (_) {}
  }

  Future<void> _authenticate() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      if (_register) {
        final response = await _db.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'display_name': _name.text.trim(), 'locale': widget.locale},
        );
        if (response.session == null) {
          setState(() => _notice = t('confirmEmail'));
        } else {
          setState(() => _notice = t('accountCreated'));
          await _loadData();
        }
      } else {
        await _db.auth.signInWithPassword(email: _email.text.trim(), password: _password.text);
        await _loadData();
      }
    } on AuthException catch (error) {
      final message = error.message.toLowerCase();
      setState(() => _error = message.contains('invalid login credentials')
          ? t('invalidCredentials') : message.contains('already registered')
          ? t('emailAlreadyUsed') : t('accountGenericError'));
    } catch (_) {
      setState(() => _error = t('accountGenericError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_email.text.trim().isEmpty) { setState(() => _error = t('enterEmailFirst')); return; }
    setState(() { _busy = true; _error = null; });
    try {
      await _db.auth.resetPasswordForEmail(_email.text.trim());
      setState(() => _notice = t('resetEmailSent'));
    } catch (_) { setState(() => _error = t('accountGenericError')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _saveProfile() async {
    final user = _user;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      await _db.from('profiles').update({
        'display_name': _name.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'locale': widget.locale,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', user.id);
      if (mounted) setState(() => _notice = t('profileSaved'));
    } catch (_) { if (mounted) setState(() => _error = t('profileSaveFailed')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try { await _db.auth.signOut(); _clearData(); }
    catch (_) { if (mounted) setState(() => _error = t('accountGenericError')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _setInAppNotifications(bool enabled) async {
    final user = _user;
    if (user == null) return;
    setState(() => _busy = true);
    try {
      await _db.from('user_notification_preferences').upsert({
        'user_id': user.id,
        'in_app_enabled': enabled,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      if (mounted) {
        setState(() {
          _inAppNotificationsEnabled = enabled;
          _notice = t('notificationPreferencesSaved');
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = t('notificationPreferencesFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markRead(String id) async {
    try {
      await _db.rpc('mark_notification_read', params: {'p_notification_id': id});
      await _loadData();
    } catch (_) { if (mounted) setState(() => _error = t('notificationUpdateFailed')); }
  }

  Future<void> _answerQuote(Map<String, dynamic> quote, String decision) async {
    final user = _user;
    if (user == null) return;
    final id = quote['id']?.toString();
    final current = quote['current_version']?.toString();
    Map<String, dynamic>? version;
    for (final row in _versions) {
      if (row['quote_id']?.toString() == id && row['version_number'].toString() == current) {
        version = row; break;
      }
    }
    if (version == null || version['status'] != 'sent') {
      setState(() => _error = t('quoteNoLongerAvailable'));
      await _loadData(); return;
    }
    final note = TextEditingController();
    final comment = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(decision == 'accepted' ? t('acceptQuote') : decision == 'rejected' ? t('rejectQuote') : t('requestRevision')),
        content: TextField(controller: note, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: t('optionalComment'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, note.text.trim()), child: Text(t('send'))),
        ],
      ),
    );
    note.dispose();
    if (comment == null) return;
    setState(() => _busy = true);
    try {
      await _db.from('quote_responses').insert({
        'quote_id': id, 'quote_version_id': version['id'],
        'customer_user_id': user.id, 'decision': decision,
        'comment': comment.isEmpty ? null : comment,
      });
      if (mounted) setState(() => _notice = t('quoteResponseSent'));
      await _loadData();
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = error.code == '23505' ? t('quoteAlreadyAnswered') : t('quoteResponseFailed'));
    } catch (_) { if (mounted) setState(() => _error = t('quoteResponseFailed')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _createTicket() async {
    final user = _user;
    if (user == null) return;
    _ticketSubject.clear(); _ticketBody.clear();
    final submit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('newTicket')),
        content: SizedBox(width: 440, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _ticketSubject, maxLength: 200, decoration: InputDecoration(labelText: t('ticketSubject'))),
          const SizedBox(height: 10),
          TextField(controller: _ticketBody, minLines: 3, maxLines: 6, maxLength: 8000, decoration: InputDecoration(labelText: t('ticketDescription'))),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(t('send'))),
        ],
      ),
    );
    if (submit != true) return;
    if (_ticketSubject.text.trim().length < 3 || _ticketBody.text.trim().length < 10) {
      setState(() => _error = t('ticketValidation')); return;
    }
    setState(() => _busy = true);
    try {
      await _db.from('support_tickets').insert({
        'requester_user_id': user.id, 'created_by': user.id,
        'subject': _ticketSubject.text.trim(), 'description': _ticketBody.text.trim(),
        'status': 'new', 'priority': 'normal', 'source': 'android',
      });
      if (mounted) setState(() => _notice = t('ticketCreated'));
      await _loadData();
    } catch (_) { if (mounted) setState(() => _error = t('ticketCreateFailed')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _reply(Map<String, dynamic> ticket) async {
    final user = _user;
    if (user == null) return;
    final controller = TextEditingController();
    final body = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('replyToTicket')),
        content: TextField(controller: controller, minLines: 3, maxLines: 7, maxLength: 8000, decoration: InputDecoration(labelText: t('message'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: Text(t('send'))),
        ],
      ),
    );
    controller.dispose();
    if (body == null || body.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _db.from('ticket_messages').insert({
        'ticket_id': ticket['id'], 'sender_user_id': user.id, 'body': body, 'is_internal': false,
      });
      if (mounted) setState(() => _notice = t('replySent'));
      await _loadData();
    } catch (_) { if (mounted) setState(() => _error = t('replyFailed')); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _openDocument(Map<String, dynamic> file) async {
    try {
      final url = await _db.storage.from(file['bucket_id'].toString())
          .createSignedUrl(file['object_name'].toString(), 600);
      if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication) && mounted) {
        setState(() => _error = t('documentOpenFailed'));
      }
    } catch (_) { if (mounted) setState(() => _error = t('documentOpenFailed')); }
  }

  String _date(dynamic value) {
    if (value == null) return '—';
    final date = DateTime.tryParse(value.toString());
    if (date == null) return value.toString();
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _amount(dynamic value, dynamic currency) {
    if (value == null) return '—';
    final number = double.tryParse(value.toString()) ?? 0;
    return '${number.toStringAsFixed(2)} ${currency ?? ''}'.trim();
  }

  String _status(dynamic value) {
    final key = 'status_${value?.toString() ?? 'unknown'}';
    final label = t(key);
    return label == key ? (value?.toString() ?? '—') : label;
  }

  Widget _panel(String title, IconData icon, List<Widget> content, {Widget? action}) {
    return _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(icon, color: const Color(0xFF43D5E8), size: 20),
        const SizedBox(width: 9),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900))),
        ?action,
      ]),
      const SizedBox(height: 12),
      if (content.isEmpty) Text(t('noItems'), style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 13))
      else ...content,
    ]));
  }

  Widget _record(String title, String subtitle, dynamic status, {String? trailing}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFF162941), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(subtitle, style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 11, height: 1.5)),
          ],
        ])),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          _StatusChip(value: _status(status)),
          if (trailing != null) ...[
            const SizedBox(height: 5),
            Text(trailing, style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 10)),
          ],
        ]),
      ]),
    );
  }

  Widget _signedInView() {
    final user = _user!;
    final unread = _notifications.where((row) => row['read_at'] == null).length;
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(padding: const EdgeInsets.fromLTRB(18, 15, 18, 30), children: [
        _Panel(child: Row(children: [
          const CircleAvatar(radius: 23, child: Icon(Icons.person_outline_rounded)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_name.text.trim().isEmpty ? (user.email ?? t('account')) : _name.text.trim(), style: const TextStyle(fontWeight: FontWeight.w900)),
            Text(user.email ?? '', style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 11)),
          ])),
          IconButton(onPressed: _busy ? null : _signOut, tooltip: t('logout'), icon: const Icon(Icons.logout_rounded)),
        ])),
        const SizedBox(height: 12),
        _panel(t('profile'), Icons.manage_accounts_outlined, [
          TextField(controller: _name, decoration: InputDecoration(labelText: t('fullName'))),
          const SizedBox(height: 9),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('phone'))),
          const SizedBox(height: 9),
          Align(alignment: AlignmentDirectional.centerEnd, child: FilledButton.tonal(onPressed: _busy ? null : _saveProfile, child: Text(t('saveProfile')))),
        ]),
        const SizedBox(height: 12),
        _panel(t('myRequests'), Icons.request_quote_outlined, _requests.map((r) => _record(
          r['reference_code']?.toString() ?? t('request'),
          '${r['description'] ?? ''}\n${_date(r['created_at'])}', r['status'],
        )).toList()),
        const SizedBox(height: 12),
        _panel(t('myQuotes'), Icons.receipt_long_outlined, _quotes.map((quote) {
          Map<String, dynamic>? version;
          for (final item in _versions) {
            if (item['quote_id']?.toString() == quote['id']?.toString() &&
                item['version_number'].toString() == quote['current_version'].toString()) {
              version = item; break;
            }
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _record(quote['quote_number']?.toString() ?? t('quote'),
              version == null ? '' : _amount(version['total_amount'], version['currency_code']),
              quote['status'], trailing: version == null ? null : '${t('validUntil')}: ${_date(version['valid_until'])}'),
            if (quote['status'] == 'sent' && version?['status'] == 'sent' && quote['customer_user_id']?.toString() == user.id)
              Wrap(spacing: 4, runSpacing: 4, children: [
                TextButton.icon(onPressed: _busy ? null : () => _answerQuote(quote, 'accepted'), icon: const Icon(Icons.check_circle_outline, size: 16), label: Text(t('acceptQuote'))),
                TextButton.icon(onPressed: _busy ? null : () => _answerQuote(quote, 'revision_requested'), icon: const Icon(Icons.edit_note, size: 16), label: Text(t('requestRevision'))),
                TextButton.icon(onPressed: _busy ? null : () => _answerQuote(quote, 'rejected'), icon: const Icon(Icons.cancel_outlined, size: 16), label: Text(t('rejectQuote'))),
              ]),
          ]);
        }).toList()),
        const SizedBox(height: 12),
        _panel(t('myProjects'), Icons.work_outline_rounded, _projects.map((project) {
          final id = project['id']?.toString();
          final projectTasks = _tasks.where((task) => task['project_id']?.toString() == id).toList();
          final progress = (double.tryParse(project['progress_percent']?.toString() ?? '') ?? 0).clamp(0, 100);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _record(project['name']?.toString() ?? project['project_code']?.toString() ?? t('project'),
              '${project['description'] ?? ''}\n${t('targetDate')}: ${_date(project['target_end_date'])}',
              project['status'], trailing: '${progress.toStringAsFixed(0)}%'),
            ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: progress / 100, minHeight: 7)),
            ...projectTasks.map((task) => Padding(
              padding: const EdgeInsetsDirectional.only(start: 10, top: 7),
              child: Row(children: [
                const Icon(Icons.task_alt_rounded, size: 15, color: Color(0xFF43D5E8)),
                const SizedBox(width: 7),
                Expanded(child: Text(task['title']?.toString() ?? '', style: const TextStyle(fontSize: 11))),
                _StatusChip(value: _status(task['status'])),
              ]),
            )),
            const SizedBox(height: 10),
          ]);
        }).toList()),
        const SizedBox(height: 12),
        _panel(t('myInvoices'), Icons.receipt_outlined, _invoices.map((r) => _record(
          r['invoice_number']?.toString() ?? t('invoice'),
          '${t('dueDate')}: ${_date(r['due_date'])}\n${t('total')}: ${_amount(r['total_amount'], r['currency_code'])}\n${t('paid')}: ${_amount(r['amount_paid'], r['currency_code'])}',
          r['status'], trailing: '${t('balance')}: ${_amount(r['balance_due'], r['currency_code'])}',
        )).toList()),
        const SizedBox(height: 12),
        _panel(t('myPayments'), Icons.payments_outlined, _payments.map((r) => _record(
          r['payment_number']?.toString() ?? t('payment'),
          '${_amount(r['amount'], r['currency_code'])}\n${_date(r['submitted_at'])}', r['status'],
        )).toList()),
        const SizedBox(height: 12),
        _panel(t('myTickets'), Icons.support_agent_rounded, _tickets.map((ticket) {
          final replies = _messages.where((m) => m['ticket_id']?.toString() == ticket['id']?.toString()).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _record(ticket['ticket_number']?.toString() ?? ticket['subject']?.toString() ?? t('ticket'),
              '${ticket['subject'] ?? ''}\n${_date(ticket['created_at'])}', ticket['status']),
            ...replies.map((m) => Container(
              margin: const EdgeInsets.only(bottom: 6), padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFF162941), borderRadius: BorderRadius.circular(12)),
              child: Text(m['body']?.toString() ?? '', style: const TextStyle(fontSize: 12, height: 1.5)),
            )),
            Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(
              onPressed: _busy ? null : () => _reply(ticket),
              icon: const Icon(Icons.reply_rounded, size: 17), label: Text(t('replyToTicket')))),
          ]);
        }).toList(), action: TextButton.icon(
          onPressed: _busy ? null : _createTicket,
          icon: const Icon(Icons.add_rounded, size: 17), label: Text(t('newTicket')))),
        const SizedBox(height: 12),
        _panel(t('notifications'), Icons.notifications_outlined, _notifications.map((r) {
          final read = r['read_at'] != null;
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(read ? Icons.notifications_none : Icons.notifications_active_outlined,
              color: read ? const Color(0xFF9FB0C4) : const Color(0xFF43D5E8)),
            title: Text(r['title']?.toString() ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            subtitle: Text(r['body']?.toString() ?? '', style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 11)),
            trailing: read ? null : IconButton(tooltip: t('markRead'),
              onPressed: () => _markRead(r['id'].toString()), icon: const Icon(Icons.done_rounded)),
          );
        }).toList()),
        const SizedBox(height: 12),
        _panel(t('notificationSettings'), Icons.tune_rounded, [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _inAppNotificationsEnabled,
            onChanged: _busy ? null : _setInAppNotifications,
            title: Text(t('inAppNotifications')),
            subtitle: Text(t('inAppNotificationsDescription'),
              style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 11)),
          ),
        ]),
        const SizedBox(height: 12),
        _panel(t('myDocuments'), Icons.folder_outlined, _documents.map((file) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.description_outlined, color: Color(0xFF43D5E8)),
          title: Text(file['original_file_name']?.toString() ?? t('document'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          subtitle: Text('${_date(file['created_at'])} · ${((int.tryParse(file['byte_size']?.toString() ?? '') ?? 0) / 1024).toStringAsFixed(0)} KB',
            style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 10)),
          trailing: IconButton(tooltip: t('download'), onPressed: () => _openDocument(file), icon: const Icon(Icons.download_outlined)),
        )).toList()),
        if (unread > 0) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('$unread ${t('unreadNotifications')}', textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF43D5E8), fontSize: 11))),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: _busy ? null : _signOut, icon: const Icon(Icons.logout_rounded), label: Text(t('logout'))),
      ]),
    );
  }

  Widget _loginView() => ListView(padding: const EdgeInsets.all(18), children: [
    _Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Icon(Icons.lock_person_outlined, size: 42, color: Color(0xFF43D5E8)),
      const SizedBox(height: 12),
      Text(t('customerPortal'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
      const SizedBox(height: 7),
      Text(t('customerPortalIntro'), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF9FB0C4), height: 1.6, fontSize: 12)),
      const SizedBox(height: 18),
      Form(key: _formKey, child: Column(children: [
        if (_register) ...[
          TextFormField(controller: _name, textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: t('fullName'), prefixIcon: const Icon(Icons.person_outline)),
            validator: (v) => _register && (v == null || v.trim().length < 2) ? t('fieldRequired') : null),
          const SizedBox(height: 12),
        ],
        TextFormField(controller: _email, keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next, decoration: InputDecoration(labelText: t('email'), prefixIcon: const Icon(Icons.email_outlined)),
          validator: (v) => v == null || !v.contains('@') ? t('invalidEmail') : null),
        const SizedBox(height: 12),
        TextFormField(controller: _password, obscureText: true,
          decoration: InputDecoration(labelText: t('password'), prefixIcon: const Icon(Icons.lock_outline)),
          validator: (v) => v == null || v.length < 8 ? t('passwordRequirements') : null),
      ])),
      if (_error != null) ...[const SizedBox(height: 10), _Banner(text: _error!, isError: true)],
      if (_notice != null) ...[const SizedBox(height: 10), _Banner(text: _notice!, isError: false)],
      const SizedBox(height: 14),
      FilledButton(onPressed: _busy ? null : _authenticate,
        child: Text(_busy ? t('pleaseWait') : _register ? t('createAccount') : t('signIn'))),
      if (!_register) TextButton(onPressed: _busy ? null : _resetPassword, child: Text(t('forgotPassword'))),
      TextButton(onPressed: _busy ? null : () => setState(() { _register = !_register; _error = null; _notice = null; }),
        child: Text(_register ? t('haveAccount') : t('noAccount'))),
    ])),
    const SizedBox(height: 10),
    Text(t('customerDataPrivacy'), textAlign: TextAlign.center,
      style: const TextStyle(color: Color(0xFF9FB0C4), fontSize: 11, height: 1.6)),
  ]);

  @override
  Widget build(BuildContext context) {
    if (!_isConfigured) {
      return Center(child: Padding(padding: const EdgeInsets.all(24),
        child: Text(t('accountUnavailable'), textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF9FB0C4)))));
    }
    return Column(children: [
      if (_error != null && _user != null) _Banner(text: _error!, isError: true),
      if (_notice != null && _user != null) _Banner(text: _notice!, isError: false),
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      Expanded(child: _user == null ? _loginView() : _signedInView()),
    ]);
  }

  bool get _isConfigured {
    try { Supabase.instance.client; return true; } catch (_) { return false; }
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFF101F32), borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .06))),
    child: child,
  );
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.value});
  final String value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: const Color(0xFF43D5E8).withValues(alpha: .10), borderRadius: BorderRadius.circular(24)),
    child: Text(value, style: const TextStyle(color: Color(0xFF43D5E8), fontSize: 10, fontWeight: FontWeight.w800)),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.isError});
  final String text;
  final bool isError;
  @override
  Widget build(BuildContext context) {
    final color = isError ? const Color(0xFFFF8A80) : const Color(0xFF43D5E8);
    return Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: color.withValues(alpha: .09), child: Text(text, style: TextStyle(color: color, fontSize: 12, height: 1.5)));
  }
}
