import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../services/reminder_calculator.dart';
import '../../../theme/addad_theme.dart';
import '../../../widgets/addad_brand.dart';
import '../models/workshop_models.dart';
import '../services/due_estimator.dart';
import '../services/loyalty_engine.dart';

/// A customer's name and phone, looked up by username.
typedef CustomerContact = ({String name, String phone});

/// Turns a Libyan number into the international form wa.me expects:
/// «0912345678» → «218912345678». Returns '' when nothing usable is left.
String whatsAppNumber(String phone) {
  var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00')) digits = digits.substring(2);
  if (digits.startsWith('0')) digits = '218${digits.substring(1)}';
  return digits.length >= 9 ? digits : '';
}

enum CustomersTab { due, all }

class WorkshopCustomersScreen extends StatefulWidget {
  const WorkshopCustomersScreen({
    super.key,
    required this.workshop,
    required this.rules,
    required this.records,
    required this.onQuickServiceForCustomer,
    this.contacts = const {},
    this.tab = CustomersTab.due,
    this.onTabChanged,
  });

  final WorkshopProfile workshop;
  final List<LoyaltyRule> rules;
  final List<WorkshopServiceRecord> records;
  final ValueChanged<CarQrData> onQuickServiceForCustomer;

  /// Keyed by lower-case username.
  final Map<String, CustomerContact> contacts;
  final CustomersTab tab;
  final ValueChanged<CustomersTab>? onTabChanged;

  @override
  State<WorkshopCustomersScreen> createState() =>
      _WorkshopCustomersScreenState();
}

class _WorkshopCustomersScreenState extends State<WorkshopCustomersScreen> {
  String _query = '';
  late CustomersTab _tab = widget.tab;

