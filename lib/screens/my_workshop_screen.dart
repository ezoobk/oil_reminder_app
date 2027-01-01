import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:url_launcher/url_launcher.dart';

import '../features/workshop/models/workshop_models.dart';
import '../features/workshop/services/customer_workshop.dart';
import '../features/workshop/services/customer_workshop_remote.dart';
import '../features/workshop/services/workshop_storage_service.dart';
import '../models/oil_reminder_config.dart';
import '../models/user_settings.dart';
import '../services/analytics_service.dart';
import '../services/reminder_calculator.dart';
import '../theme/addad_theme.dart';
import '../widgets/car_qr_code_widget.dart';
import '../widgets/change_workshop_sheet.dart';

/// «ورشتي»: the customer's workshop, loyalty card and private review.
///
/// Replaces the old shops directory: the customer sees only the workshop that
/// services their car, never its competitors.
class MyWorkshopScreen extends StatefulWidget {
  const MyWorkshopScreen({
    super.key,
    required this.cars,
    required this.account,
    required this.selectedIndex,
    required this.onSelectedIndexChanged,
    this.onOpenHistory,
    this.workshopStorage,
    this.viewFor,
    this.onRespondToChange,
    this.reviewRemote,
    this.onCarUpdated,
  });

  final List<OilReminderConfig> cars;
  final UserAccount account;
  final int selectedIndex;
  final ValueChanged<int> onSelectedIndexChanged;
  final VoidCallback? onOpenHistory;
  final WorkshopStorageService? workshopStorage;

  /// What to show for a car; defaults to the car's local history.
  final CustomerWorkshopView Function(OilReminderConfig car)? viewFor;

  /// Answers a workshop's request to be linked (see [showChangeWorkshopSheet]).
  final Future<void> Function(
    ServerWorkshopLink pending,
    ChangeWorkshopDecision decision,
  )? onRespondToChange;

  /// Sends reviews to the server when enabled; otherwise they stay local.
  final CustomerWorkshopRemote? reviewRemote;

  /// Saves a car changed here (a renewed QR code).
  final ValueChanged<OilReminderConfig>? onCarUpdated;

  @override
  State<MyWorkshopScreen> createState() => _MyWorkshopScreenState();
}

class _MyWorkshopScreenState extends State<MyWorkshopScreen> {
  late final WorkshopStorageService _workshopStorage =
      widget.workshopStorage ?? WorkshopStorageService();

  String? _loadedForWorkshopId;
  WorkshopProfile? _profile;
  List<LoyaltyRule> _rules = const [];

  OilReminderConfig? get _car {
    if (widget.cars.isEmpty) return null;
    final i = widget.selectedIndex.clamp(0, widget.cars.length - 1);
    return widget.cars[i];
  }

  Future<void> _ensureLoaded(String workshopId) async {
    if (_loadedForWorkshopId == workshopId) return;
    _loadedForWorkshopId = workshopId;
    final profile = await _workshopStorage.loadWorkshopProfile(workshopId);
    final rules = await _workshopStorage.loadLoyaltyRules(workshopId);
    if (!mounted || _loadedForWorkshopId != workshopId) return;
    setState(() {
      _profile = profile;
      _rules = rules;
    });
  }

  Future<void> _reviewPending(
    ServerWorkshopLink pending,
    CustomerWorkshopView view,
  ) async {
    final decision = await showChangeWorkshopSheet(
      context,
      newWorkshopName: pending.workshop.shopName,
      current: view,
    );
    if (decision == null || widget.onRespondToChange == null) return;
    await widget.onRespondToChange!(pending, decision);
  }

