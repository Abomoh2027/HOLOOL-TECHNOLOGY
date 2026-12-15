import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

String _asString(dynamic value) => value == null ? '' : '$value';

bool canCustomerRespondToQuote({
  required String userId,
  required String? customerUserId,
  required String? organizationId,
  required Set<String> activeOrganizationIds,
}) {
  if (customerUserId == userId) return true;
  return organizationId != null &&
      activeOrganizationIds.contains(organizationId);
}

String createClientSubmissionId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class ContentItem {
  const ContentItem({
    required this.id,
    required this.slug,
    required this.title,
    required this.description,
    this.secondary = '',
    this.extra = const {},
  });

  final String id;
  final String slug;
  final String title;
  final String description;
  final String secondary;
  final Map<String, dynamic> extra;

  factory ContentItem.fromRow(
    Map<String, dynamic> row, {
    required String translationKey,
    required String titleKey,
    required String descriptionKey,
    String secondaryKey = '',
  }) {
    final rawTranslation = row[translationKey];
    final translation = rawTranslation is List
        ? (rawTranslation.isNotEmpty ? rawTranslation.first : <String, dynamic>{})
        : rawTranslation;
    final translated = translation is Map
        ? Map<String, dynamic>.from(translation)
        : <String, dynamic>{};

    return ContentItem(
      id: _asString(row['id']),
      slug: _asString(row['slug']),
      title: _asString(translated[titleKey]),
      description: _asString(translated[descriptionKey]),
      secondary: secondaryKey.isEmpty ? '' : _asString(translated[secondaryKey]),
      extra: Map<String, dynamic>.from(row),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'title': title,
        'description': description,
        'secondary': secondary,
        'extra': extra,
      };

  factory ContentItem.fromJson(Map<String, dynamic> json) => ContentItem(
        id: _asString(json['id']),
        slug: _asString(json['slug']),
        title: _asString(json['title']),
        description: _asString(json['description']),
        secondary: _asString(json['secondary']),
        extra: json['extra'] is Map
            ? Map<String, dynamic>.from(json['extra'] as Map)
            : const {},
      );
}

class AppContent {
  const AppContent({
    this.company = const {},
    this.services = const [],
    this.projects = const [],
    this.articles = const [],
    this.faqs = const [],
    this.fromCache = false,
  });

  final Map<String, dynamic> company;
  final List<ContentItem> services;
  final List<ContentItem> projects;
  final List<ContentItem> articles;
  final List<ContentItem> faqs;
  final bool fromCache;

  Map<String, dynamic> toJson() => {
        'company': company,
        'services': services.map((item) => item.toJson()).toList(),
        'projects': projects.map((item) => item.toJson()).toList(),
        'articles': articles.map((item) => item.toJson()).toList(),
        'faqs': faqs.map((item) => item.toJson()).toList(),
      };

  factory AppContent.fromJson(
    Map<String, dynamic> json, {
    bool fromCache = false,
  }) =>
      AppContent(
        company: json['company'] is Map
            ? Map<String, dynamic>.from(json['company'] as Map)
            : const {},
        services: _contentItems(json['services']),
        projects: _contentItems(json['projects']),
        articles: _contentItems(json['articles']),
        faqs: _contentItems(json['faqs']),
        fromCache: fromCache,
      );

  static List<ContentItem> _contentItems(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((row) => ContentItem.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }
}

class SubmissionResult {
  const SubmissionResult({required this.reference, required this.status});
  final String reference;
  final int status;
}

class HoloolRepository {
  HoloolRepository({required this.preferences});

  final SharedPreferencesAsync preferences;
  static const _cacheKeyPrefix = 'holool.public-content.v1.';
  SupabaseClient get _client => Supabase.instance.client;

  Future<AppContent> loadContent(String locale) async {
    if (!AppConfig.isConfigured) {
      return await _readCache(locale) ?? const AppContent();
    }

    try {
      final results = await Future.wait<dynamic>([
        _client
            .from('system_settings')
            .select('value')
            .eq('key', 'company')
            .eq('is_public', true)
            .maybeSingle(),
        _client
            .from('services')
            .select('id, category_id, slug, is_featured, sort_order, service_translations!inner(locale, name, short_description, description, features, applications), service_categories(id, slug, service_category_translations(locale, name))')
            .eq('status', 'published')
            .eq('service_translations.locale', locale)
            .order('is_featured', ascending: false)
            .order('sort_order', ascending: true)
            .limit(40),
        _client
            .from('portfolio_projects')
            .select('id, slug, project_type, city, cover_url, is_demo, portfolio_project_translations!inner(locale, name, summary, challenge, solution, technologies)')
            .eq('status', 'published')
            .eq('portfolio_project_translations.locale', locale)
            .order('published_at', ascending: false)
            .limit(40),
        _client
            .from('articles')
            .select('id, slug, published_at, article_translations!inner(locale, title, excerpt, body)')
            .eq('status', 'published')
            .eq('article_translations.locale', locale)
            .not('published_at', 'is', null)
            .lte('published_at', DateTime.now().toUtc().toIso8601String())
            .order('published_at', ascending: false)
            .limit(10),
        _client
            .from('faqs')
            .select('id, sort_order, faq_translations!inner(locale, question, answer)')
            .eq('status', 'published')
            .eq('faq_translations.locale', locale)
            .order('sort_order', ascending: true)
            .limit(30),
      ]);

      final companyRow = results[0] as Map<String, dynamic>?;
      final rawServices = _rows(results[1]);
      final rawProjects = _rows(results[2]);
      final rawArticles = _rows(results[3]);
      final rawFaqs = _rows(results[4]);
      final companyValue = companyRow?['value'];

      final content = AppContent(
        company: companyValue is Map
            ? Map<String, dynamic>.from(companyValue)
            : const {},
        services: rawServices
            .map((row) => ContentItem.fromRow(
                  row,
                  translationKey: 'service_translations',
                  titleKey: 'name',
                  descriptionKey: 'short_description',
                  secondaryKey: 'description',
                ))
            .toList(growable: false),
        projects: rawProjects
            .map((row) => ContentItem.fromRow(
                  row,
                  translationKey: 'portfolio_project_translations',
                  titleKey: 'name',
                  descriptionKey: 'summary',
                  secondaryKey: 'solution',
                ))
            .toList(growable: false),
        articles: rawArticles
            .map((row) => ContentItem.fromRow(
                  row,
                  translationKey: 'article_translations',
                  titleKey: 'title',
                  descriptionKey: 'excerpt',
                ))
            .toList(growable: false),
        faqs: rawFaqs
            .map((row) => ContentItem.fromRow(
                  row,
                  translationKey: 'faq_translations',
                  titleKey: 'question',
                  descriptionKey: 'answer',
                ))
            .toList(growable: false),
      );
      await _writeCache(locale, content);
      return content;
    } catch (error) {
      final cached = await _readCache(locale);
      if (cached != null) {
        return AppContent.fromJson(cached.toJson(), fromCache: true);
      }
      rethrow;
    }
  }

  Future<SubmissionResult> submitQuote({
    required String clientSubmissionId,
    required String requesterName,
    required String phone,
    required String description,
    String? organizationName,
    String? email,
    String? whatsapp,
    String? sector,
    String? city,
    String? expectedTimeline,
    String? serviceId,
    required String preferredContactMethod,
  }) async {
    _requireConfiguration();
    final response = await _client.functions.invoke(
      'submit-quote-request',
      body: {
        'client_submission_id': clientSubmissionId,
        'requester_name': requesterName.trim(),
        'organization_name': _nullable(organizationName),
        'phone': phone.trim(),
        'whatsapp': _nullable(whatsapp),
        'email': _nullable(email),
        'sector': _nullable(sector),
        'city': _nullable(city),
        'expected_timeline': _nullable(expectedTimeline),
        'service_id': _nullable(serviceId),
        'description': description.trim(),
        'preferred_contact_method': preferredContactMethod,
        'dynamic_answers': <String, dynamic>{},
        'source': 'android',
      },
    );
    _checkResponse(response.status, response.data);
    final payload = response.data is Map
        ? Map<String, dynamic>.from(response.data as Map)
        : const <String, dynamic>{};
    final request = payload['request'] is Map
        ? Map<String, dynamic>.from(payload['request'] as Map)
        : const <String, dynamic>{};
    return SubmissionResult(
      reference: _asString(request['reference_code']),
      status: response.status,
    );
  }

  Future<SubmissionResult> submitContact({
    required String clientSubmissionId,
    required String senderName,
    required String subject,
    required String message,
    required String preferredContactMethod,
    String? email,
    String? phone,
  }) async {
    _requireConfiguration();
    final response = await _client.functions.invoke(
      'submit-contact-message',
      body: {
        'client_submission_id': clientSubmissionId,
        'sender_name': senderName.trim(),
        'subject': subject.trim(),
        'message': message.trim(),
        'email': _nullable(email),
        'phone': _nullable(phone),
        'preferred_contact_method': preferredContactMethod,
        'source': 'android',
      },
    );
    _checkResponse(response.status, response.data);
    final payload = response.data is Map
        ? Map<String, dynamic>.from(response.data as Map)
        : const <String, dynamic>{};
    final messageData = payload['message'] is Map
        ? Map<String, dynamic>.from(payload['message'] as Map)
        : const <String, dynamic>{};
    return SubmissionResult(
      reference: _asString(messageData['reference_code']),
      status: response.status,
    );
  }

  Future<void> _writeCache(String locale, AppContent content) async {
    await preferences.setString(
      '$_cacheKeyPrefix$locale',
      jsonEncode(content.toJson()),
    );
  }

  Future<AppContent?> _readCache(String locale) async {
    final raw = await preferences.getString('$_cacheKeyPrefix$locale');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return AppContent.fromJson(
        Map<String, dynamic>.from(decoded),
        fromCache: true,
      );
    } catch (_) {
      return null;
    }
  }

  static List<Map<String, dynamic>> _rows(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  static String? _nullable(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static void _requireConfiguration() {
    if (!AppConfig.isConfigured) {
      throw StateError('Supabase public configuration is missing.');
    }
  }

  static void _checkResponse(int status, dynamic data) {
    if (status >= 200 && status < 300) return;
    var message = 'Request failed ($status)';
    if (data is Map && data['error'] is String) {
      message = data['error'] as String;
    }
    throw StateError(message);
  }
}
