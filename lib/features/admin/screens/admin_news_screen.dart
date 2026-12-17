import 'package:flutter/material.dart';
import '../../../models/platform_news_item.dart';
import '../../../services/reminder_calculator.dart';
import '../models/admin_models.dart';
import '../repositories/admin_repository.dart';

class AdminNewsScreen extends StatefulWidget {
  const AdminNewsScreen({
    super.key,
    required this.repository,
    required this.actor,
  });

  final AdminRepository repository;
  final AdminAccount actor;

  @override
  State<AdminNewsScreen> createState() => _AdminNewsScreenState();
}

class _AdminNewsScreenState extends State<AdminNewsScreen> {
  List<PlatformNewsItem> _items = [];
  bool _loading = true;
  String _search = '';
  NewsCategory? _categoryFilter;

  bool get _canManage => widget.actor.hasPermission(AdminPermission.manageNews);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await widget.repository.loadAllNews();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
  }

  List<PlatformNewsItem> get _filtered {
    final q = _search.trim().toLowerCase();
    return _items.where((item) {
      if (_categoryFilter != null && item.category != _categoryFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          item.summary.toLowerCase().contains(q) ||
          item.body.toLowerCase().contains(q);
    }).toList();
  }

  void _showSnackBar(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openEditor([PlatformNewsItem? existing]) async {
    if (!_canManage) return;
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final summaryCtrl = TextEditingController(text: existing?.summary ?? '');
    final bodyCtrl = TextEditingController(text: existing?.body ?? '');
    var category = existing?.category ?? NewsCategory.platformUpdate;
    var isPublished = existing?.isPublished ?? true;
    var isPinned = existing?.isPinned ?? false;

    final saved = await showDialog<PlatformNewsItem>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text(existing == null ? 'إنشاء خبر جديد' : 'تعديل الخبر'),
              content: SizedBox(
                width: 560,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'عنوان الخبر *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'يرجى إدخال العنوان'
                              : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<NewsCategory>(
                          initialValue: category,
                          decoration: const InputDecoration(
                            labelText: 'التصنيف',
                            border: OutlineInputBorder(),
                          ),
                          items: NewsCategory.values
                              .map(
                                (c) => DropdownMenuItem(
                                  value: c,
                                  child: Text(c.arabicLabel),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => category = v);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: summaryCtrl,
                          maxLines: 2,
                          decoration: const InputDecoration(
                            labelText: 'ملخص قصير (يظهر في بطاقة الرئيسية)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: bodyCtrl,
                          maxLines: 5,
                          decoration: const InputDecoration(
                            labelText: 'النص الكامل للخبر *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'يرجى إدخال محتوى الخبر'
                              : null,
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('نشر في رئيسية المستخدمين'),
                          value: isPublished,
                          onChanged: (v) =>
                              setDialogState(() => isPublished = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('تثبيت في أعلى قائمة الأخبار'),
                          value: isPinned,
                          onChanged: (v) => setDialogState(() => isPinned = v),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    final now = DateTime.now();
                    final result = PlatformNewsItem(
                      id: existing?.id ?? 'news-${now.microsecondsSinceEpoch}',
                      title: titleCtrl.text.trim(),
                      summary: summaryCtrl.text.trim().isNotEmpty
                          ? summaryCtrl.text.trim()
                          : bodyCtrl.text.trim(),
                      body: bodyCtrl.text.trim(),
                      category: category,
                      isPublished: isPublished,
                      isPinned: isPinned,
                      publishedAt: existing?.publishedAt ?? now,
                      updatedAt: now,
                      createdByAdminId:
                          existing?.createdByAdminId ?? widget.actor.id,
                    );
                    Navigator.of(dialogContext).pop(result);
                  },
                  child: const Text('حفظ'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved == null) return;
    await widget.repository.saveNews(item: saved, actor: widget.actor);
    await _load();
    _showSnackBar(existing == null ? 'تم إنشاء الخبر بنجاح' : 'تم تحديث الخبر');
  }

  Future<void> _confirmDelete(PlatformNewsItem item) async {
    if (!_canManage) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الخبر'),
        content: Text('هل تريد حذف "${item.title}" نهائياً؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.repository.deleteNews(newsId: item.id, actor: widget.actor);
    await _load();
    _showSnackBar('تم حذف الخبر');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final list = _filtered;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'بحث في الأخبار...',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              DropdownButton<NewsCategory?>(
                value: _categoryFilter,
                hint: const Text('كل التصنيفات'),
                items: [
                  const DropdownMenuItem<NewsCategory?>(
                    value: null,
                    child: Text('كل التصنيفات'),
                  ),
                  ...NewsCategory.values.map(
                    (c) => DropdownMenuItem<NewsCategory?>(
                      value: c,
                      child: Text(c.arabicLabel),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _categoryFilter = v),
              ),
              if (_canManage)
                FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add),
                  label: const Text('إنشاء خبر جديد'),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                    ? const Center(child: Text('لا توجد أخبار مطابقة.'))
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = list[index];
                          return Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Chip(
                                              label: Text(
                                                item.category.arabicLabel,
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            Chip(
                                              label: Text(
                                                item.isPublished
                                                    ? 'منشور'
                                                    : 'مسودة',
                                              ),
                                              backgroundColor: item.isPublished
                                                  ? colorScheme.primaryContainer
                                                  : colorScheme
                                                      .surfaceContainerHighest,
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            if (item.isPinned)
                                              const Chip(
                                                avatar: Icon(
                                                  Icons.push_pin,
                                                  size: 16,
                                                ),
                                                label: Text('مثبت'),
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                            Text(
                                              ReminderCalculator
                                                  .formatArabicDate(
                                                item.publishedAt,
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          item.title,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          item.summary,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_canManage) ...[
                                    const SizedBox(width: 12),
                                    Wrap(
                                      spacing: 4,
                                      children: [
                                        IconButton(
                                          tooltip: item.isPublished
                                              ? 'إخفاء عن المستخدمين'
                                              : 'نشر الخبر',
                                          onPressed: () async {
                                            await widget.repository.saveNews(
                                              item: item.copyWith(
                                                isPublished: !item.isPublished,
                                              ),
                                              actor: widget.actor,
                                            );
                                            await _load();
                                          },
                                          icon: Icon(
                                            item.isPublished
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: item.isPinned
                                              ? 'إلغاء التثبيت'
                                              : 'تثبيت في الأعلى',
                                          onPressed: () async {
                                            await widget.repository.saveNews(
                                              item: item.copyWith(
                                                isPinned: !item.isPinned,
                                              ),
                                              actor: widget.actor,
                                            );
                                            await _load();
                                          },
                                          icon: Icon(
                                            item.isPinned
                                                ? Icons.push_pin
                                                : Icons.push_pin_outlined,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'تعديل',
                                          onPressed: () => _openEditor(item),
                                          icon: const Icon(Icons.edit_outlined),
                                        ),
                                        IconButton(
                                          tooltip: 'حذف',
                                          color: colorScheme.error,
                                          onPressed: () => _confirmDelete(item),
                                          icon:
                                              const Icon(Icons.delete_outline),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
