import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../features/workshop/models/workshop_models.dart';
import '../features/workshop/services/workshop_storage_service.dart';
import '../features/workshop/widgets/workshop_logo_avatar.dart';
import '../models/user_settings.dart';
import '../services/reminder_calculator.dart';

class ShopDetailsScreen extends StatefulWidget {
  const ShopDetailsScreen({
    super.key,
    required this.shop,
    required this.currentAccount,
    required this.workshopStorage,
    this.onShopUpdated,
    this.onLaunchMapsUrl,
  });

  final CertifiedWorkshopItem shop;
  final UserAccount currentAccount;
  final WorkshopStorageService workshopStorage;
  final ValueChanged<CertifiedWorkshopItem>? onShopUpdated;
  final Future<bool> Function(String url)? onLaunchMapsUrl;

  @override
  State<ShopDetailsScreen> createState() => _ShopDetailsScreenState();
}

class _ShopDetailsScreenState extends State<ShopDetailsScreen> {
  late CertifiedWorkshopItem _shop;

  @override
  void initState() {
    super.initState();
    _shop = widget.shop;
  }

  WorkshopReview? get _myReview {
    for (final review in _shop.reviews) {
      if (review.authorAccountId.isNotEmpty &&
          review.authorAccountId == widget.currentAccount.id) {
        return review;
      }
    }
    return null;
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openLocation() async {
    final url = _shop.profile.effectiveGoogleMapsUrl;
    if (url.isEmpty) {
      _showSnackBar('الموقع الجغرافي غير متوفر لهذا المحل');
      return;
    }

    bool launched = false;
    if (widget.onLaunchMapsUrl != null) {
      launched = await widget.onLaunchMapsUrl!(url);
    } else {
      final uri = Uri.tryParse(url);
      if (uri != null) {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    }

    if (!launched) {
      _showSnackBar('تعذر فتح تطبيق الخرائط');
    }
  }

  Future<void> _callPhone() async {
    final phone = _shop.profile.phoneNumber.trim();
    if (phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    final launched = await launchUrl(uri);
    if (!launched) {
      _showSnackBar('تعذر بدء المكالمة');
    }
  }

  Future<void> _copyLocationUrl() async {
    final url = _shop.profile.effectiveGoogleMapsUrl;
    if (url.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url));
    _showSnackBar('تم نسخ رابط الموقع الجغرافي');
  }

  String _ratingLabel(int rating) => switch (rating) {
        5 => 'ممتاز',
        4 => 'جيد جداً',
        3 => 'جيد',
        2 => 'مقبول',
        _ => 'ضعيف',
      };

  Future<void> _openReviewDialog() async {
    final existing = _myReview;
    int selectedRating = existing?.rating ?? 5;
    final commentCtrl = TextEditingController(text: existing?.comment ?? '');

    final submitted = await showDialog<WorkshopReview>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                existing == null ? 'أضف تقييمك ورأيك' : 'تعديل تقييمك',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _shop.profile.shopName,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(5, (index) {
                        final star = index + 1;
                        final active = star <= selectedRating;
                        return IconButton(
                          tooltip: '$star نجوم',
                          onPressed: () {
                            setDialogState(() => selectedRating = star);
                          },
                          icon: Icon(
                            active
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: active ? Colors.amber.shade700 : null,
                            size: 32,
                          ),
                        );
                      }),
                    ),
                    Center(
                      child: Text(
                        _ratingLabel(selectedRating),
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: Colors.amber.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: commentCtrl,
                      maxLines: 3,
                      maxLength: 300,
                      decoration: const InputDecoration(
                        labelText: 'اكتب رأيك عن المحل (اختياري)',
                        hintText: 'مثال: خدمة سريعة وجودة زيوت ممتازة...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () {
                    final now = DateTime.now();
                    final review = WorkshopReview(
                      id: existing?.id ?? 'rev-${now.microsecondsSinceEpoch}',
                      workshopId: _shop.profile.id,
                      authorAccountId: widget.currentAccount.id,
                      authorUsername: widget.currentAccount.username,
                      authorName: widget.currentAccount.profile.displayName,
                      rating: selectedRating,
                      comment: commentCtrl.text.trim(),
                      createdAt: now,
                    );
                    Navigator.of(dialogContext).pop(review);
                  },
                  child: const Text('نشر التقييم'),
                ),
              ],
            );
          },
        );
      },
    );

    if (submitted == null) return;
    final updatedReviews =
        await widget.workshopStorage.submitWorkshopReview(submitted);
    if (!mounted) return;
    final nextShop = _shop.copyWith(reviews: updatedReviews);
    setState(() => _shop = nextShop);
    widget.onShopUpdated?.call(nextShop);
    _showSnackBar(
      existing == null ? 'شكراً لك! تم نشر تقييمك' : 'تم تحديث تقييمك بنجاح',
    );
  }

  Future<void> _deleteMyReview(WorkshopReview review) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف التقييم'),
        content: const Text('هل تريد حذف تقييمك ورأيك لهذا المحل؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final updatedReviews = await widget.workshopStorage.deleteWorkshopReview(
      workshopId: _shop.profile.id,
      reviewId: review.id,
    );
    if (!mounted) return;
    final nextShop = _shop.copyWith(reviews: updatedReviews);
    setState(() => _shop = nextShop);
    widget.onShopUpdated?.call(nextShop);
    _showSnackBar('تم حذف تقييمك');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final profile = _shop.profile;
    final reviews = _shop.reviews;
    final distribution = _shop.ratingDistribution;
    final hasReviewFromMe = _myReview != null;

    final locationLine = [
      if (profile.city.isNotEmpty) profile.city,
      if (profile.address.isNotEmpty) profile.address,
    ].join(' • ');

    return Scaffold(
      appBar: AppBar(
        title: Text(profile.shopName),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        WorkshopLogoAvatar(workshop: profile, radius: 34),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.shopName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _CertifiedBadge(),
                                  if (_shop.reviewCount > 0)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.star_rounded,
                                          size: 18,
                                          color: Colors.amber.shade700,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          _shop.averageRating
                                              .toStringAsFixed(1),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '(${_shop.reviewCount})',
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
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (profile.description.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        profile.description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    const Divider(height: 1),
                    const SizedBox(height: 12),
                    if (locationLine.isNotEmpty)
                      _InfoRow(
                        icon: Icons.location_on_outlined,
                        text: locationLine,
                      ),
                    if (profile.workingHours.isNotEmpty)
                      _InfoRow(
                        icon: Icons.access_time_outlined,
                        text: 'ساعات العمل: ${profile.workingHours}',
                      ),
                    if (profile.phoneNumber.isNotEmpty)
                      _InfoRow(
                        icon: Icons.phone_outlined,
                        text: 'الهاتف: ${profile.phoneNumber}',
                      ),
                    if (profile.latitude != null && profile.longitude != null)
                      _InfoRow(
                        icon: Icons.my_location_outlined,
                        text:
                            'الإحداثيات: ${profile.latitude!.toStringAsFixed(4)}, ${profile.longitude!.toStringAsFixed(4)}',
                      ),
                    const SizedBox(height: 14),
                    if (profile.hasLocation) ...[
                      FilledButton.icon(
                        onPressed: _openLocation,
                        icon: const Icon(Icons.map_outlined),
                        label:
                            const Text('الوصول إلى الموقع الجغرافي (الخرائط)'),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _copyLocationUrl,
                              icon: const Icon(Icons.copy_outlined, size: 18),
                              label: const Text('نسخ رابط الموقع'),
                            ),
                          ),
                          if (profile.phoneNumber.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _callPhone,
                                icon: const Icon(Icons.call_outlined, size: 18),
                                label: const Text('اتصال بالمحل'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'لم يقم المحل بإضافة رابط الموقع الجغرافي بعد',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (profile.phoneNumber.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _callPhone,
                          icon: const Icon(Icons.call_outlined),
                          label: const Text('اتصال بالمحل'),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            if (_shop.activeRules.isNotEmpty) ...[
              const SizedBox(height: 14),
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.card_giftcard_outlined,
                            size: 20,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'عروض ومكافآت الولاء المتاحة',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _shop.activeRules.map((rule) {
                          return Chip(
                            avatar:
                                const Icon(Icons.loyalty_outlined, size: 16),
                            label: Text(
                              '${rule.title}: ${rule.rewardSummary}',
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Column(
                          children: [
                            Text(
                              _shop.reviewCount > 0
                                  ? _shop.averageRating.toStringAsFixed(1)
                                  : '0.0',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            _StarDisplayRow(rating: _shop.averageRating),
                            const SizedBox(height: 4),
                            Text(
                              '${_shop.reviewCount} تقييم',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            children: [5, 4, 3, 2, 1].map((star) {
                              final count = distribution[star] ?? 0;
                              final ratio = _shop.reviewCount == 0
                                  ? 0.0
                                  : count / _shop.reviewCount;
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 14,
                                      child: Text(
                                        '$star',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall,
                                      ),
                                    ),
                                    Icon(
                                      Icons.star_rounded,
                                      size: 14,
                                      color: Colors.amber.shade700,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: ratio,
                                          minHeight: 6,
                                          backgroundColor: colorScheme
                                              .surfaceContainerHighest,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 20,
                                      child: Text(
                                        '$count',
                                        textAlign: TextAlign.end,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    FilledButton.tonalIcon(
                      onPressed: _openReviewDialog,
                      icon: Icon(
                        hasReviewFromMe
                            ? Icons.edit_outlined
                            : Icons.rate_review_outlined,
                      ),
                      label: Text(
                        hasReviewFromMe
                            ? 'تعديل تقييمك ورأيك'
                            : 'أضف تقييمك ورأيك',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'آراء العملاء (${reviews.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 10),
            if (reviews.isEmpty)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'لا توجد آراء مسجلة لهذا المحل بعد. كن أول من يشارك تجربته!',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...reviews.map((review) {
                final isMine = review.authorAccountId.isNotEmpty &&
                    review.authorAccountId == widget.currentAccount.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: isMine
                            ? colorScheme.primary.withValues(alpha: 0.45)
                            : colorScheme.outlineVariant,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: isMine
                                    ? colorScheme.primaryContainer
                                    : colorScheme.surfaceContainerHighest,
                                child: Text(review.authorInitial),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            review.authorName,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        if (isMine) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  colorScheme.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              'تقييمك',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onPrimaryContainer,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    Text(
                                      ReminderCalculator.formatArabicDate(
                                        review.createdAt,
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              _StarDisplayRow(
                                rating: review.rating.toDouble(),
                                size: 16,
                              ),
                              if (isMine)
                                IconButton(
                                  tooltip: 'حذف التقييم',
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 20,
                                  ),
                                  onPressed: () => _deleteMyReview(review),
                                ),
                            ],
                          ),
                          if (review.comment.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(review.comment),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _CertifiedBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFE7F6EE),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified, size: 14, color: Color(0xFF0F6B3D)),
          SizedBox(width: 4),
          Text(
            'معتمد',
            style: TextStyle(
              color: Color(0xFF0F6B3D),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _StarDisplayRow extends StatelessWidget {
  const _StarDisplayRow({required this.rating, this.size = 18});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final starNumber = index + 1;
        IconData icon;
        if (rating >= starNumber - 0.25) {
          icon = Icons.star_rounded;
        } else if (rating >= starNumber - 0.75) {
          icon = Icons.star_half_rounded;
        } else {
          icon = Icons.star_border_rounded;
        }
        return Icon(
          icon,
          size: size,
          color: Colors.amber.shade700,
        );
      }),
    );
  }
}
