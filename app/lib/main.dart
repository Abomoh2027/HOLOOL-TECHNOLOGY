import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data.dart';
import 'strings.dart';
import 'account_page.dart';
import 'package:url_launcher/url_launcher.dart';

const _background = Color(0xFF07111F);
const _surface = Color(0xFF101F32);
const _surfaceAlt = Color(0xFF162941);
const _accent = Color(0xFF43D5E8);
const _accentWarm = Color(0xFFFFC875);
const _muted = Color(0xFF9FB0C4);
const _text = Color(0xFFF4F7FB);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
      );
    } catch (error) {
      // The app remains usable for cached browsing when remote startup fails.
      debugPrint('Supabase initialization failed: $error');
    }
  }
  runApp(HoloolApp(preferences: SharedPreferencesAsync()));
}

class HoloolApp extends StatefulWidget {
  const HoloolApp({super.key, required this.preferences});
  final SharedPreferencesAsync preferences;

  @override
  State<HoloolApp> createState() => _HoloolAppState();
}

class _HoloolAppState extends State<HoloolApp> {
  late final HoloolRepository _repository =
      HoloolRepository(preferences: widget.preferences);
  String _locale = 'ar';
  int _tab = 0;
  bool _loading = true;
  bool _loadFailed = false;
  AppContent _content = const AppContent();
  String? _preselectedService;

  bool get _isArabic => _locale == 'ar';

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final savedLocale = await widget.preferences.getString('holool.locale');
    if (!mounted) return;
    setState(() {
      _locale = savedLocale == 'en' ? 'en' : 'ar';
    });
    await _refresh();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    try {
      final loaded = await _repository.loadContent(_locale);
      if (!mounted) return;
      setState(() {
        _content = loaded;
        _loadFailed = false;
        _loading = false;
      });
    } catch (error) {
      debugPrint('Public content could not be loaded: $error');
      if (!mounted) return;
      setState(() {
        _loadFailed = true;
        _loading = false;
      });
    }
  }

  Future<void> _toggleLocale() async {
    final nextLocale = _isArabic ? 'en' : 'ar';
    setState(() {
      _locale = nextLocale;
      _loading = true;
      _loadFailed = false;
    });
    await widget.preferences.setString('holool.locale', nextLocale);
    await _refresh();
  }

  void _openRequest({String? serviceId}) {
    setState(() {
      _preselectedService = serviceId;
      _tab = 3;
    });
  }

  String _t(String key) => tr(_locale, key);

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _accent,
      brightness: Brightness.dark,
      surface: _surface,
    ).copyWith(
      primary: _accent,
      secondary: _accentWarm,
      surface: _surface,
      onSurface: _text,
    );
    final theme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: _background,
      appBarTheme: const AppBarTheme(
        backgroundColor: _background,
        foregroundColor: _text,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _surfaceAlt,
        labelStyle: const TextStyle(color: _muted),
        hintStyle: const TextStyle(color: _muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: .08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: .08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _accent, width: 1.4),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: _t('brand'),
      theme: theme,
      builder: (context, child) => Directionality(
        textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        appBar: AppBar(
          titleSpacing: 18,
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_accent, Color(0xFF3688B9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.hub_rounded, color: _background, size: 23),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  _t('brand'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: _toggleLocale,
              icon: const Icon(Icons.translate_rounded, size: 19),
              label: Text(_isArabic ? 'EN' : 'عربي'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(
          children: [
            if (!AppConfig.isConfigured)
              _NoticeBanner(
                icon: Icons.settings_suggest_rounded,
                text: _t('setupBody'),
                warning: true,
              )
            else if (_content.fromCache || _loadFailed)
              _NoticeBanner(
                icon: Icons.cloud_off_rounded,
                text: _t('offlineHint'),
                warning: false,
              ),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  _HomePage(
                    locale: _locale,
                    content: _content,
                    loading: _loading,
                    onRefresh: _refresh,
                    onOpenRequest: _openRequest,
                    onOpenTab: (tab) => setState(() => _tab = tab),
                  ),
                  _ServicesPage(
                    locale: _locale,
                    content: _content,
                    onRequest: _openRequest,
                  ),
                  _ProjectsPage(locale: _locale, content: _content),
                  _QuotePage(
                    key: ValueKey('quote-$_locale-$_preselectedService'),
                    locale: _locale,
                    repository: _repository,
                    services: _content.services,
                    selectedServiceId: _preselectedService,
                  ),
                  _ContactPage(locale: _locale, repository: _repository, content: _content),
                  AccountPage(locale: _locale),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (value) => setState(() {
            _tab = value;
            if (value != 3) _preselectedService = null;
          }),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded), label: _t('home')),
            NavigationDestination(icon: const Icon(Icons.grid_view_outlined), selectedIcon: const Icon(Icons.grid_view_rounded), label: _t('services')),
            NavigationDestination(icon: const Icon(Icons.work_outline_rounded), selectedIcon: const Icon(Icons.work_rounded), label: _t('projects')),
            NavigationDestination(icon: const Icon(Icons.request_quote_outlined), selectedIcon: const Icon(Icons.request_quote_rounded), label: _t('requestQuote')),
            NavigationDestination(icon: const Icon(Icons.mail_outline_rounded), selectedIcon: const Icon(Icons.mail_rounded), label: _t('contact')),
            NavigationDestination(icon: const Icon(Icons.person_outline_rounded), selectedIcon: const Icon(Icons.person_rounded), label: _t('account')),
          ],
        ),
      ),
    );
  }
}

