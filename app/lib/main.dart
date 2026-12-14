import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'account.dart';
import 'config.dart';
import 'data.dart';
import 'store.dart';
import 'strings.dart';

Color _background = const Color(0xFF07111F);
Color _surface = const Color(0xFF101F32);
Color _surfaceAlt = const Color(0xFF162941);
Color _accent = const Color(0xFF43D5E8);
Color _accentWarm = const Color(0xFFFFC875);
Color _muted = const Color(0xFF9FB0C4);
Color _text = const Color(0xFFF4F7FB);

void _applyPalette(String palette, bool dark) {
  final colors = <String, List<Color>>{
    'ocean': dark
        ? [const Color(0xFF07111F), const Color(0xFF101F32), const Color(0xFF162941), const Color(0xFF43D5E8), const Color(0xFFFFC875), const Color(0xFF9FB0C4), const Color(0xFFF4F7FB)]
        : [const Color(0xFFF4F8FC), const Color(0xFFFFFFFF), const Color(0xFFEAF1F8), const Color(0xFF087F9B), const Color(0xFFB66A13), const Color(0xFF64748B), const Color(0xFF142337)],
    'violet': dark
        ? [const Color(0xFF100D20), const Color(0xFF1C1732), const Color(0xFF292044), const Color(0xFFB6A0FF), const Color(0xFFFFC4A8), const Color(0xFFB7AECF), const Color(0xFFF7F3FF)]
        : [const Color(0xFFF7F5FC), const Color(0xFFFFFFFF), const Color(0xFFEFEAF9), const Color(0xFF7050C8), const Color(0xFFB66B46), const Color(0xFF706783), const Color(0xFF241B3B)],
    'emerald': dark
        ? [const Color(0xFF071914), const Color(0xFF10271F), const Color(0xFF18372B), const Color(0xFF5AD6A0), const Color(0xFFFFD28A), const Color(0xFFA4C7B7), const Color(0xFFF1FBF5)]
        : [const Color(0xFFF2FAF5), const Color(0xFFFFFFFF), const Color(0xFFE5F3EA), const Color(0xFF16865B), const Color(0xFFB47725), const Color(0xFF5E7869), const Color(0xFF183629)],
  };
  final c = colors[palette] ?? colors['ocean']!;
  _background = c[0]; _surface = c[1]; _surfaceAlt = c[2];
  _accent = c[3]; _accentWarm = c[4]; _muted = c[5]; _text = c[6];
}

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
  String _palette = 'ocean';
  ThemeMode _themeMode = ThemeMode.dark;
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
    final savedPalette = await widget.preferences.getString('holool.palette');
    final savedTheme = await widget.preferences.getString('holool.theme');
    final dark = savedTheme != 'light';
    _palette = ['ocean', 'violet', 'emerald'].contains(savedPalette) ? savedPalette! : 'ocean';
    _themeMode = dark ? ThemeMode.dark : ThemeMode.light;
    _applyPalette(_palette, dark);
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

  Future<void> _setThemeMode(bool dark) async {
    setState(() {
      _themeMode = dark ? ThemeMode.dark : ThemeMode.light;
      _applyPalette(_palette, dark);
    });
    await widget.preferences.setString('holool.theme', dark ? 'dark' : 'light');
  }

  Future<void> _setPalette(String palette) async {
    setState(() {
      _palette = palette;
      _applyPalette(palette, _themeMode == ThemeMode.dark);
    });
    await widget.preferences.setString('holool.palette', palette);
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
    ThemeData buildTheme(Brightness brightness) {
      final colorScheme = ColorScheme.fromSeed(
        seedColor: _accent,
        brightness: brightness,
        surface: _surface,
      ).copyWith(
        primary: _accent,
        secondary: _accentWarm,
        surface: _surface,
        onSurface: _text,
      );
      return ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: _background,
        appBarTheme: AppBarTheme(
          backgroundColor: _background,
          foregroundColor: _text,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _surfaceAlt,
          labelStyle: TextStyle(color: _muted),
          hintStyle: TextStyle(color: _muted),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: _muted.withValues(alpha: .18)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: _muted.withValues(alpha: .18)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: _accent, width: 1.5),
          ),
        ),
        snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
        dividerTheme: DividerThemeData(color: _muted.withValues(alpha: .18)),
        textTheme: ThemeData(brightness: brightness).textTheme.apply(
          bodyColor: _text,
          displayColor: _text,
          fontFamily: 'sans-serif',
        ),
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: _t('brand'),
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: _themeMode,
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
                  gradient: LinearGradient(
                    colors: [_accent, Color(0xFF3688B9)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.hub_rounded, color: _background, size: 23),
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
            PopupMenuButton<String>(
              tooltip: _t('appearance'),
              icon: const Icon(Icons.palette_outlined),
              onSelected: (value) {
                if (value == 'dark') { _setThemeMode(true); }
                else if (value == 'light') { _setThemeMode(false); }
                else if (value.startsWith('palette:')) { _setPalette(value.substring(8)); }
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'dark', child: Text(_t('darkTheme'))),
                PopupMenuItem(value: 'light', child: Text(_t('lightTheme'))),
                const PopupMenuDivider(),
                PopupMenuItem(value: 'palette:ocean', child: Text(_t('oceanPalette'))),
                PopupMenuItem(value: 'palette:violet', child: Text(_t('violetPalette'))),
                PopupMenuItem(value: 'palette:emerald', child: Text(_t('emeraldPalette'))),
              ],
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
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => StorePage(locale: locale, onRequestQuote: onOpenRequest),
                  )),
                  icon: const Icon(Icons.storefront_rounded),
                  label: Text(t('storeTitle')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => AssistantPage(locale: locale),
                  )),
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: Text(t('assistantTitle')),
                ),
              ),
            ],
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
                Text(about, style: TextStyle(color: _muted, height: 1.8)),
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
          Center(child: Text(t('allRights'), style: TextStyle(color: _muted, fontSize: 12))),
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
  String _query = '';
  String? _selectedCategoryId;

  Map<String, String> _categories() {
    final result = <String, String>{};
    for (final item in widget.content.services) {
      final id = item.extra['category_id']?.toString() ?? '';
      if (id.isEmpty || result.containsKey(id)) continue;
      final raw = item.extra['service_categories'];
      final category = raw is Map
          ? Map<String, dynamic>.from(raw)
          : raw is List && raw.isNotEmpty && raw.first is Map
              ? Map<String, dynamic>.from(raw.first as Map)
              : <String, dynamic>{};
      final translations = category['service_category_translations'];
      final rows = translations is List
          ? translations.whereType<Map>().toList()
          : translations is Map ? [translations] : const [];
      var label = (category['slug'] ?? '').toString();
      for (final row in rows) {
        if (row['locale']?.toString() == widget.locale &&
            row['name']?.toString().trim().isNotEmpty == true) {
          label = row['name'].toString();
          break;
        }
      }
      if (label.isNotEmpty) result[id] = label;
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final query = _query.trim().toLowerCase();
    final categories = _categories();
    final filtered = widget.content.services.where((item) {
      if (_selectedCategoryId != null &&
          item.extra['category_id']?.toString() != _selectedCategoryId) {
        return false;
      }
      if (query.isEmpty) return true;
      return item.title.toLowerCase().contains(query) ||
          item.description.toLowerCase().contains(query) ||
          item.secondary.toLowerCase().contains(query);
    }).toList(growable: false);

    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        _PageIntro(title: tr(locale, 'services'), subtitle: tr(locale, 'heroBody')),
        const SizedBox(height: 14),
        TextField(
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: tr(locale, 'searchServices'),
            suffixIcon: _query.isEmpty ? null : IconButton(
              onPressed: () => setState(() => _query = ''),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              ChoiceChip(
                label: Text(tr(locale, 'allCategories')),
                selected: _selectedCategoryId == null,
                onSelected: (_) => setState(() => _selectedCategoryId = null),
              ),
              ...categories.entries.map((entry) => ChoiceChip(
                label: Text(entry.value),
                selected: _selectedCategoryId == entry.key,
                onSelected: (_) => setState(() {
                  _selectedCategoryId =
                      _selectedCategoryId == entry.key ? null : entry.key;
                }),
              )),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (widget.content.services.isEmpty)
          _EmptyPanel(text: tr(locale, 'noServices'))
        else if (filtered.isEmpty)
          _EmptyPanel(text: tr(locale, 'noSearchResults'))
        else
          ...filtered.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 11),
                child: _ServiceTile(item: item, locale: locale, onRequest: () => widget.onRequest(serviceId: item.id)),
              )),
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
            style: TextStyle(color: _muted, fontSize: 12, height: 1.6),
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
        _GlassPanel(
          child: Column(
            children: [
              _CompanyLine(icon: Icons.phone_outlined, label: tr(locale, 'phoneLabel'), value: phone, onTap: phone.isEmpty ? null : () => launchUrl(Uri(scheme: 'tel', path: phone.split('·').first.trim()))),
              _CompanyLine(icon: Icons.chat_outlined, label: 'WhatsApp', value: whatsapp, onTap: whatsapp.isEmpty ? null : () => launchUrl(Uri.parse('https://wa.me/${whatsapp.replaceAll(RegExp(r'[^0-9]'), '')}'))),
              _CompanyLine(icon: Icons.mail_outline_rounded, label: tr(locale, 'emailLabel'), value: email, onTap: email.isEmpty ? null : () => launchUrl(Uri(scheme: 'mailto', path: email))),
              _CompanyLine(icon: Icons.location_on_outlined, label: tr(locale, 'addressLabel'), value: address, onTap: address.isEmpty ? null : () => launchUrl(Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': address}))),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _ContactForm(locale: locale, repository: repository),
        const SizedBox(height: 20),
        Center(child: Text(tr(locale, 'allRights'), style: TextStyle(color: _muted, fontSize: 12))),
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
              Text(t('formPrivacy'), style: TextStyle(color: _muted, fontSize: 11, height: 1.5)),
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
              child: Text(eyebrow, style: TextStyle(color: _accent, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
            const SizedBox(height: 20),
            Text(title, style: const TextStyle(fontSize: 27, height: 1.38, fontWeight: FontWeight.w900, letterSpacing: -.5)),
            const SizedBox(height: 13),
            Text(body, style: TextStyle(color: _muted, height: 1.8, fontSize: 14)),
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
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)), Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: _muted, fontSize: 11))])),
          ],
        ),
      );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.item, required this.locale, required this.onRequest});
  final ContentItem item;
  final String locale;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) => _GlassPanel(
        padding: const EdgeInsets.all(15),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(width: 43, height: 43, decoration: BoxDecoration(color: _accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.memory_rounded, color: _accent)),
            const SizedBox(width: 13),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 5),
              Text(item.description, style: TextStyle(color: _muted, height: 1.6, fontSize: 12)),
              if (_translationList(item, 'service_translations', 'features').isNotEmpty) ...[
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _translationList(item, 'service_translations', 'features')
                      .take(4).map((feature) => _Tag(label: feature)).toList(),
                ),
              ],
              if (_translationList(item, 'service_translations', 'applications').isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _translationList(item, 'service_translations', 'applications')
                      .take(3).map((application) => _Tag(label: application)).toList(),
                ),
              ],
              const SizedBox(height: 9),
              Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(onPressed: onRequest, icon: const Icon(Icons.arrow_forward_rounded, size: 16), label: Text(tr(locale, 'requestThisService')))),
            ])),
          ],
        ),
      );
}

