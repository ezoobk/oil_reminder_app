import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../features/workshop/models/workshop_models.dart';
import '../features/workshop/services/workshop_storage_service.dart';
import '../features/workshop/widgets/workshop_logo_avatar.dart';
import '../models/user_settings.dart';
import 'shop_details_screen.dart';

enum _ShopSortOption {
  highestRated('الأعلى تقييماً'),
  mostReviewed('الأكثر آراءً');

  const _ShopSortOption(this.label);
  final String label;
}

class ShopsScreen extends StatefulWidget {
  const ShopsScreen({
    super.key,
    required this.currentAccount,
    this.workshopStorage,
    this.onLaunchMapsUrl,
  });

  final UserAccount currentAccount;
  final WorkshopStorageService? workshopStorage;
  final Future<bool> Function(String url)? onLaunchMapsUrl;

  @override
  State<ShopsScreen> createState() => _ShopsScreenState();
}

class _ShopsScreenState extends State<ShopsScreen> {
  late final WorkshopStorageService _workshopStorage =
      widget.workshopStorage ?? WorkshopStorageService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<CertifiedWorkshopItem> _workshops = [];
  bool _loading = true;
  String _searchQuery = '';
  String? _selectedCity;
  _ShopSortOption _sortOption = _ShopSortOption.highestRated;