class _HomePage extends StatelessWidget {
  const _HomePage({
    required this.locale,
    required this.content,
    required this.loading,
    required this.onRefresh,
    required this.onOpenRequest,
    required this.onOpenTab,
  });

  final String locale;
  final AppContent content;
  final bool loading;
  final Future<void> Function() onRefresh;
  final void Function({String? serviceId}) onOpenRequest;
  final ValueChanged<int> onOpenTab;

  bool get _ar => locale == 'ar';
  String t(String key) => tr(locale, key);

  @override
  Widget build(BuildContext context) {
    final company = content.company;
    final title = _companyText(company, _ar ? 'name_ar' : 'name_en', t('brand'));
    final about = _companyText(company, _ar ? 'about_ar' : 'about_en', t('heroBody'));
    final tagline = _companyText(company, _ar ? 'tagline_ar' : 'tagline_en', t('heroTitle'));
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
        children: [
          _HeroCard(
            eyebrow: title,
            title: tagline,
            body: about,
            primaryLabel: t('requestQuote'),
            secondaryLabel: t('exploreServices'),
            onPrimary: () => onOpenRequest(),
            onSecondary: () => onOpenTab(1),
          ),
          const SizedBox(height: 25),
          Row(
            children: [
              Expanded(child: _MetricCard(value: '${content.services.length}', label: t('servicesCount'), icon: Icons.widgets_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _MetricCard(value: '${content.projects.length}', label: t('projectsCount'), icon: Icons.auto_awesome_mosaic_rounded)),
            ],
          ),
          const SizedBox(height: 27),
          _SectionHeading(title: t('featuredServices'), actionLabel: t('readMore'), onAction: () => onOpenTab(1)),
          const SizedBox(height: 12),
          if (loading && content.services.isEmpty)
            const _LoadingPanel()
          else if (content.services.isEmpty)
            _EmptyPanel(text: t('noServices'))
          else
            ...content.services.take(3).map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ServiceTile(item: item, locale: locale, onRequest: () => onOpenRequest(serviceId: item.id)),
                )),
          const SizedBox(height: 18),
          _SectionHeading(title: t('recentProjects'), actionLabel: t('readMore'), onAction: () => onOpenTab(2)),
          const SizedBox(height: 12),
          if (content.projects.isEmpty)
            _EmptyPanel(text: t('noProjects'))
          else
            ...content.projects.take(2).map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ProjectTile(item: item, locale: locale),
                )),
          const SizedBox(height: 18),
          _SectionHeading(title: t('about'), actionLabel: null, onAction: null),
          const SizedBox(height: 12),
          _GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(about, style: const TextStyle(color: _muted, height: 1.8)),
                const SizedBox(height: 16),
                _CompanyLine(icon: Icons.location_on_outlined, label: t('addressLabel'), value: _companyText(company, _ar ? 'address_ar' : 'address_en', 'اليمن - صنعاء')),
                _CompanyLine(icon: Icons.alternate_email_rounded, label: t('emailLabel'), value: _companyText(company, 'email', '')),
                _CompanyLine(icon: Icons.phone_outlined, label: t('phoneLabel'), value: _companyPhones(company)),
              ],
            ),
          ),
          const SizedBox(height: 25),
          _SectionHeading(title: t('articles'), actionLabel: null, onAction: null),
          const SizedBox(height: 12),
          if (content.articles.isEmpty)
            _EmptyPanel(text: t('noArticles'))
          else
            ...content.articles.take(3).map((item) => _ExpandableContentTile(item: item)),
          const SizedBox(height: 18),
          _SectionHeading(title: t('faqs'), actionLabel: null, onAction: null),
          const SizedBox(height: 12),
          if (content.faqs.isEmpty)
            _EmptyPanel(text: t('noFaqs'))
          else
            ...content.faqs.map((item) => _ExpandableContentTile(item: item, isFaq: true)),
          const SizedBox(height: 24),
          Center(child: Text(t('allRights'), style: const TextStyle(color: _muted, fontSize: 12))),
        ],
      ),
    );
  }
}