class _ProjectTile extends StatelessWidget {
  const _ProjectTile({required this.item, required this.locale, this.expanded = false});
  final ContentItem item;
  final String locale;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final isDemo = item.extra['is_demo'] == true;
    return _GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((item.extra['cover_url'] ?? '').toString().startsWith('http'))
            ClipRRect(
              borderRadius: BorderRadius.circular(15),
              child: Image.network(
                item.extra['cover_url'].toString(),
                width: double.infinity,
                height: 164,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          if ((item.extra['cover_url'] ?? '').toString().startsWith('http'))
            const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(width: 42, height: 42, decoration: BoxDecoration(color: _accentWarm.withValues(alpha: .12), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.layers_rounded, color: _accentWarm)),
              const SizedBox(width: 12),
              Expanded(child: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
              if (isDemo) _Tag(label: tr(locale, 'demo')),
            ],
          ),
          const SizedBox(height: 10),
          Text(item.description, style: TextStyle(color: _muted, height: 1.65, fontSize: 13)),
          if (expanded && item.secondary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(item.secondary, style: TextStyle(color: _text, height: 1.65, fontSize: 12)),
          ],
          if (expanded && _translationText(item, 'portfolio_project_translations', 'challenge').isNotEmpty) ...[
            const SizedBox(height: 9),
            Text('${tr(locale, 'projectChallenge')}: ${_translationText(item, 'portfolio_project_translations', 'challenge')}',
              style: TextStyle(color: _muted, height: 1.6, fontSize: 12)),
          ],
          if (expanded && _translationList(item, 'portfolio_project_translations', 'technologies').isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _translationList(item, 'portfolio_project_translations', 'technologies')
                  .take(6).map((technology) => _Tag(label: technology)).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

Map<String, dynamic>? _nestedTranslation(ContentItem item, String relation) {
  final raw = item.extra[relation];
  if (raw is List && raw.isNotEmpty && raw.first is Map) {
    return Map<String, dynamic>.from(raw.first as Map);
  }
  if (raw is Map) return Map<String, dynamic>.from(raw);
  return null;
}

String _translationText(ContentItem item, String relation, String key) {
  return (_nestedTranslation(item, relation)?[key] ?? '').toString().trim();
}

List<String> _translationList(ContentItem item, String relation, String key) {
  final value = _nestedTranslation(item, relation)?[key];
  if (value is List) return value.map((item) => item.toString()).where((item) => item.trim().isNotEmpty).toList();
  if (value is Map) return value.values.map((item) => item.toString()).where((item) => item.trim().isNotEmpty).toList();
  if (value is String && value.trim().isNotEmpty) return value.split(RegExp(r'[\\n,]')).map((item) => item.trim()).where((item) => item.isNotEmpty).toList();
  return const [];
}

String _extractArticleText(dynamic value) {
  if (value == null) return '';
  if (value is String || value is num) return value.toString();
  if (value is List) {
    return value.map(_extractArticleText)
        .where((part) => part.trim().isNotEmpty)
        .join('\\n\\n');
  }
  if (value is Map) {
    final map = Map<String, dynamic>.from(value);
    if (map['text'] is String) return map['text'] as String;
    final parts = <String>[];
    for (final key in const ['children', 'content', 'blocks', 'paragraphs', 'value']) {
      if (map.containsKey(key)) {
        final part = _extractArticleText(map[key]);
        if (part.trim().isNotEmpty) parts.add(part);
      }
    }
    return parts.join('\\n');
  }
  return '';
}

String _articleBody(ContentItem item) {
  final raw = item.extra['article_translations'];
  Map<String, dynamic>? translation;
  if (raw is List && raw.isNotEmpty && raw.first is Map) {
    translation = Map<String, dynamic>.from(raw.first as Map);
  } else if (raw is Map) {
    translation = Map<String, dynamic>.from(raw);
  }
  final body = _extractArticleText(translation?['body']);
  final text = body.isEmpty ? item.description : body;
  return text.replaceAll(RegExp(r'<[^>]*>'), '').trim();
}

class _ExpandableContentTile extends StatelessWidget {
  const _ExpandableContentTile({required this.item, this.isFaq = false});
  final ContentItem item;
  final bool isFaq;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
          childrenPadding: const EdgeInsets.fromLTRB(15, 0, 15, 16),
          title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          leading: Icon(isFaq ? Icons.help_outline_rounded : Icons.article_outlined, color: _accent),
          children: [
            Text(isFaq ? item.description : _articleBody(item), style: TextStyle(color: _muted, height: 1.75)),
          ],
        ),
      );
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
          Text(subtitle, style: TextStyle(color: _muted, height: 1.7)),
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

class _CompanyLine extends StatelessWidget {
  const _CompanyLine({required this.icon, required this.label, required this.value, this.onTap});
  final IconData icon;
  final String label, value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
          Icon(icon, size: 19, color: _accent),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: TextStyle(color: _muted, fontSize: 11)), const SizedBox(height: 3), Text(value, style: TextStyle(fontSize: 13, height: 1.5))])),
              if (onTap != null) Icon(Icons.open_in_new_rounded, size: 15, color: _muted),
            ],
          ),
        ),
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
        child: Text(label, style: TextStyle(color: _accentWarm, fontSize: 10, fontWeight: FontWeight.w700)),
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
        child: Row(children: [Icon(Icons.inbox_outlined, color: _muted), const SizedBox(width: 10), Expanded(child: Text(text, style: TextStyle(color: _muted))) ]),
      );
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel();

  @override
  Widget build(BuildContext context) => _GlassPanel(
        child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)), const SizedBox(width: 12), Text('…', style: TextStyle(color: _muted))])),
      );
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
      icon: Icon(Icons.check_circle_outline_rounded, color: _accent, size: 35),
      title: Text(message),
      content: reference.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('reference'), style: TextStyle(color: _muted)),
                const SizedBox(height: 6),
                SelectableText(reference, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              ],
            ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(t('close')))],
    ),
  );
}