  @override
  Widget build(BuildContext context) {
    final car = _car;
    final view = car == null
        ? const CustomerWorkshopView()
        : (widget.viewFor?.call(car) ??
            CustomerWorkshopView.resolve(car, null));
    final link = view.link;
    // Server data comes with the view; local mode reads the device.
    if (link != null && view.profile == null) _ensureLoaded(link.workshopId);
    final profile = view.profile ??
        (link != null && _profile?.id == link.workshopId ? _profile : null);
    final rules = view.rules ?? _rules;

    return Scaffold(
      appBar: AppBar(title: const Text('ورشتي')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (widget.cars.length > 1) ...[
              _CarChips(
                cars: widget.cars,
                selectedIndex: widget.selectedIndex,
                onSelected: widget.onSelectedIndexChanged,
              ),
              const SizedBox(height: 14),
            ],
            for (final pending in view.pending) ...[
              _PendingRequestBanner(
                workshopName: pending.workshop.shopName,
                onReview: () => _reviewPending(pending, view),
              ),
              const SizedBox(height: 14),
            ],
            if (car == null)
              const _NoCarState()
            else if (link == null)
              _NoWorkshopState(
                car: car,
                username: widget.account.username,
                onCarUpdated: widget.onCarUpdated,
              )
            else ...[
              _LoyaltyCard(
                link: link,
                car: car,
                visitCount: view.visitCount,
                progress: LoyaltyCardProgress.build(
                  rules: rules,
                  completedVisits: view.visitCount,
                ),
              ),
              const SizedBox(height: 14),
              _ContactCard(link: link, profile: profile),
              if (link.lastVisit != null) ...[
                const SizedBox(height: 14),
                _ReviewCard(
                  key: ValueKey('review-${link.workshopId}'),
                  link: link,
                  account: widget.account,
                  storage: _workshopStorage,
                  remote: widget.reviewRemote,
                ),
                const SizedBox(height: 14),
                _VisitsCard(
                  link: link,
                  onOpenHistory: widget.onOpenHistory,
                ),
              ],
              const SizedBox(height: 4),
              Center(
                child: TextButton(
                  onPressed: () => _showChangeWorkshopInfo(context),
                  style: TextButton.styleFrom(
                    foregroundColor:
                        Theme.of(context).colorScheme.onSurfaceVariant,
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('تغيير ورشتي'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showChangeWorkshopInfo(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final theme = Theme.of(context);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'كيف تغيّر ورشتك؟',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'اعرض رمز سيارتك في الورشة الجديدة. حين تمسحه، يصلك طلب '
                  'للموافقة، ولن يتغير شيء قبل أن تؤكد. تقدمك في بطاقة الولاء '
                  'الحالية لا ينتقل، وسجل صيانتك يبقى محفوظاً لديك.',
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.7),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('فهمت'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CarChips extends StatelessWidget {
  const _CarChips({
    required this.cars,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<OilReminderConfig> cars;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cars.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final scheme = Theme.of(context).colorScheme;
          final selected = i == selectedIndex;
          return ChoiceChip(
            label: Text(cars[i].carName),
            selected: selected,
            showCheckmark: false,
            selectedColor: scheme.primary,
            labelStyle: TextStyle(
              color: selected ? scheme.onPrimary : scheme.onSurface,
              fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
            ),
            side: selected ? BorderSide.none : null,
            onSelected: (_) => onSelected(i),
          );
        },
      ),
    );
  }
}

/// Gold loyalty card: stamps towards the nearest reward.
class _LoyaltyCard extends StatelessWidget {
  const _LoyaltyCard({
    required this.link,
    required this.car,
    required this.visitCount,
    required this.progress,
  });

  final CustomerWorkshopLink link;
  final OilReminderConfig car;
  final int visitCount;
  final LoyaltyCardProgress? progress;

  @override
  Widget build(BuildContext context) {
    const ink = AddadColors.petrol;
    final p = progress;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: AddadColors.gold,
        borderRadius: BorderRadius.circular(24),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: ink),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _WorkshopInitial(name: link.workshopName, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        link.workshopName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'بطاقة الولاء · ${car.carName}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (p == null)
              Text(
                visitCount == 0
                    ? 'تبدأ بطاقة الولاء مع أول تغييرة تسجّلها الورشة.'
                    : 'سجّلت ${arabicVisitCount(visitCount)} في هذه الورشة.',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              )
            else ...[
              _Stamps(slots: p.slots, filled: p.filled),
              const SizedBox(height: 14),
              Text.rich(
                TextSpan(
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w500),
                  children: [
                    TextSpan(
                      text: 'بقيت ${arabicVisitCount(p.remaining)} على ',
                    ),
                    TextSpan(
                      text: p.rule.rewardSummary,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              if (p.otherRule != null) ...[
                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(0x330E3B43)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'وأيضاً: ${p.otherRule!.isRecurring ? 'كل' : 'عند'} '
                        '${arabicVisitCount(p.otherRule!.requiredVisits)}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    Text(
                      p.otherRule!.rewardSummary,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _Stamps extends StatelessWidget {
  const _Stamps({required this.slots, required this.filled});

  final int slots;
  final int filled;

  @override
  Widget build(BuildContext context) {
    // Long cards (more than 8 visits) would not fit as stamps.
    if (slots > 8) {
      return Semantics(
        label: '$filled من $slots زيارات',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: slots == 0 ? 0 : filled / slots,
            minHeight: 12,
            color: AddadColors.petrol,
            backgroundColor: const Color(0x330E3B43),
          ),
        ),
      );
    }
    return Semantics(
      label: '$filled من $slots زيارات',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < slots; i++)
            _Stamp(
              done: i < filled,
              isReward: i == slots - 1,
            ),
        ],
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({required this.done, required this.isReward});

  final bool done;
  final bool isReward;

  @override
  Widget build(BuildContext context) {
    const size = 44.0;
    if (done) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: AddadColors.petrol,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check, color: AddadColors.gold, size: 22),
      );
    }
    if (isReward) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: AddadColors.surface,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.card_giftcard,
          color: AddadColors.petrol,
          size: 20,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x590E3B43), width: 2),
      ),
    );
  }
}

class _WorkshopInitial extends StatelessWidget {
  const _WorkshopInitial({required this.name, required this.size});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? 'و' : trimmed.characters.first;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AddadColors.petrol,
        borderRadius: BorderRadius.circular(size * 0.29),
      ),
      child: Text(
        initial,
        style: TextStyle(
          color: AddadColors.gold,
          fontSize: size * 0.44,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.link, required this.profile});

  final CustomerWorkshopLink link;
  final WorkshopProfile? profile;

  Future<void> _open(BuildContext context, Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تعذّر فتح الرابط على هذا الجهاز.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = profile;
    final place = [
      if (p != null && p.city.trim().isNotEmpty) p.city.trim(),
      if (p != null && p.address.trim().isNotEmpty) p.address.trim(),
    ].join(' · ');
    final hours = p?.workingHours.trim() ?? '';
    final phone = p?.phoneNumber.trim() ?? '';
    final maps = (p?.effectiveGoogleMapsUrl ?? '').isNotEmpty
        ? p!.effectiveGoogleMapsUrl
        : link.mapsUrl;

    final rows = <Widget>[
      if (place.isNotEmpty) _InfoRow(icon: Icons.place_outlined, text: place),
      if (hours.isNotEmpty) _InfoRow(icon: Icons.schedule, text: hours),
      if (phone.isNotEmpty)
        _InfoRow(
          icon: Icons.phone_outlined,
          text: phone,
          textDirection: TextDirection.ltr,
        ),
    ];

    if (rows.isEmpty && phone.isEmpty && maps.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              rows[i],
              if (i < rows.length - 1)
                Divider(height: 1, color: theme.colorScheme.outlineVariant),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (phone.isNotEmpty)
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: theme.colorScheme.onPrimary,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () =>
                          _open(context, Uri(scheme: 'tel', path: phone)),
                      icon: const Icon(Icons.call, size: 20),
                      label: const Text('اتصال'),
                    ),
                  ),
                if (phone.isNotEmpty && maps.isNotEmpty)
                  const SizedBox(width: 8),
                if (maps.isNotEmpty)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _open(context, Uri.parse(maps)),
                      icon: const Icon(Icons.directions_outlined, size: 20),
                      label: const Text('الاتجاهات'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.text,
    this.textDirection,
  });

  final IconData icon;
  final String text;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              textDirection: textDirection,
              // An LTR phone number still sits at the RTL row's start (right).
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// Private review: reaches the workshop and the admin only.
class _ReviewCard extends StatefulWidget {
  const _ReviewCard({
    super.key,
    required this.link,
    required this.account,
    required this.storage,
    this.remote,
  });

  final CustomerWorkshopLink link;
  final UserAccount account;
  final WorkshopStorageService storage;
  final CustomerWorkshopRemote? remote;

  @override
  State<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends State<_ReviewCard> {
  final TextEditingController _comment = TextEditingController();
  int _rating = 0;
  bool _sending = false;
  bool _sent = false;
  bool _queued = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر عدد النجوم أولاً.')),
      );
      return;
    }
    setState(() => _sending = true);
    final account = widget.account;
    final remote = widget.remote;
    if (remote != null && remote.isEnabled) {
      try {
        await remote.submitReview(
          workshopId: widget.link.workshopId,
          rating: _rating,
          comment: _comment.text.trim(),
        );
      } on PostgrestException {
        if (!mounted) return;
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لم يقبل الخادم الملاحظة.')),
        );
        return;
      } catch (_) {
        // No connection: keep it on the phone and send it later.
        await const PendingReviews().add(
          widget.link.workshopId,
          _rating,
          _comment.text.trim(),
        );
        _queued = true;
      }
    }
    await widget.storage.submitWorkshopReview(
      WorkshopReview(
        id: 'rev-${account.id}-${widget.link.workshopId}',
        workshopId: widget.link.workshopId,
        authorAccountId: account.id,
        authorUsername: account.username,
        authorName: account.profile.displayName,
        rating: _rating,
        comment: _comment.text.trim(),
        createdAt: DateTime.now(),
      ),
    );
    AnalyticsService.instance.trackReviewSubmitted(
      workshopId: widget.link.workshopId,
      rating: _rating,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _sent = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = widget.link.lastVisit!;
    final service = last.oilFilterChanged ? 'تغيير زيت وفلتر' : 'تغيير زيت';

    if (_sent) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.check_circle, color: AddadColors.statusGood),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _queued
                      ? 'حُفظت ملاحظتك على الهاتف، وستصل إلى ${widget.link.workshopName} عند عودة الاتصال.'
                      : 'وصلت ملاحظتك إلى ${widget.link.workshopName}. شكراً لك.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'كيف كانت آخر زيارة؟',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${ReminderCalculator.formatArabicDate(last.changedAt)} · $service',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    tooltip: i == 1 ? 'نجمة واحدة' : '$i نجوم',
                    iconSize: 34,
                    isSelected: i <= _rating,
                    onPressed: () => setState(() => _rating = i),
                    icon: const Icon(Icons.star_border_rounded),
                    selectedIcon: const Icon(
                      Icons.star_rounded,
                      color: AddadColors.gold,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              maxLines: 4,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'ملاحظتك للورشة',
                hintText: 'ما الذي أعجبك؟ وما الذي يمكن تحسينه؟',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'يصل إلى الورشة فقط',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: theme.colorScheme.primary,
                    foregroundColor: theme.colorScheme.onPrimary,
                    minimumSize: const Size(96, 46),
                  ),
                  onPressed: _sending ? null : _submit,
                  child: const Text('إرسال'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitsCard extends StatelessWidget {
  const _VisitsCard({required this.link, this.onOpenHistory});

  final CustomerWorkshopLink link;
  final VoidCallback? onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visits = link.visits;
    final shown = visits.take(5).toList();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 50,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'زياراتي هنا (${visits.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onOpenHistory != null)
                    TextButton(
                      onPressed: onOpenHistory,
                      child: const Text('السجل'),
                    ),
                ],
              ),
            ),
            for (var i = 0; i < shown.length; i++) ...[
              Divider(height: 1, color: theme.colorScheme.outlineVariant),
              SizedBox(
                height: 48,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${ReminderCalculator.formatArabicDate(shown[i].changedAt)}'
                        ' · ${ReminderCalculator.formatNumber(shown[i].odometerKm)} كم',
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      'الزيارة ${visits.length - i}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: i == 0
                            ? AddadColors.goldText
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A workshop scanned the car and asks to become its workshop.
class _PendingRequestBanner extends StatelessWidget {
  const _PendingRequestBanner({
    required this.workshopName,
    required this.onReview,
  });

  final String workshopName;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AddadColors.statusSoonBg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          const Icon(Icons.swap_horiz, color: AddadColors.statusSoonText),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '«$workshopName» تطلب ربط سيارتك بها',
              style: const TextStyle(
                color: AddadColors.statusSoonText,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onReview,
            style: TextButton.styleFrom(
              foregroundColor: AddadColors.statusSoonText,
              minimumSize: const Size(0, 44),
            ),
            child: const Text('مراجعة الطلب'),
          ),
        ],
      ),
    );
  }
}

class _NoWorkshopState extends StatelessWidget {
  const _NoWorkshopState({
    required this.car,
    required this.username,
    this.onCarUpdated,
  });

  final OilReminderConfig car;
  final String username;
  final ValueChanged<OilReminderConfig>? onCarUpdated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
        child: Column(
          children: [
            Icon(Icons.storefront_outlined,
                size: 48, color: theme.colorScheme.primary),
            const SizedBox(height: 12),
            Text(
              'سيارتك غير مربوطة بورشة بعد',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'عند تغيير الزيت القادم، اعرض رمز سيارتك على الورشة لتمسحه. '
              'تسجَّل التغييرة تلقائياً وتبدأ بطاقة الولاء.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => showCarQrCodeDialog(
                  context,
                  car: car,
                  username: username,
                  onCarUpdated: onCarUpdated,
                ),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('عرض رمز سيارتي'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoCarState extends StatelessWidget {
  const _NoCarState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Text(
        'أضف سيارتك أولاً من «سياراتي»، ثم اربطها بورشتك.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
