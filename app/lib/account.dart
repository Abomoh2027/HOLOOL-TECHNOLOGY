import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data.dart';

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
  dynamic _notificationChannel;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _subscribeToNotifications();
  }

  @override
  void didUpdateWidget(covariant _CustomerDashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.locale != widget.locale) _saveLocale();
  }

  @override
  void dispose() {
    try { _notificationChannel?.unsubscribe(); } catch (_) {}
    super.dispose();
  }

  Future<void> _saveLocale() async {
    try {
      await Supabase.instance.client.from('profiles')
          .update({'locale': widget.locale}).eq('id', widget.user.id);
    } catch (_) {}
  }

  void _subscribeToNotifications() {
    final client = Supabase.instance.client;
    try {
      _notificationChannel = client
          .channel('customer-notifications-${widget.user.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'notifications',
            callback: (payload) {
              final record = payload.newRecord;
              if (mounted &&
                  record['user_id']?.toString() == widget.user.id &&
                  record['channel']?.toString() == 'in_app') {
                _refresh();
              }
            },
          )
          .subscribe();
    } catch (_) {}
  }

  bool get _ar => widget.locale == 'ar';
  String t(String key) => tr(widget.locale, key);

  Future<Map<String, dynamic>> _load() async {
    final client = Supabase.instance.client;
    final userId = widget.user.id;
    final results = await Future.wait<dynamic>([
      client.from('profiles')
          .select('display_name, phone, avatar_path, locale')
          .eq('id', userId).maybeSingle(),
      client.from('v_projects')
          .select('id, code, name_ar, name_en, status, progress, due_at, milestones, updates')
          .order('updated_at', ascending: false).limit(30),
      client.from('quotes')
          .select('id, quote_number, status, current_version, customer_user_id, organization_id, sent_at, accepted_at, rejected_at, created_at')
          .order('created_at', ascending: false).limit(30),
      client.from('invoices')
          .select('id, invoice_number, status, invoice_date, due_date, currency_code, total_amount, amount_paid, balance_due')
          .neq('status', 'draft').order('created_at', ascending: false).limit(30),
      client.from('v_tickets')
          .select('id, reference, subject, category, priority, status, created_at')
          .order('created_at', ascending: false).limit(30),
      client.from('notifications')
          .select('id, title, body, category, channel, created_at, read_at, action_url')
          .eq('user_id', userId).eq('channel', 'in_app')
          .order('created_at', ascending: false).limit(30),
      client.from('user_notification_preferences')
          .select('in_app_enabled, email_enabled, whatsapp_enabled, sms_enabled')
          .eq('user_id', userId).maybeSingle(),
      client.from('quote_requests')
          .select('id, reference_code, status, description, created_at, expected_timeline')
          .order('created_at', ascending: false).limit(30),
      client.from('payments')
          .select('id, payment_number, amount, currency_code, method, status, submitted_at')
          .order('submitted_at', ascending: false).limit(30),
      client.from('files_metadata')
          .select('id, bucket_id, object_name, original_file_name, mime_type, byte_size, created_at')
          .order('created_at', ascending: false).limit(40),
      client.from('organization_memberships')
          .select('organization_id')
          .eq('user_id', userId)
          .eq('status', 'active'),
    ]);
    final quotes = (results[2] as List).whereType<Map>().toList();
    final projects = (results[1] as List).whereType<Map>().toList();
    final tickets = (results[4] as List).whereType<Map>().toList();
    final quoteIds = quotes.map((row) => row['id']).whereType<String>().toList();
    final projectIds = projects.map((row) => row['id']).whereType<String>().toList();
    final ticketIds = tickets.map((row) => row['id']).whereType<String>().toList();
    final extras = await Future.wait<dynamic>([
      quoteIds.isEmpty
          ? Future.value(<dynamic>[])
          : client.from('quote_versions')
              .select('id, quote_id, version_number, status, currency_code, total_amount, valid_until, terms, customer_notes')
              .inFilter('quote_id', quoteIds)
              .order('version_number', ascending: false),
      projectIds.isEmpty
          ? Future.value(<dynamic>[])
          : client.from('tasks')
              .select('id, project_id, title, status, due_date')
              .inFilter('project_id', projectIds)
              .eq('is_customer_visible', true)
              .order('sort_order', ascending: true),
      ticketIds.isEmpty
          ? Future.value(<dynamic>[])
          : client.from('ticket_messages')
              .select('id, ticket_id, sender_user_id, body, created_at')
              .inFilter('ticket_id', ticketIds)
              .eq('is_internal', false)
              .order('created_at', ascending: true),
    ]);
    return {
      'profile': results[0],
      'projects': results[1] as List,
      'quotes': results[2] as List,
      'invoices': results[3] as List,
      'tickets': results[4] as List,
      'notifications': results[5] as List,
      'notificationPreferences': results[6] as Map<String, dynamic>?,
      'requests': results[7] as List,
      'payments': results[8] as List,
      'documents': results[9] as List,
      'organizationIds': (results[10] as List)
          .whereType<Map>()
          .map((row) => row['organization_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet(),
      'quoteVersions': extras[0] as List,
      'tasks': extras[1] as List,
      'ticketMessages': extras[2] as List,
    };
  }

  Future<void> _refresh() async {
    setState(() => _data = _load());
    try { await _data; } catch (_) { /* FutureBuilder renders the error state. */ }
  }

  String _status(String value) {
    const ar = {
      'new': 'جديد', 'under_review': 'قيد المراجعة',
      'in_progress': 'قيد التنفيذ', 'completed': 'مكتمل',
      'on_hold': 'معلق', 'sent': 'مرسل', 'accepted': 'مقبول',
      'rejected': 'مرفوض', 'revision_requested': 'مطلوب تعديل',
      'paid': 'مدفوع', 'partially_paid': 'مدفوع جزئيًا',
      'overdue': 'متأخر', 'open': 'مفتوح', 'resolved': 'تم الحل',
      'closed': 'مغلق', 'pending': 'قيد الانتظار',
      'waiting_customer': 'بانتظار العميل', 'cancelled': 'ملغي',
      'expired': 'منتهي الصلاحية', 'blocked': 'متعثر',
    };
    const en = {
      'new': 'New', 'under_review': 'Under review',
      'in_progress': 'In progress', 'completed': 'Completed',
      'on_hold': 'On hold', 'sent': 'Sent', 'accepted': 'Accepted',
      'rejected': 'Rejected', 'revision_requested': 'Revision requested',
      'paid': 'Paid', 'partially_paid': 'Partially paid',
      'overdue': 'Overdue', 'open': 'Open', 'resolved': 'Resolved',
      'closed': 'Closed', 'pending': 'Pending',
      'waiting_customer': 'Waiting for customer', 'cancelled': 'Cancelled',
      'expired': 'Expired', 'blocked': 'Blocked',
    };
    return (_ar ? ar[value] : en[value]) ?? value.replaceAll('_', ' ');
  }

  Widget _section(String title, IconData icon, List rows, Widget Function(Map row) tile, {Widget? action}) {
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
              ?action,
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

  Future<void> _markNotificationRead(String id) async {
    try {
      await Supabase.instance.client.rpc('mark_notification_read',
          params: {'p_notification_id': id});
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountNotificationError'))),
        );
      }
    }
  }

  Future<void> _respondToQuote(Map<String, dynamic> quote,
      Map<String, dynamic> version, String decision,
      Set<String> activeOrganizationIds) async {
    if (!canCustomerRespondToQuote(
      userId: widget.user.id,
      customerUserId: quote['customer_user_id']?.toString(),
      organizationId: quote['organization_id']?.toString(),
      activeOrganizationIds: activeOrganizationIds,
    )) {
      return;
    }
    final controller = TextEditingController();
    final comment = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(decision == 'accepted'
            ? t('accountAcceptQuote')
            : decision == 'rejected'
                ? t('accountRejectQuote')
                : t('accountRequestRevision')),
        content: TextField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(labelText: t('accountOptionalComment')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('accountCancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(t('accountSend')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (comment == null) return;
    try {
      await Supabase.instance.client.from('quote_responses').insert({
        'quote_id': quote['id'],
        'quote_version_id': version['id'],
        'customer_user_id': widget.user.id,
        'decision': decision,
        'comment': comment.isEmpty ? null : comment,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountQuoteResponseSent'))),
        );
      }
      await _refresh();
    } on PostgrestException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.code == '23505'
              ? t('accountQuoteAlreadyAnswered')
              : t('accountQuoteResponseError'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountQuoteResponseError'))),
        );
      }
    }
  }

  Future<void> _createTicket() async {
    final subject = TextEditingController();
    final description = TextEditingController();
    final submit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('accountNewTicket')),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: subject,
              maxLength: 200,
              decoration: InputDecoration(labelText: t('accountTicketSubject')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: description,
              minLines: 3,
              maxLines: 6,
              maxLength: 8000,
              decoration: InputDecoration(labelText: t('accountTicketDescription')),
            ),
          ]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t('accountCancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t('accountSend')),
          ),
        ],
      ),
    );
    if (submit != true) {
      subject.dispose();
      description.dispose();
      return;
    }
    if (subject.text.trim().length < 3 || description.text.trim().length < 10) {
      subject.dispose();
      description.dispose();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountTicketValidation'))),
        );
      }
      return;
    }
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'create-support-ticket',
        body: {
          'subject': subject.text.trim(),
          'description': description.text.trim(),
          'source': 'android',
        },
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError('Ticket creation failed');
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountTicketCreated'))),
        );
      }
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountTicketCreateError'))),
        );
      }
    } finally {
      subject.dispose();
      description.dispose();
    }
  }

  Future<void> _replyToTicket(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    final body = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('accountReplyToTicket')),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 6,
          maxLength: 8000,
          decoration: InputDecoration(labelText: t('accountMessage')),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t('accountCancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(t('accountSend')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (body == null || body.trim().isEmpty) return;
    try {
      await Supabase.instance.client.from('ticket_messages').insert({
        'ticket_id': ticket['id'],
        'sender_user_id': widget.user.id,
        'body': body.trim(),
        'is_internal': false,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountTicketReplySent'))),
        );
      }
      await _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountTicketReplyError'))),
        );
      }
    }
  }

  Future<void> _uploadTicketAttachment(Map<String, dynamic> ticket) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'txt'],
      );
      if (file == null) return;
      final fileLength = file.lengthSync() ?? await file.length() ?? 0;
      if (fileLength <= 0 || fileLength > 15 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('accountAttachmentSizeError'))),
          );
        }
        return;
      }
      final extension = (file.extension ?? '').toLowerCase();
      const mimeTypes = {
        'pdf': 'application/pdf',
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
        'txt': 'text/plain',
      };
      final mimeType = mimeTypes[extension];
      if (mimeType == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('accountAttachmentTypeError'))),
          );
        }
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.lengthInBytes > 15 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('accountAttachmentSizeError'))),
          );
        }
        return;
      }

      final client = Supabase.instance.client;
      final bucket = 'support-attachments';
      final ticketId = ticket['id'].toString();
      final requestId = createClientSubmissionId();
      final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final objectName = '${widget.user.id}/$ticketId/$requestId-$safeName';

      setState(() => _busy = true);
      var metadataCreated = false;
      try {
        await client.from('files_metadata').insert({
          'bucket_id': bucket,
          'object_name': objectName,
          'original_file_name': file.name,
          'mime_type': mimeType,
          'byte_size': bytes.lengthInBytes,
          'uploaded_by': widget.user.id,
          'owner_user_id': widget.user.id,
          'resource_type': 'support_ticket',
          'resource_id': ticketId,
          'metadata': {'source': 'android', 'attachment_kind': 'support'},
        });
        metadataCreated = true;
        await client.storage.from(bucket).uploadBinary(
          objectName,
          bytes,
          fileOptions: FileOptions(
            contentType: mimeType,
            upsert: false,
          ),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('accountAttachmentUploaded'))),
          );
        }
        await _refresh();
      } catch (_) {
        if (metadataCreated) {
          try {
            await client.storage.from(bucket).remove([objectName]);
            await client.from('files_metadata')
                .delete()
                .eq('bucket_id', bucket)
                .eq('object_name', objectName)
                .eq('uploaded_by', widget.user.id);
          } catch (cleanupError) {
            debugPrint('Attachment metadata cleanup failed: $cleanupError');
          }
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(t('accountAttachmentUploadError'))),
          );
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    } catch (error) {
      debugPrint('Support attachment picker failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountAttachmentUploadError'))),
        );
      }
    }
  }

  Future<void> _openDocument(Map<String, dynamic> file) async {
    try {
      final url = await Supabase.instance.client.storage
          .from(file['bucket_id'].toString())
          .createSignedUrl(file['object_name'].toString(), 600);
      final opened = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountDocumentError'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('accountDocumentError'))),
        );
      }
    }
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
        final quoteRequests = data['requests'] as List;
        final quoteVersions = data['quoteVersions'] as List;
        final activeOrganizationIds =
            (data['organizationIds'] as Set<String>?) ?? <String>{};
        final projectTasks = data['tasks'] as List;
        final payments = data['payments'] as List;
        final invoices = data['invoices'] as List;
        final tickets = data['tickets'] as List;
        final ticketMessages = data['ticketMessages'] as List;
        final notifications = data['notifications'] as List;
        final documents = data['documents'] as List;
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
              _section(t('accountRequests'), Icons.request_quote_outlined, quoteRequests, (row) =>
                _simpleTile(row['reference_code']?.toString() ?? '',
                  row['description']?.toString() ?? '', row['status']?.toString() ?? 'new')),
              _section(t('accountProjects'), Icons.work_outline_rounded, projects, (row) {
                final id = row['id']?.toString();
                final tasks = projectTasks.where((task) => task['project_id']?.toString() == id).toList();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _simpleTile(_ar ? (row['name_ar'] ?? row['code']).toString() : (row['name_en'] ?? row['code']).toString(),
                    '${t('accountProgress')}: ${row['progress'] ?? 0}% · ${t('accountDue')}: ${row['due_at'] ?? '—'}',
                    row['status']?.toString() ?? 'new'),
                  ...tasks.map((task) => ListTile(
                    dense: true,
                    contentPadding: const EdgeInsetsDirectional.only(start: 12),
                    leading: const Icon(Icons.task_alt_rounded, size: 17),
                    title: Text(task['title']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
                    trailing: Text(_status(task['status']?.toString() ?? 'new'),
                      style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant)),
                  )),
                ]);
              }),
              _section(t('accountQuotes'), Icons.request_quote_outlined, quotes, (row) {
                Map<String, dynamic>? current;
                for (final version in quoteVersions) {
                  if (version['quote_id']?.toString() == row['id']?.toString() &&
                      version['version_number']?.toString() == row['current_version']?.toString()) {
                    current = Map<String, dynamic>.from(version as Map);
                    break;
                  }
                }
                final total = current == null ? '' :
                    '${current['currency_code'] ?? ''} ${current['total_amount'] ?? 0} · ${t('accountValidUntil')}: ${current['valid_until'] ?? '—'}';
                final canRespond = current != null &&
                    canCustomerRespondToQuote(
                      userId: widget.user.id,
                      customerUserId: row['customer_user_id']?.toString(),
                      organizationId: row['organization_id']?.toString(),
                      activeOrganizationIds: activeOrganizationIds,
                    ) &&
                    row['status'] == 'sent' && current['status'] == 'sent';
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _simpleTile(row['quote_number']?.toString() ?? '',
                    '${t('accountVersion')}: ${row['current_version'] ?? 1} · $total',
                    row['status']?.toString() ?? 'pending'),
                  if (canRespond)
                    Wrap(spacing: 4, runSpacing: 4, children: [
                      TextButton.icon(
                        onPressed: () => _respondToQuote(Map<String, dynamic>.from(row), current!, 'accepted', activeOrganizationIds),
                        icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                        label: Text(t('accountAcceptQuote')),
                      ),
                      TextButton.icon(
                        onPressed: () => _respondToQuote(Map<String, dynamic>.from(row), current!, 'revision_requested', activeOrganizationIds),
                        icon: const Icon(Icons.edit_note_rounded, size: 16),
                        label: Text(t('accountRequestRevision')),
                      ),
                      TextButton.icon(
                        onPressed: () => _respondToQuote(Map<String, dynamic>.from(row), current!, 'rejected', activeOrganizationIds),
                        icon: const Icon(Icons.cancel_outlined, size: 16),
                        label: Text(t('accountRejectQuote')),
                      ),
                    ]),
                ]);
              }),
              _section(t('accountInvoices'), Icons.receipt_long_outlined, invoices, (row) =>
                _simpleTile(row['invoice_number']?.toString() ?? '',
                  '${row['currency_code'] ?? ''} ${row['total_amount'] ?? 0} · ${t('accountBalance')}: ${row['balance_due'] ?? 0}',
                  row['status']?.toString() ?? 'pending')),
              _section(t('accountPayments'), Icons.payments_outlined, payments, (row) =>
                _simpleTile(row['payment_number']?.toString() ?? '',
                  '${row['currency_code'] ?? ''} ${row['amount'] ?? 0} · ${row['submitted_at'] ?? ''}',
                  row['status']?.toString() ?? 'pending')),
              _section(t('accountTickets'), Icons.support_agent_rounded, tickets, (row) {
                final messages = ticketMessages.where((message) =>
                    message['ticket_id']?.toString() == row['id']?.toString()).toList();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _simpleTile(row['reference']?.toString() ?? row['subject']?.toString() ?? '',
                    row['subject']?.toString() ?? '', row['status']?.toString() ?? 'open'),
                  ...messages.map((message) => Padding(
                    padding: const EdgeInsetsDirectional.only(start: 12, bottom: 6),
                    child: Text(message['body']?.toString() ?? '',
                      style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
                  )),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: _busy ? null : () => _uploadTicketAttachment(Map<String, dynamic>.from(row)),
                        icon: const Icon(Icons.attach_file_rounded, size: 16),
                        label: Text(t('accountAttachFile')),
                      ),
                      TextButton.icon(
                        onPressed: _busy ? null : () => _replyToTicket(Map<String, dynamic>.from(row)),
                        icon: const Icon(Icons.reply_rounded, size: 16),
                        label: Text(t('accountReplyToTicket')),
                      ),
                    ],
                  ),
                ]);
              }, action: IconButton(
                tooltip: t('accountNewTicket'),
                onPressed: _createTicket,
                icon: const Icon(Icons.add_circle_outline_rounded),
              )),
              _section(t('accountNotifications'), Icons.notifications_none_rounded, notifications, (row) =>
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(row['title']?.toString() ?? ''),
                  subtitle: Text(row['body']?.toString() ?? ''),
                  trailing: row['read_at'] == null
                      ? IconButton(
                          tooltip: t('accountMarkRead'),
                          onPressed: () => _markNotificationRead(row['id'].toString()),
                          icon: const Icon(Icons.done_rounded),
                        )
                      : const Icon(Icons.done_all_rounded, size: 17),
                )),
              _section(t('accountDocuments'), Icons.folder_outlined, documents, (row) =>
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(row['original_file_name']?.toString() ?? ''),
                  subtitle: Text('${row['created_at'] ?? ''} · ${((int.tryParse(row['byte_size']?.toString() ?? '') ?? 0) / 1024).toStringAsFixed(0)} KB'),
                  trailing: IconButton(
                    tooltip: t('accountDownload'),
                    onPressed: () => _openDocument(Map<String, dynamic>.from(row)),
                    icon: const Icon(Icons.download_outlined),
                  ),
                )),
              _notificationSettings(data['notificationPreferences'] as Map<String, dynamic>?),
            ],
          ),
        );
      },
    );
  }
}