class _ServicesPage extends StatefulWidget {
  const _ServicesPage({required this.locale, required this.content, required this.onRequest});
  final String locale;
  final AppContent content;
  final void Function({String? serviceId}) onRequest;

  @override
  State<_ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<_ServicesPage> {
  final _search = TextEditingController();
  String? _selectedCategoryId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Map<String, String> _categoryLabels() {
    final categories = <String, String>{};
    for (final item in widget.content.services) {
      final categoryId = item.extra['category_id']?.toString() ?? '';
      if (categoryId.isEmpty || categories.containsKey(categoryId)) continue;
      final rawCategory = item.extra['service_categories'];
      final category = rawCategory is Map
          ? Map<String, dynamic>.from(rawCategory)
          : rawCategory is List && rawCategory.isNotEmpty && rawCategory.first is Map
              ? Map<String, dynamic>.from(rawCategory.first as Map)
              : <String, dynamic>{};
      final rawTranslations = category['service_category_translations'];
      final translations = rawTranslations is List
          ? rawTranslations.whereType<Map>().toList()
          : rawTranslations is Map
              ? [rawTranslations]
              : const [];
      var label = (category['slug'] ?? '').toString();
      for (final row in translations) {
        if (row['locale']?.toString() == widget.locale &&
            row['name']?.toString().trim().isNotEmpty == true) {
          label = row['name'].toString();
          break;
        }
      }
      if (label.isNotEmpty) categories[categoryId] = label;
    }
    return categories;
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final categories = _categoryLabels();
    final services = widget.content.services.where((item) {
      final categoryId = item.extra['category_id']?.toString();
      final matchesCategory = _selectedCategoryId == null ||
          categoryId == _selectedCategoryId;
      if (!matchesCategory) return false;
      if (query.isEmpty) return true;
      return item.title.toLowerCase().contains(query) ||
          item.description.toLowerCase().contains(query);
    }).toList(growable: false);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: tr(widget.locale, 'searchServices'),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: tr(widget.locale, 'clear'),
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
            children: [
              _PageIntro(title: tr(widget.locale, 'services'), subtitle: tr(widget.locale, 'heroBody')),
              if (categories.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    ChoiceChip(
                      label: Text(tr(widget.locale, 'allCategories')),
                      selected: _selectedCategoryId == null,
                      onSelected: (_) => setState(() => _selectedCategoryId = null),
                    ),
                    ...categories.entries.map((entry) => ChoiceChip(
                      label: Text(entry.value),
                      selected: _selectedCategoryId == entry.key,
                      onSelected: (_) => setState(() {
                        _selectedCategoryId = _selectedCategoryId == entry.key ? null : entry.key;
                      }),
                    )),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              if (services.isEmpty)
                _EmptyPanel(text: query.isEmpty && _selectedCategoryId == null
                    ? tr(widget.locale, 'noServices')
                    : tr(widget.locale, 'noSearchResults'))
              else
                ...services.map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: 11),
                      child: _ServiceTile(
                        item: item,
                        locale: widget.locale,
                        onRequest: () => widget.onRequest(serviceId: item.id),
                      ),
                    )),
              const SizedBox(height: 8),
              Text(
                '${services.length} / ${widget.content.services.length}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProjectsPage extends StatelessWidget {
  const _ProjectsPage({required this.locale, required this.content});
  final String locale;
  final AppContent content;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _PageIntro(title: tr(locale, 'projects'), subtitle: tr(locale, 'recentProjects')),
          const SizedBox(height: 16),
          if (content.projects.isEmpty)
            _EmptyPanel(text: tr(locale, 'noProjects'))
          else
            ...content.projects.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 11),
                  child: _ProjectTile(item: item, locale: locale, expanded: true),
                )),
          const SizedBox(height: 14),
          Text(
            tr(locale, 'demoNotice'),
            style: const TextStyle(color: _muted, fontSize: 12, height: 1.6),
          ),
        ],
      );
}

class _QuotePage extends StatelessWidget {
  const _QuotePage({
    super.key,
    required this.locale,
    required this.repository,
    required this.services,
    required this.selectedServiceId,
  });
  final String locale;
  final HoloolRepository repository;
  final List<ContentItem> services;
  final String? selectedServiceId;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _PageIntro(title: tr(locale, 'requestTitle'), subtitle: tr(locale, 'requestIntro')),
          const SizedBox(height: 16),
          _QuoteForm(
            locale: locale,
            repository: repository,
            services: services,
            selectedServiceId: selectedServiceId,
          ),
        ],
      );
}