  @override
  void initState() {
    super.initState();
    _loadWorkshops();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadWorkshops() async {
    final items = await _workshopStorage.loadCertifiedWorkshops();
    if (!mounted) return;
    setState(() {
      _workshops = items;
      _loading = false;
    });
  }

  List<String> get _availableCities {
    final cities = <String>[];
    for (final item in _workshops) {
      final city = item.profile.city.trim();
      if (city.isNotEmpty && !cities.contains(city)) {
        cities.add(city);
      }
    }
    return cities;
  }

  List<CertifiedWorkshopItem> get _filteredWorkshops {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _workshops.where((item) {
      final p = item.profile;
      if (_selectedCity != null && p.city.trim() != _selectedCity) {
        return false;
      }
      if (query.isEmpty) return true;
      return p.shopName.toLowerCase().contains(query) ||
          p.city.toLowerCase().contains(query) ||
          p.address.toLowerCase().contains(query) ||
          p.description.toLowerCase().contains(query);
    }).toList();

    filtered.sort((a, b) {
      if (_sortOption == _ShopSortOption.mostReviewed) {
        final countCompare = b.reviewCount.compareTo(a.reviewCount);
        if (countCompare != 0) return countCompare;
        return b.averageRating.compareTo(a.averageRating);
      }
      final ratingCompare = b.averageRating.compareTo(a.averageRating);
      if (ratingCompare != 0) return ratingCompare;
      return b.reviewCount.compareTo(a.reviewCount);
    });
    return filtered;
  }

  Future<void> _openLocation(WorkshopProfile profile) async {
    final url = profile.effectiveGoogleMapsUrl;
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
      _showSnackBar('تعذر فتح رابط الموقع الجغرافي');
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openShopDetails(CertifiedWorkshopItem item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShopDetailsScreen(
          shop: item,
          currentAccount: widget.currentAccount,
          workshopStorage: _workshopStorage,
          onLaunchMapsUrl: widget.onLaunchMapsUrl,
          onShopUpdated: (updated) {
            if (!mounted) return;
            setState(() {
              _workshops = [
                for (final existing in _workshops)
                  existing.profile.id == updated.profile.id
                      ? updated
                      : existing,
              ];
            });
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cities = _availableCities;
    final filtered = _filteredWorkshops;

    return Scaffold(
      appBar: AppBar(
        title: const Text('المحلات المعتمدة'),
        actions: [
          PopupMenuButton<_ShopSortOption>(
            tooltip: 'ترتيب المحلات',
            initialValue: _sortOption,
            icon: const Icon(Icons.sort),
            onSelected: (value) => setState(() => _sortOption = value),
            itemBuilder: (context) => _ShopSortOption.values
                .map(
                  (option) => PopupMenuItem(
                    value: option,
                    child: Row(
                      children: [
                        if (_sortOption == option)
                          Icon(
                            Icons.check,
                            size: 18,
                            color: colorScheme.primary,
                          )
                        else
                          const SizedBox(width: 18),
                        const SizedBox(width: 8),
                        Text(option.label),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          IconButton(
            tooltip: 'تحديث القائمة',
            onPressed: _loadWorkshops,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'ابحث باسم المحل، المدينة أو العنوان...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'مسح البحث',
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: colorScheme.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                if (cities.isNotEmpty)
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        ChoiceChip(
                          label: Text('الكل (${_workshops.length})'),
                          selected: _selectedCity == null,
                          onSelected: (_) =>
                              setState(() => _selectedCity = null),
                        ),
                        const SizedBox(width: 8),
                        ...cities.map((city) {
                          return Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: ChoiceChip(
                              label: Text(city),
                              selected: _selectedCity == city,
                              onSelected: (_) => setState(() {
                                _selectedCity =
                                    _selectedCity == city ? null : city;
                              }),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _loadWorkshops,
                    child: filtered.isEmpty
                        ? ListView(
                            padding: const EdgeInsets.all(24),
                            children: [
                              const SizedBox(height: 48),
                              Icon(
                                Icons.store_mall_directory_outlined,
                                size: 64,
                                color: colorScheme.outline,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'لا توجد محلات مطابقة لبحثك',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'جرّب تغيير كلمات البحث أو اختيار مدينة أخرى.',
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              return _ShopCard(
                                item: item,
                                onOpenDetails: () => _openShopDetails(item),
                                onOpenLocation: () =>
                                    _openLocation(item.profile),
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({
    required this.item,
    required this.onOpenDetails,
    required this.onOpenLocation,
  });

  final CertifiedWorkshopItem item;
  final VoidCallback onOpenDetails;
  final VoidCallback onOpenLocation;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final profile = item.profile;
    final latestReview = item.latestReview;

    final locationSummary = [
      if (profile.city.isNotEmpty) profile.city,
      if (profile.address.isNotEmpty) profile.address,
    ].join(' • ');

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onOpenDetails,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WorkshopLogoAvatar(workshop: profile, radius: 26),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                profile.shopName,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE7F6EE),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.verified,
                                    size: 13,
                                    color: Color(0xFF0F6B3D),
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'معتمد',
                                    style: TextStyle(
                                      color: Color(0xFF0F6B3D),
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.star_rounded,
                              size: 18,
                              color: item.reviewCount > 0
                                  ? Colors.amber.shade700
                                  : colorScheme.outline,
                            ),
                            const SizedBox(width: 4),
                            if (item.reviewCount > 0) ...[
                              Text(
                                item.averageRating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '(${item.reviewCount} تقييم)',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ] else
                              Text(
                                'لا توجد تقييمات بعد',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (profile.description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  profile.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
              if (locationSummary.isNotEmpty ||
                  profile.workingHours.isNotEmpty) ...[
                const SizedBox(height: 10),
                if (locationSummary.isNotEmpty)
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          locationSummary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                if (profile.workingHours.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.access_time_outlined,
                        size: 16,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          profile.workingHours,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              if (item.activeRules.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: item.activeRules.take(2).map((rule) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer
                            .withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.card_giftcard_outlined,
                            size: 14,
                            color: colorScheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${rule.title} (${rule.rewardSummary})',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: colorScheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
              if (latestReview != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.format_quote_rounded,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'رأي ${latestReview.authorName}',
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          ...List.generate(
                            latestReview.rating,
                            (_) => Icon(
                              Icons.star_rounded,
                              size: 14,
                              color: Colors.amber.shade700,
                            ),
                          ),
                        ],
                      ),
                      if (latestReview.comment.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          latestReview.comment,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onOpenDetails,
                      icon: const Icon(Icons.reviews_outlined, size: 18),
                      label: const Text('التفاصيل والآراء'),
                    ),
                  ),
                  if (profile.hasLocation) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: onOpenLocation,
                        icon: const Icon(Icons.map_outlined, size: 18),
                        label: const Text('الموقع الجغرافي'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