  @override
  void didUpdateWidget(covariant WorkshopCustomersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tab != oldWidget.tab) _tab = widget.tab;
  }

  void _setTab(CustomersTab tab) {
    setState(() => _tab = tab);
    widget.onTabChanged?.call(tab);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summaries = LoyaltyEngine.buildCustomerSummaries(
      records: widget.records,
      rules: widget.rules,
      scope: widget.workshop.loyaltyTrackingScope,
      anyService: widget.workshop.loyaltyAnyService,
      expiryMonths: widget.workshop.loyaltyExpiryMonths,
    );
    final due = DueEstimator.dueThisWeek(
      summaries: summaries,
      records: widget.records,
    );

    final q = _query.trim().toLowerCase();
    final all = [
      for (final s in summaries)
        if (q.isEmpty ||
            s.carSummary.toLowerCase().contains(q) ||
            s.plateNumber.toLowerCase().contains(q) ||
            s.carCode.toLowerCase().contains(q) ||
            s.customerUsername.toLowerCase().contains(q) ||
            (widget.contacts[s.customerUsername.toLowerCase()]?.name ?? '')
                .toLowerCase()
                .contains(q))
          (
            s,
            DueEstimator.estimate(
              DueEstimator.recordsForCar(widget.records, s),
            ),
          ),
    ];
    final shown = _tab == CustomersTab.due ? due : all;

    return Scaffold(
      appBar: AppBar(title: const Text('الزبائن')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _Tabs(
              tab: _tab,
              dueCount: due.length,
              allCount: summaries.length,
              onChanged: _setTab,
            ),
            const SizedBox(height: 12),
            if (_tab == CustomersTab.due)
              Text(
                'زبائن اقترب موعد تغيير الزيت عندهم بحسب آخر زياراتهم لك. '
                'ذكّرهم قبل أن يذهبوا لغيرك.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.6,
                ),
              )
            else
              TextField(
                decoration: const InputDecoration(
                  hintText: 'ابحث بالاسم أو السيارة أو اللوحة أو الكود',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  summaries.isEmpty
                      ? 'لا يوجد زبائن بعد. امسح كود سيارة أول زبون من الرئيسية.'
                      : _tab == CustomersTab.due
                          ? 'لا أحد مستحق هذا الأسبوع.'
                          : 'لا توجد نتائج مطابقة للبحث.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final (s, e) in shown) ...[
                _CustomerCard(
                  summary: s,
                  estimate: e,
                  contact: widget.contacts[s.customerUsername.toLowerCase()],
                  workshopName: widget.workshop.shopName,
                  onQuickService: () => widget.onQuickServiceForCustomer(
                    CarQrData(
                      code: s.carCode,
                      username: s.customerUsername,
                      carId: s.carId,
                      plate: s.plateNumber,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.tab,
    required this.dueCount,
    required this.allCount,
    required this.onChanged,
  });

  final CustomersTab tab;
  final int dueCount;
  final int allCount;
  final ValueChanged<CustomersTab> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    Widget item(CustomersTab t, String label) {
      final active = t == tab;
      return Expanded(
        child: Semantics(
          selected: active,
          button: true,
          child: GestureDetector(
            onTap: () => onChanged(t),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active
                    ? (light ? Colors.white : theme.colorScheme.surface)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11),
                boxShadow: active
                    ? const [
                        BoxShadow(
                          color: Color(0x1F0E3B43),
                          offset: Offset(0, 1),
                          blurRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: light
            ? const Color(0xFFE3EAE8)
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          item(CustomersTab.due, 'مستحقون هذا الأسبوع ($dueCount)'),
          const SizedBox(width: 4),
          item(CustomersTab.all, 'كل الزبائن ($allCount)'),
        ],
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({
    required this.summary,
    required this.estimate,
    required this.contact,
    required this.workshopName,
    required this.onQuickService,
  });

  final WorkshopCustomerSummary summary;
  final DueEstimate? estimate;
  final CustomerContact? contact;
  final String workshopName;
  final VoidCallback onQuickService;

  Future<void> _launch(BuildContext context, Uri uri) async {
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

  /// The due pill: «بعد 438 كم»، «متأخر 5 أيام»، or «بالتاريخ: 13 ديسمبر».
  static (String, Color, Color)? _duePill(DueEstimate? e) {
    if (e == null) return null;
    if (e.isOverdue) {
      return (
        'متأخر ${arabicDays(e.daysUntilDue)}',
        AddadColors.statusLateBg,
        const Color(0xFF9C1F18),
      );
    }
    final soon = e.isDueThisWeek;
    final bg = soon ? AddadColors.statusSoonBg : const Color(0xFFEEF2F1);
    final fg = soon ? AddadColors.statusSoonText : const Color(0xFF3E5254);
    if (e.basis == DueBasis.mileage && (e.kmRemaining ?? 0) > 0) {
      return (
        'بعد ${ReminderCalculator.formatNumber(e.kmRemaining!)} كم',
        bg,
        fg,
      );
    }
    // «13 ديسمبر» without the year.
    final parts = ReminderCalculator.formatArabicDate(e.dueDate).split(' ');
    final dayMonth = parts.length >= 2 ? '${parts[0]} ${parts[1]}' : '';
    return ('بالتاريخ: $dayMonth', bg, fg);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final name = contact?.name.trim() ?? '';
    final firstName = name.isEmpty ? '' : name.split(' ').first;
    final phone = contact?.phone.trim() ?? '';
    final wa = whatsAppNumber(phone);
    final title = name.isEmpty
        ? summary.carSummary
        : '$firstName · ${summary.carSummary}';
    final subtitle = [
      if (summary.plateNumber.isNotEmpty) 'اللوحة ${summary.plateNumber}',
      'آخر زيارة ${ReminderCalculator.formatArabicDate(summary.lastVisitAt)}',
      if (estimate != null && !estimate!.drivingKnown) 'لم يُحدّث العداد',
    ].join(' · ');
    final pill = _duePill(estimate);

    final eval = summary.evaluation;
    final rule = eval.nextRule;
    final remaining = eval.visitsUntilNextRule;
    String? loyaltyText;
    double? loyaltyValue;
    if (eval.hasEarnedReward) {
      loyaltyText = 'المكافأة في الزيارة القادمة';
      loyaltyValue = 1;
    } else if (rule != null && remaining != null) {
      final done = rule.requiredVisits - remaining;
      loyaltyText = 'الولاء $done من ${rule.requiredVisits}';
      loyaltyValue = done / rule.requiredVisits;
    }

    final message = Uri.encodeComponent(
      'مرحباً${firstName.isEmpty ? '' : ' $firstName'}، '
      'اقترب موعد تغيير زيت ${summary.carSummary}. '
      'ننتظرك في $workshopName.',
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.light
            ? Colors.white
            : theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
              if (pill != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: pill.$2,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    pill.$1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: pill.$3,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (loyaltyText != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: loyaltyValue,
                      minHeight: 6,
                      color: AddadColors.gold,
                      backgroundColor: AddadColors.goldBg,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  loyaltyText,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF7A5108),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (phone.isNotEmpty) ...[
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () =>
                        _launch(context, Uri(scheme: 'tel', path: phone)),
                    icon: const Icon(Icons.call, size: 18),
                    label: const Text('اتصال'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (wa.isNotEmpty) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => _launch(
                      context,
                      Uri.parse('https://wa.me/$wa?text=$message'),
                    ),
                    icon: const Icon(Icons.chat_outlined, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('رسالة واتساب'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (phone.isEmpty) const Spacer(),
              Tooltip(
                message: 'تسجيل تغييرة لهذه السيارة',
                child: TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: onQuickService,
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  label: const Text('تغييرة'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