class _ContactPage extends StatelessWidget {
  const _ContactPage({required this.locale, required this.repository, required this.content});
  final String locale;
  final HoloolRepository repository;
  final AppContent content;

  @override
  Widget build(BuildContext context) {
    final company = content.company;
    final ar = locale == 'ar';
    final phone = _companyPhones(company);
    final whatsapp = _companyText(company, 'whatsapp', '');
    final email = _companyText(company, 'email', '');
    final address = _companyText(company, ar ? 'address_ar' : 'address_en', ar ? 'اليمن - صنعاء' : 'Sana’a, Yemen');
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        _PageIntro(title: tr(locale, 'contactTitle'), subtitle: tr(locale, 'contactIntro')),
        const SizedBox(height: 16),
        _ContactQuickActions(phone: phone, whatsapp: whatsapp, email: email, address: address, locale: locale),
        const SizedBox(height: 12),
        _GlassPanel(
          child: Column(
            children: [
              _CompanyLine(icon: Icons.phone_outlined, label: tr(locale, 'phoneLabel'), value: phone),
              _CompanyLine(icon: Icons.chat_outlined, label: 'WhatsApp', value: whatsapp),
              _CompanyLine(icon: Icons.mail_outline_rounded, label: tr(locale, 'emailLabel'), value: email),
              _CompanyLine(icon: Icons.location_on_outlined, label: tr(locale, 'addressLabel'), value: address),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _ContactForm(locale: locale, repository: repository),
        const SizedBox(height: 20),
        Center(child: Text(tr(locale, 'allRights'), style: const TextStyle(color: _muted, fontSize: 12))),
      ],
    );
  }
}

class _QuoteForm extends StatefulWidget {
  const _QuoteForm({
    required this.locale,
    required this.repository,
    required this.services,
    required this.selectedServiceId,
  });
  final String locale;
  final HoloolRepository repository;
  final List<ContentItem> services;
  final String? selectedServiceId;

  @override
  State<_QuoteForm> createState() => _QuoteFormState();
}

class _QuoteFormState extends State<_QuoteForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _organization = TextEditingController();
  final _phone = TextEditingController();
  final _whatsapp = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  final _sector = TextEditingController();
  final _timeline = TextEditingController();
  final _description = TextEditingController();
  String _preferred = 'phone';
  String? _serviceId;
  String _submissionId = createClientSubmissionId();
  bool _busy = false;

  bool get _ar => widget.locale == 'ar';
  String t(String key) => tr(widget.locale, key);

  @override
  void initState() {
    super.initState();
    _serviceId = widget.selectedServiceId;
    _city.text = _ar ? 'صنعاء' : 'Sana’a';
  }

