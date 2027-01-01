enum NewsCategory {
  platformUpdate,
  maintenanceTip,
  workshopOffer,
  alert;

  String get arabicLabel => switch (this) {
        NewsCategory.platformUpdate => 'تحديثات المنصة',
        NewsCategory.maintenanceTip => 'نصائح الصيانة',
        NewsCategory.workshopOffer => 'عروض الورش',
        NewsCategory.alert => 'تنبيهات',
      };

  static NewsCategory fromName(String? value) {
    return NewsCategory.values.firstWhere(
      (e) => e.name == value,
      orElse: () => NewsCategory.platformUpdate,
    );
  }
}

class PlatformNewsItem {
  const PlatformNewsItem({
    required this.id,
    required this.title,
    required this.summary,
    required this.body,
    this.category = NewsCategory.platformUpdate,
    this.isPublished = true,
    this.isPinned = false,
    required this.publishedAt,
    required this.updatedAt,
    this.createdByAdminId = '',
  });

  final String id;
  final String title;
  final String summary;
  final String body;
  final NewsCategory category;
  final bool isPublished;
  final bool isPinned;
  final DateTime publishedAt;
  final DateTime updatedAt;
  final String createdByAdminId;

  PlatformNewsItem copyWith({
    String? id,
    String? title,
    String? summary,
    String? body,
    NewsCategory? category,
    bool? isPublished,
    bool? isPinned,
    DateTime? publishedAt,
    DateTime? updatedAt,
    String? createdByAdminId,
  }) {
    return PlatformNewsItem(
      id: id ?? this.id,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      body: body ?? this.body,
      category: category ?? this.category,
      isPublished: isPublished ?? this.isPublished,
      isPinned: isPinned ?? this.isPinned,
      publishedAt: publishedAt ?? this.publishedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      createdByAdminId: createdByAdminId ?? this.createdByAdminId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'summary': summary,
        'body': body,
        'category': category.name,
        'isPublished': isPublished,
        'isPinned': isPinned,
        'publishedAt': publishedAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'createdByAdminId': createdByAdminId,
      };

  /// A `platform_news` row (migration 0015).
  factory PlatformNewsItem.fromRow(Map<String, dynamic> r) {
    final now = DateTime.now();
    return PlatformNewsItem(
      id: r['id'] as String,
      title: (r['title'] as String? ?? '').trim(),
      summary: (r['summary'] as String? ?? '').trim(),
      body: (r['body'] as String? ?? '').trim(),
      category: NewsCategory.fromName(r['category'] as String?),
      isPublished: r['is_published'] != false,
      isPinned: r['is_pinned'] == true,
      publishedAt:
          DateTime.tryParse(r['published_at'] as String? ?? '')?.toLocal() ??
              now,
      updatedAt:
          DateTime.tryParse(r['updated_at'] as String? ?? '')?.toLocal() ?? now,
      createdByAdminId: r['created_by'] as String? ?? '',
    );
  }

  /// The row to save; [id] only when it is already a server id.
  Map<String, dynamic> toRow() {
    final isServerId = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false,
    ).hasMatch(id);
    return {
      if (isServerId) 'id': id,
      'title': title.trim(),
      'summary': summary.trim(),
      'body': body.trim(),
      'category': category.name,
      'is_published': isPublished,
      'is_pinned': isPinned,
      'published_at': publishedAt.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  factory PlatformNewsItem.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return PlatformNewsItem(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'news-${now.microsecondsSinceEpoch}',
      title: ((json['title'] as String?) ?? '').trim(),
      summary: ((json['summary'] as String?) ?? '').trim(),
      body: ((json['body'] as String?) ?? '').trim(),
      category: NewsCategory.fromName(json['category'] as String?),
      isPublished: (json['isPublished'] as bool?) ?? true,
      isPinned: (json['isPinned'] as bool?) ?? false,
      publishedAt:
          DateTime.tryParse((json['publishedAt'] as String?) ?? '') ?? now,
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ?? now,
      createdByAdminId: ((json['createdByAdminId'] as String?) ?? '').trim(),
    );
  }

  static List<PlatformNewsItem> defaultSamples({DateTime? now}) {
    final ref = now ?? DateTime.now();
    return [
      PlatformNewsItem(
        id: 'news-welcome-1',
        title: 'إطلاق برنامج الولاء مع الورش المعتمدة',
        summary:
            'امسح رمز QR لسيارتك في الورش المعتمدة واحصل على نقاط ومكافآت تلقائياً.',
        body:
            'أصبح بإمكانك الآن عرض رمز QR الخاص بسيارتك عند زيارة أي ورشة معتمدة داخل التطبيق، ليتم تسجيل تغيير الزيت في سجلك مباشرة واحتساب زياراتك ضمن برنامج الولاء والخصومات.',
        category: NewsCategory.platformUpdate,
        isPublished: true,
        isPinned: true,
        publishedAt: ref.subtract(const Duration(hours: 4)),
        updatedAt: ref.subtract(const Duration(hours: 4)),
        createdByAdminId: 'admin-super-1',
      ),
      PlatformNewsItem(
        id: 'news-tip-2',
        title: 'متى يجب تغيير فلتر الزيت مع الزيت التخليقي؟',
        summary: 'نصيحة سريعة للحفاظ على كفاءة المحرك وتقليل استهلاك الوقود.',
        body:
            'يفضل تغيير فلتر الزيت مع كل تبديل للزيت حتى عند استخدام الزيوت التخليقية بالكامل، لأن الفلتر القديم قد يحتفظ بالشوائب ويقلل من عمر الزيت الجديد.',
        category: NewsCategory.maintenanceTip,
        isPublished: true,
        isPinned: false,
        publishedAt: ref.subtract(const Duration(days: 2)),
        updatedAt: ref.subtract(const Duration(days: 2)),
        createdByAdminId: 'admin-super-1',
      ),
      PlatformNewsItem(
        id: 'news-offer-3',
        title: 'عروض خاصة في طرابلس وبنغازي ومصراتة',
        summary:
            'استفد من خصومات الزيارة الخامسة وفحص السوائل المجاني لدى المراكز المعتمدة.',
        body:
            'تفقّد تبويب المحلات المعتمدة لاكتشاف أقرب ورشة إليك في مدينتك ومعرفة برامج الولاء والخصومات المتاحة قبل الزيارة.',
        category: NewsCategory.workshopOffer,
        isPublished: true,
        isPinned: false,
        publishedAt: ref.subtract(const Duration(days: 5)),
        updatedAt: ref.subtract(const Duration(days: 5)),
        createdByAdminId: 'admin-super-1',
      ),
    ];
  }
}