  @override
  void dispose() {
    for (final controller in [_name, _organization, _phone, _whatsapp, _email, _city, _sector, _timeline, _description]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) => (value == null || value.trim().length < 2) ? t('required') : null;
  String? _emailValidator(String? value) {
    final input = value?.trim() ?? '';
    if (_preferred == 'email' && input.isEmpty) return t('emailRequired');
    if (input.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(input)) return t('invalidEmail');
    return null;
  }

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final result = await widget.repository.submitQuote(
        clientSubmissionId: _submissionId,
        requesterName: _name.text,
        phone: _phone.text,
        organizationName: _organization.text,
        whatsapp: _whatsapp.text,
        email: _email.text,
        city: _city.text,
        sector: _sector.text,
        expectedTimeline: _timeline.text,
        serviceId: _serviceId,
        description: _description.text,
        preferredContactMethod: _preferred,
      );
      if (!mounted) return;
      _showSuccess(context, t('requestSent'), result.reference, t);
      _key.currentState!.reset();
      for (final controller in [_name, _organization, _phone, _whatsapp, _email, _sector, _timeline, _description]) {
        controller.clear();
      }
      _serviceId = null;
      _submissionId = createClientSubmissionId();
      _preferred = 'phone';
      setState(() {});
    } catch (error) {
      debugPrint('Quote form submission failed: $error');
      if (mounted) _showError(context, t('genericError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _GlassPanel(
        child: Form(
          key: _key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Field(controller: _name, label: t('name'), validator: _required, icon: Icons.person_outline_rounded),
              _Field(controller: _organization, label: t('organization'), icon: Icons.business_outlined),
              _Field(controller: _phone, label: t('phone'), validator: (value) => (value == null || value.trim().length < 5) ? t('invalidPhone') : null, icon: Icons.phone_outlined, keyboardType: TextInputType.phone, ltr: true),
              _Field(controller: _whatsapp, label: t('whatsapp'), validator: (v) => _preferred == 'whatsapp' && (v == null || v.trim().length < 5) ? t('invalidPhone') : null, icon: Icons.chat_outlined, keyboardType: TextInputType.phone, ltr: true),
              _Field(controller: _email, label: t('email'), validator: _emailValidator, icon: Icons.mail_outline_rounded, keyboardType: TextInputType.emailAddress, ltr: true),
              _Field(controller: _city, label: t('city'), icon: Icons.location_city_outlined),
              _Field(controller: _sector, label: t('sector'), icon: Icons.domain_outlined),
              _Field(controller: _timeline, label: t('timeline'), icon: Icons.schedule_outlined),
              const SizedBox(height: 5),
              DropdownButtonFormField<String?>(
                initialValue: _serviceId,
                isExpanded: true,
                decoration: InputDecoration(labelText: t('service'), prefixIcon: const Icon(Icons.widgets_outlined)),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(t('chooseService'))),
                  ...widget.services.map((item) => DropdownMenuItem<String?>(
                        value: item.id,
                        child: Text(item.title, overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: _busy ? null : (value) => setState(() => _serviceId = value),
              ),
              const SizedBox(height: 12),
              _PreferredContact(
                locale: widget.locale,
                value: _preferred,
                onChanged: (value) => setState(() => _preferred = value),
              ),
              _Field(
                controller: _description,
                label: t('description'),
                validator: (value) {
                  if (value == null || value.trim().length < 10) return t('descriptionTooShort');
                  if (value.trim().length > 10000) return t('messageTooLong');
                  return null;
                },
                icon: Icons.notes_rounded,
                minLines: 4,
                maxLines: 7,
              ),
              const SizedBox(height: 7),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
                label: Text(_busy ? t('sending') : t('send')),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15)),
              ),
              const SizedBox(height: 7),
              Text(t('formPrivacy'), style: const TextStyle(color: _muted, fontSize: 11, height: 1.5)),
            ],
          ),
        ),
      );
}

class _ContactForm extends StatefulWidget {
  const _ContactForm({required this.locale, required this.repository});
  final String locale;
  final HoloolRepository repository;

  @override
  State<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<_ContactForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _subject = TextEditingController();
  final _message = TextEditingController();
  String _preferred = 'phone';
  String _submissionId = createClientSubmissionId();
  bool _busy = false;

  String t(String key) => tr(widget.locale, key);

  @override
  void dispose() {
    for (final controller in [_name, _email, _phone, _subject, _message]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _emailValidator(String? value) {
    final input = value?.trim() ?? '';
    if (_preferred == 'email' && input.isEmpty) return t('emailRequired');
    if (input.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(input)) return t('invalidEmail');
    return null;
  }

  Future<void> _submit() async {
    if (!_key.currentState!.validate()) return;
    if (_email.text.trim().isEmpty && _phone.text.trim().isEmpty) {
      _showError(context, t('provideContact'));
      return;
    }
    if (_preferred != 'email' && _phone.text.trim().length < 5) {
      _showError(context, t('invalidPhone'));
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await widget.repository.submitContact(
        clientSubmissionId: _submissionId,
        senderName: _name.text,
        email: _email.text,
        phone: _phone.text,
        subject: _subject.text,
        message: _message.text,
        preferredContactMethod: _preferred,
      );
      if (!mounted) return;
      _showSuccess(context, t('messageSent'), result.reference, t);
      for (final controller in [_name, _email, _phone, _subject, _message]) {
        controller.clear();
      }
      _preferred = 'phone';
      _submissionId = createClientSubmissionId();
      _key.currentState!.reset();
      setState(() {});
    } catch (error) {
      debugPrint('Contact form submission failed: $error');
      if (mounted) _showError(context, t('genericError'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _GlassPanel(
        child: Form(
          key: _key,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Field(controller: _name, label: t('name'), validator: (v) => (v == null || v.trim().length < 2) ? t('required') : null, icon: Icons.person_outline_rounded),
              _Field(controller: _email, label: t('email'), validator: _emailValidator, keyboardType: TextInputType.emailAddress, icon: Icons.mail_outline_rounded, ltr: true),
              _Field(controller: _phone, label: t('phone'), keyboardType: TextInputType.phone, icon: Icons.phone_outlined, ltr: true),
              _Field(controller: _subject, label: t('subject'), validator: (v) => (v == null || v.trim().length < 2) ? t('required') : null, icon: Icons.subject_rounded),
              _PreferredContact(locale: widget.locale, value: _preferred, onChanged: (v) => setState(() => _preferred = v)),
              _Field(
                controller: _message,
                label: t('message'),
                validator: (v) => (v == null || v.trim().length < 5 || v.trim().length > 8000) ? t('messageValidation') : null,
                icon: Icons.chat_bubble_outline_rounded,
                minLines: 4,
                maxLines: 7,
              ),
              const SizedBox(height: 7),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
                label: Text(_busy ? t('sending') : t('send')),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15)),
              ),
            ],
          ),
        ),
      );
}

class _PreferredContact extends StatelessWidget {
  const _PreferredContact({required this.locale, required this.value, required this.onChanged});
  final String locale;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: value,
          decoration: InputDecoration(labelText: tr(locale, 'preferredContact'), prefixIcon: const Icon(Icons.forum_outlined)),
          items: [
            DropdownMenuItem(value: 'phone', child: Text(tr(locale, 'phoneMethod'))),
            DropdownMenuItem(value: 'whatsapp', child: Text(tr(locale, 'whatsappMethod'))),
            DropdownMenuItem(value: 'email', child: Text(tr(locale, 'emailMethod'))),
          ],
          onChanged: (next) { if (next != null) onChanged(next); },
        ),
      );
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.validator,
    this.icon,
    this.keyboardType,
    this.ltr = false,
    this.minLines = 1,
    this.maxLines = 1,
  });
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final IconData? icon;
  final TextInputType? keyboardType;
  final bool ltr;
  final int minLines;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: controller,
          validator: validator,
          keyboardType: keyboardType,
          textDirection: ltr ? TextDirection.ltr : null,
          minLines: minLines,
          maxLines: maxLines,
          maxLength: maxLines > 1 ? 10000 : null,
          decoration: InputDecoration(labelText: label, prefixIcon: icon == null ? null : Icon(icon), counterText: ''),
        ),
      );
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.onPrimary,
    required this.onSecondary,
  });
  final String eyebrow, title, body, primaryLabel, secondaryLabel;
  final VoidCallback onPrimary, onSecondary;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(23),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF14354C), Color(0xFF10253C), Color(0xFF101B2C)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: _accent.withValues(alpha: .22)),
          boxShadow: [BoxShadow(color: _accent.withValues(alpha: .06), blurRadius: 28, spreadRadius: 1)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(color: _accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(30)),
              child: Text(eyebrow, style: const TextStyle(color: _accent, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
            const SizedBox(height: 20),
            Text(title, style: const TextStyle(fontSize: 27, height: 1.38, fontWeight: FontWeight.w900, letterSpacing: -.5)),
            const SizedBox(height: 13),
            Text(body, style: const TextStyle(color: _muted, height: 1.8, fontSize: 14)),
            const SizedBox(height: 22),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                FilledButton(onPressed: onPrimary, child: Text(primaryLabel)),
                OutlinedButton(onPressed: onSecondary, child: Text(secondaryLabel)),
              ],
            ),
          ],
        ),
      );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.value, required this.label, required this.icon});
  final String value, label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => _GlassPanel(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: _accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)), child: Icon(icon, color: _accent, size: 20)),
            const SizedBox(width: 11),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)), Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted, fontSize: 11))])),
          ],
        ),
      );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.item, required this.locale, required this.onRequest});
  final ContentItem item;
  final String locale;
  final VoidCallback onRequest;

  Map<String, dynamic> get _translation {
    final raw = item.extra['service_translations'];
    final first = raw is List && raw.isNotEmpty ? raw.first : raw;
    return first is Map ? Map<String, dynamic>.from(first) : const {};
  }

  List<String> _strings(dynamic value) {
    if (value is List) {
      return value.map((entry) {
        if (entry is String) return entry;
        if (entry is Map) return '${entry['name'] ?? entry['title'] ?? entry['label'] ?? ''}';
        return '';
      }).where((entry) => entry.trim().isNotEmpty).toList();
    }
    return const [];
  }

  void _showDetails(BuildContext context) {
    final features = _strings(_translation['features']);
    final applications = _strings(_translation['applications']);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Text(item.description, style: const TextStyle(color: _muted, height: 1.7)),
              if (item.secondary.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(item.secondary, style: const TextStyle(height: 1.7)),
              ],
              if (features.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(tr(locale, 'features'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                ...features.map((value) => _DetailBullet(value: value)),
              ],
              if (applications.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(tr(locale, 'applications'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                ...applications.map((value) => _DetailBullet(value: value)),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onRequest();
                  },
                  icon: const Icon(Icons.request_quote_outlined),
                  label: Text(tr(locale, 'requestThisService')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => _GlassPanel(
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 43, height: 43, decoration: BoxDecoration(color: _accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.memory_rounded, color: _accent)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text(item.description, style: const TextStyle(color: _muted, height: 1.6, fontSize: 12)),
              const SizedBox(height: 7),
              Wrap(spacing: 2, children: [
                TextButton.icon(
                  onPressed: () => _showDetails(context),
                  icon: const Icon(Icons.info_outline_rounded, size: 16),
                  label: Text(tr(locale, 'details')),
                ),
                TextButton.icon(
                  onPressed: onRequest,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: Text(tr(locale, 'requestThisService')),
                ),
              ]),
            ])),
          ],
        ),
      );
}

class _DetailBullet extends StatelessWidget {
  const _DetailBullet({required this.value});
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.check_circle_outline_rounded, color: _accent, size: 17),
            const SizedBox(width: 9),
            Expanded(child: Text(value, style: const TextStyle(color: _muted, height: 1.5))),
          ],
        ),
      );
}

class _ProjectTile extends StatelessWidget {
  const _ProjectTile({required this.item, required this.locale, this.expanded = false});
  final ContentItem item;
  final String locale;
  final bool expanded;

  Map<String, dynamic> get _translation {
    final raw = item.extra['portfolio_project_translations'];
    final first = raw is List && raw.isNotEmpty ? raw.first : raw;
    return first is Map ? Map<String, dynamic>.from(first) : const {};
  }

  List<String> get _technologies {
    final raw = _translation['technologies'];
    if (raw is! List) return const [];
    return raw.map((value) => value is String ? value : '${value is Map ? value['name'] ?? '' : ''}')
        .where((value) => value.trim().isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDemo = item.extra['is_demo'] == true;
    final cover = item.extra['cover_url']?.toString() ?? '';
    final challenge = _translation['challenge']?.toString() ?? '';
    final city = item.extra['city']?.toString() ?? '';
    return _GlassPanel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cover.startsWith('https://') || cover.startsWith('http://'))
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(21)),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.network(
                  cover,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: _surfaceAlt,
                    child: const Icon(Icons.image_not_supported_outlined, color: _muted, size: 34),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(width: 42, height: 42, decoration: BoxDecoration(color: _accentWarm.withValues(alpha: .12), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.layers_rounded, color: _accentWarm)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                    if (isDemo) _Tag(label: tr(locale, 'demo')),
                  ],
                ),
                const SizedBox(height: 10),
                Text(item.description, style: const TextStyle(color: _muted, height: 1.65, fontSize: 13)),
                if (city.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(children: [const Icon(Icons.location_on_outlined, size: 15, color: _accent), const SizedBox(width: 5), Text(city, style: const TextStyle(color: _muted, fontSize: 12))]),
                ],
                if (expanded && challenge.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(tr(locale, 'challenge'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(challenge, style: const TextStyle(color: _muted, height: 1.6, fontSize: 12)),
                ],
                if (expanded && item.secondary.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(tr(locale, 'solution'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(item.secondary, style: const TextStyle(color: _text, height: 1.65, fontSize: 12)),
                ],
                if (expanded && _technologies.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(tr(locale, 'technologies'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 7),
                  Wrap(spacing: 6, runSpacing: 6, children: _technologies.map((value) => _Tag(label: value)).toList()),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpandableContentTile extends StatelessWidget {
  const _ExpandableContentTile({required this.item, this.isFaq = false});
  final ContentItem item;
  final bool isFaq;

  @override
  Widget build(BuildContext context) {
    final raw = item.extra['article_translations'];
    final first = raw is List && raw.isNotEmpty ? raw.first : raw;
    final translation = first is Map ? Map<String, dynamic>.from(first) : const <String, dynamic>{};
    final articleBody = isFaq ? '' : _richText(translation['body']);
    final keywords = translation['keywords'] is List
        ? (translation['keywords'] as List).map((value) => value.toString()).where((value) => value.trim().isNotEmpty).toList()
        : <String>[];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
        childrenPadding: const EdgeInsets.fromLTRB(15, 0, 15, 16),
        title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        leading: Icon(isFaq ? Icons.help_outline_rounded : Icons.article_outlined, color: _accent),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(item.description, style: const TextStyle(color: _muted, height: 1.7)),
          ),
          if (articleBody.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: SelectableText(articleBody, style: const TextStyle(height: 1.8)),
            ),
          ],
          if (keywords.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: keywords.map((value) => _Tag(label: value)).toList()),
          ],
        ],
      ),
    );
  }
}

class _PageIntro extends StatelessWidget {
  const _PageIntro({required this.title, required this.subtitle});
  final String title, subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 5, bottom: 5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
          const SizedBox(height: 7),
          Text(subtitle, style: const TextStyle(color: _muted, height: 1.7)),
        ]),
      );
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.actionLabel, required this.onAction});
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      );
}

class _GlassPanel extends StatelessWidget {
  const _GlassPanel({required this.child, this.padding = const EdgeInsets.all(17)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: Colors.white.withValues(alpha: .065)),
        ),
        child: child,
      );
}

class _ContactQuickActions extends StatelessWidget {
  const _ContactQuickActions({
    required this.phone,
    required this.whatsapp,
    required this.email,
    required this.address,
    required this.locale,
  });

  final String phone, whatsapp, email, address, locale;

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) _showError(context, tr(locale, 'linkUnavailable'));
    } catch (_) {
      if (context.mounted) _showError(context, tr(locale, 'linkUnavailable'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cleanPhone = phone.split(RegExp(r'[·,;]')).first.trim();
    final phoneDigits = cleanPhone.replaceAll(RegExp(r'[^+0-9]'), '');
    final whatsappDigits = whatsapp.replaceAll(RegExp(r'[^0-9]'), '');
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (phoneDigits.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _open(context, Uri(scheme: 'tel', path: phoneDigits)),
            icon: const Icon(Icons.call_outlined, size: 18),
            label: Text(tr(locale, 'callNow')),
          ),
        if (whatsappDigits.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _open(context, Uri.parse('https://wa.me/$whatsappDigits')),
            icon: const Icon(Icons.chat_outlined, size: 18),
            label: const Text('WhatsApp'),
          ),
        if (email.trim().isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _open(context, Uri(scheme: 'mailto', path: email.trim())),
            icon: const Icon(Icons.mail_outline, size: 18),
            label: Text(tr(locale, 'emailUs')),
          ),
        if (address.trim().isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => _open(context, Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': address})),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: Text(tr(locale, 'openMaps')),
          ),
      ],
    );
  }
}

class _CompanyLine extends StatelessWidget {
  const _CompanyLine({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label, value;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: _accent),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: const TextStyle(color: _muted, fontSize: 11)), const SizedBox(height: 3), SelectableText(value, style: const TextStyle(fontSize: 13, height: 1.5))])),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: _accentWarm.withValues(alpha: .12), borderRadius: BorderRadius.circular(30)),
        child: Text(label, style: const TextStyle(color: _accentWarm, fontSize: 10, fontWeight: FontWeight.w700)),
      );
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({required this.icon, required this.text, required this.warning});
  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning ? _accentWarm : _accent;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      color: color.withValues(alpha: .09),
      child: Row(children: [Icon(icon, color: color, size: 18), const SizedBox(width: 9), Expanded(child: Text(text, style: TextStyle(color: color, fontSize: 11, height: 1.5))) ]),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => _GlassPanel(
        child: Row(children: [const Icon(Icons.inbox_outlined, color: _muted), const SizedBox(width: 10), Expanded(child: Text(text, style: const TextStyle(color: _muted))) ]),
      );
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel();

  @override
  Widget build(BuildContext context) => const _GlassPanel(
        child: Padding(padding: EdgeInsets.all(14), child: Row(children: [SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)), SizedBox(width: 12), Text('…', style: TextStyle(color: _muted))])),
      );
}

String _richText(dynamic value) {
  if (value == null) return '';
  if (value is String || value is num) return value.toString();
  if (value is List) {
    return value.map(_richText).where((part) => part.trim().isNotEmpty).join('\n\n');
  }
  if (value is Map) {
    final map = Map<String, dynamic>.from(value);
    final pieces = <String>[];
    for (final key in const ['text', 'content', 'children', 'blocks', 'paragraphs', 'value']) {
      if (map.containsKey(key)) {
        final part = _richText(map[key]);
        if (part.trim().isNotEmpty) pieces.add(part);
      }
    }
    return pieces.join('\n');
  }
  return '';
}

String _companyText(Map<String, dynamic> company, String key, String fallback) {
  final value = company[key];
  if (value is String && value.trim().isNotEmpty) return value.trim();
  return fallback;
}

String _companyPhones(Map<String, dynamic> company) {
  final phones = company['phones'];
  if (phones is List) return phones.map((value) => '$value').where((value) => value.trim().isNotEmpty).join(' · ');
  if (phones is String) return phones;
  return '';
}

void _showError(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: const Color(0xFF8F3A3A)));
}

void _showSuccess(BuildContext context, String message, String reference, String Function(String) t) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.check_circle_outline_rounded, color: _accent, size: 35),
      title: Text(message),
      content: reference.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('reference'), style: const TextStyle(color: _muted)),
                const SizedBox(height: 6),
                SelectableText(reference, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              ],
            ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t('close')))],
    ),
  );
}
