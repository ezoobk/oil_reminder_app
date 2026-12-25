import 'package:flutter/material.dart';

import '../../../services/reminder_calculator.dart';
import '../../../theme/addad_theme.dart';
import '../models/workshop_models.dart';
import '../services/workshop_remote.dart' show LoyaltyCardSettings;

/// «بطاقة الولاء» — تحرير قواعد المكافآت كما في تصميم الهوية:
/// معاينة كما يراها الزبون، قواعد البطاقة، بطاقة لكل مكافأة، ثم «حفظ البطاقة».
/// التعديلات مسودّة محلية حتى يضغط صاحب الورشة «حفظ البطاقة».
class LoyaltyRulesScreen extends StatefulWidget {
  const LoyaltyRulesScreen({
    super.key,
    required this.workshop,
    required this.isOwner,
    required this.rules,
    required this.records,
    required this.onRulesChanged,
    required this.onCardSettingsChanged,
  });

  final WorkshopProfile workshop;
  final bool isOwner;
  final List<LoyaltyRule> rules;
  final List<WorkshopServiceRecord> records;
  final ValueChanged<List<LoyaltyRule>> onRulesChanged;
  final ValueChanged<LoyaltyCardSettings> onCardSettingsChanged;

  @override
  State<LoyaltyRulesScreen> createState() => _LoyaltyRulesScreenState();
}

class _RewardDraft {
  _RewardDraft.fromRule(LoyaltyRule rule, {bool isNew = false})
      : base = isNew ? null : rule,
        type = rule.rewardType,
        isRecurring = rule.isRecurring,
        isActive = rule.isActive,
        visits = TextEditingController(text: '${rule.requiredVisits}'),
        value = TextEditingController(text: _fmt(rule.discountValue)),
        gift = TextEditingController(text: rule.giftTitle);

  /// null للمكافأة الجديدة التي لم تُحفظ بعد.
  final LoyaltyRule? base;
  LoyaltyRewardType type;
  bool isRecurring;
  bool isActive;
  final TextEditingController visits;
  final TextEditingController value;
  final TextEditingController gift;

  static String _fmt(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  }

  int? get visitNumber {
    final n = int.tryParse(visits.text.trim());
    return n == null || n < 1 ? null : n;
  }

  double? get amount => double.tryParse(value.text.trim());

  String? get error {
    if (visitNumber == null) return 'رقم الزيارة: 1 فأكثر';
    if (type == LoyaltyRewardType.freeGift) {
      return gift.text.trim().isEmpty ? 'اكتب الهدية' : null;
    }
    final a = amount;
    if (a == null || a <= 0) return 'أدخل قيمة أكبر من صفر';
    if (type == LoyaltyRewardType.percentageDiscount && a > 100) {
      return 'النسبة لا تتجاوز 100%';
    }
    return null;
  }

  LoyaltyRule toRule(String workshopId, DateTime now) {
    final probe = LoyaltyRule(
      id: base?.id ??
          'rule-${now.microsecondsSinceEpoch}-${identityHashCode(this)}',
      workshopId: workshopId,
      title: '',
      requiredVisits: visitNumber ?? 1,
      isRecurring: isRecurring,
      rewardType: type,
      discountValue: type == LoyaltyRewardType.freeGift ? null : amount,
      giftTitle: type == LoyaltyRewardType.freeGift ? gift.text.trim() : '',
      isActive: isActive,
      createdAt: base?.createdAt ?? now,
    );
    return probe.copyWith(title: probe.rewardSummary);
  }

  /// ملخّص حيّ للعنوان والمعاينة، حتى قبل الحفظ.
  String get summary =>
      toRule('', DateTime.fromMillisecondsSinceEpoch(0)).rewardSummary;

  bool differsFrom(LoyaltyRule? r) {
    if (r == null) return true;
    final now = DateTime.fromMillisecondsSinceEpoch(0);
    final d = toRule(r.workshopId, now);
    return d.requiredVisits != r.requiredVisits ||
        d.isRecurring != r.isRecurring ||
        d.rewardType != r.rewardType ||
        d.discountValue != r.discountValue ||
        d.giftTitle != r.giftTitle ||
        d.isActive != r.isActive;
  }

  void dispose() {
    visits.dispose();
    value.dispose();
    gift.dispose();
  }
}

class _LoyaltyRulesScreenState extends State<LoyaltyRulesScreen> {
  final List<_RewardDraft> _drafts = [];
  bool _removedAny = false;
  late LoyaltyTrackingScope _scope;
  late bool _anyService;
  int? _expiryMonths;

  @override
  void initState() {
    super.initState();
    _resetDrafts();
    _resetSettings();
  }

  void _resetSettings() {
    _scope = widget.workshop.loyaltyTrackingScope;
    _anyService = widget.workshop.loyaltyAnyService;
    _expiryMonths = widget.workshop.loyaltyExpiryMonths;
  }

  bool get _settingsDirty =>
      _scope != widget.workshop.loyaltyTrackingScope ||
      _anyService != widget.workshop.loyaltyAnyService ||
      _expiryMonths != widget.workshop.loyaltyExpiryMonths;

  @override
  void didUpdateWidget(covariant LoyaltyRulesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // بعد الحفظ قد يعيد الخادم معرّفات جديدة: نعيد بناء المسودة ما لم تكن
    // هناك تعديلات لم تُحفظ.
    if (!identical(oldWidget.rules, widget.rules) && !_rulesDirty) {
      _resetDrafts();
    }
    if (!identical(oldWidget.workshop, widget.workshop) && !_settingsDirty) {
      _resetSettings();
    }
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    super.dispose();
  }

  void _resetDrafts() {
    for (final d in _drafts) {
      d.dispose();
    }
    _drafts
      ..clear()
      ..addAll(widget.rules.map(_RewardDraft.fromRule));
    _removedAny = false;
  }

  bool get _dirty => _rulesDirty || _settingsDirty;

  bool get _rulesDirty =>
      _removedAny ||
      _drafts.length != widget.rules.length ||
      _drafts.any((d) => d.differsFrom(d.base));

  void _addReward() {
    final now = DateTime.now();
    final draft = _RewardDraft.fromRule(
      LoyaltyRule(
        id: '',
        workshopId: widget.workshop.id,
        title: '',
        requiredVisits: _drafts.isEmpty ? 5 : 10,
        rewardType: _drafts.isEmpty
            ? LoyaltyRewardType.freeGift
            : LoyaltyRewardType.percentageDiscount,
        discountValue: _drafts.isEmpty ? null : 10,
        giftTitle: _drafts.isEmpty ? 'فلتر زيت مجاني' : '',
        createdAt: now,
      ),
      isNew: true,
    );
    setState(() => _drafts.add(draft));
  }

  void _removeReward(_RewardDraft d) {
    setState(() {
      _drafts.remove(d);
      if (d.base != null) _removedAny = true;
    });
    d.dispose();
  }

  void _save() {
    for (var i = 0; i < _drafts.length; i++) {
      final err = _drafts[i].error;
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('المكافأة ${i + 1}: $err'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
    }
    if (_settingsDirty) {
      widget.onCardSettingsChanged((
        scope: _scope,
        anyService: _anyService,
        expiryMonths: _expiryMonths,
      ));
    }
    if (!_rulesDirty) {
      _snack('حُفظت البطاقة');
      return;
    }
    final now = DateTime.now();
    final next = [for (final d in _drafts) d.toRule(widget.workshop.id, now)];
    widget.onRulesChanged(next);
    // تصبح المسودة هي الأساس؛ يُعاد بناؤها حين تصل القواعد المحفوظة.
    setState(() {
      for (final d in _drafts) {
        d.dispose();
      }
      _drafts
        ..clear()
        ..addAll(next.map(_RewardDraft.fromRule));
      _removedAny = false;
    });
    _snack('حُفظت البطاقة');
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final redeemed = widget.records.where((r) => r.hasAppliedReward).toList();
    final editable = widget.isOwner;

    return Scaffold(
      backgroundColor: AddadColors.surface,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            const Text(
              'بطاقة الولاء',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AddadColors.petrol,
              ),
            ),
            const SizedBox(height: 14),
            _Preview(
              shopName: widget.workshop.shopName,
              drafts: _drafts.where((d) => d.isActive).toList(),
            ),
            const SizedBox(height: 14),
            _Panel(
              children: [
                const _PanelTitle('قواعد البطاقة'),
                _Labeled(
                  label: 'نحتسب الزيارات',
                  child: _Segments<LoyaltyTrackingScope>(
                    values: LoyaltyTrackingScope.values,
                    selected: _scope,
                    label: (s) => s.shortLabel,
                    onChanged:
                        editable ? (v) => setState(() => _scope = v) : null,
                  ),
                ),
                _Labeled(
                  label: 'ما الذي يُعدّ زيارة؟',
                  child: _Segments<bool>(
                    values: const [false, true],
                    selected: _anyService,
                    label: (any) => any ? 'أي خدمة' : 'تغيير زيت فقط',
                    onChanged: editable
                        ? (v) => setState(() => _anyService = v)
                        : null,
                  ),
                ),
                _Labeled(
                  label: 'تسقط الزيارات بعد',
                  child: _Segments<int?>(
                    values: const [6, 12, null],
                    selected: _expiryMonths,
                    label: (m) => switch (m) {
                      null => 'لا تسقط',
                      12 => '12 شهراً',
                      _ => '$m أشهر',
                    },
                    onChanged: editable
                        ? (v) => setState(() => _expiryMonths = v)
                        : null,
                  ),
                ),
                Text(
                  [
                    _scope == LoyaltyTrackingScope.perCar
                        ? 'كل سيارة لها بطاقتها، حتى لو كانت لنفس الزبون.'
                        : 'تُجمع زيارات كل سيارات الزبون في بطاقة واحدة.',
                    _anyService
                        ? 'كل خدمة يسجّلها فريقك تُعدّ زيارة.'
                        : 'تُعدّ الزيارة عند تغيير الزيت فقط.',
                    _expiryMonths == null
                        ? 'الزيارات لا تسقط.'
                        : 'الزيارة الأقدم من ${_expiryMonths == 12 ? '12 شهراً' : '$_expiryMonths أشهر'} تسقط من البطاقة.',
                  ].join(' '),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AddadColors.inkMuted,
                    height: 1.6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_drafts.isEmpty)
              const _Panel(
                children: [
                  Text(
                    'لا توجد مكافآت بعد. أضف مكافأة مثل: «الزيارة الخامسة: فلتر زيت مجاني».',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AddadColors.inkMuted, height: 1.6),
                  ),
                ],
              ),
            for (final d in _drafts) ...[
              _RewardCard(
                key: ObjectKey(d),
                draft: d,
                editable: editable,
                onChanged: () => setState(() {}),
                onRemove: () => _removeReward(d),
              ),
              const SizedBox(height: 14),
            ],
            if (editable) ...[
              _DashedButton(
                label: _drafts.isEmpty
                    ? '+ أضف مكافأة'
                    : '+ مكافأة أخرى (مثال: كل 10 زيارات خصم 10%)',
                onPressed: _addReward,
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 56,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AddadColors.gold,
                    foregroundColor: AddadColors.petrol,
                    disabledBackgroundColor: AddadColors.border,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      fontFamily: AddadTheme.fontFamily,
                    ),
                  ),
                  onPressed: _dirty ? _save : null,
                  child: Text(_dirty ? 'حفظ البطاقة' : 'البطاقة محفوظة'),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'التعديل يسري على الزيارات القادمة، ولا ينقص تقدّم زبائنك الحاليين.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: AddadColors.inkMuted,
                  height: 1.6,
                ),
              ),
            ] else
              const Text(
                'صاحب الورشة وحده يعدّل البطاقة.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AddadColors.inkMuted),
              ),
            const SizedBox(height: 20),
            _Panel(
              children: [
                _PanelTitle('مكافآت صُرفت (${redeemed.length})'),
                if (redeemed.isEmpty)
                  const Text(
                    'لم تُصرف أي مكافأة بعد.',
                    style: TextStyle(color: AddadColors.inkMuted),
                  )
                else
                  for (final r in redeemed.take(15))
                    Row(
                      children: [
                        const Icon(
                          Icons.workspace_premium_outlined,
                          color: AddadColors.goldText,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.appliedRewardLabel,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${r.carSummary} · الزيارة ${r.visitNumber} · ${ReminderCalculator.formatArabicDate(r.servicedAt)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AddadColors.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.shopName, required this.drafts});

  final String shopName;
  final List<_RewardDraft> drafts;

  @override
  Widget build(BuildContext context) {
    final valid = drafts.where((d) => d.visitNumber != null).toList()
      ..sort((a, b) => a.visitNumber!.compareTo(b.visitNumber!));
    final first = valid.isEmpty ? null : valid.first;
    final slots = (first?.visitNumber ?? 5).clamp(1, 10);
    const filled = 2; // مثال لتقدّم زبون

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'هكذا يراها زبونك',
          style: TextStyle(fontSize: 12, color: AddadColors.inkMuted),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AddadColors.gold,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$shopName · بطاقة الولاء',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AddadColors.petrol,
                ),
              ),
              const SizedBox(height: 10),
              Semantics(
                label: '$slots خانات، الأخيرة مكافأة',
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (var i = 1; i <= slots; i++)
                      _Stamp(
                        number: i,
                        state: i == slots
                            ? _StampState.reward
                            : i <= filled
                                ? _StampState.done
                                : _StampState.empty,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                first == null
                    ? 'أضف مكافأة لتظهر هنا'
                    : [
                        for (final d in valid)
                          'الزيارة ${d.visitNumber}: ${d.summary}${d.isRecurring ? ' · تتكرر' : ''}',
                      ].join('\n'),
                style: const TextStyle(
                  fontSize: 13,
                  color: AddadColors.petrol,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _StampState { done, empty, reward }

class _Stamp extends StatelessWidget {
  const _Stamp({required this.number, required this.state});

  final int number;
  final _StampState state;

  @override
  Widget build(BuildContext context) {
    final decoration = switch (state) {
      _StampState.done => const BoxDecoration(
          color: AddadColors.petrol,
          shape: BoxShape.circle,
        ),
      _StampState.empty => BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AddadColors.petrol.withValues(alpha: 0.35),
            width: 2,
          ),
        ),
      _StampState.reward => const BoxDecoration(
          color: AddadColors.surface,
          shape: BoxShape.circle,
        ),
    };
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: decoration,
      child: state == _StampState.reward
          ? const Icon(
              Icons.card_giftcard_outlined,
              size: 20,
              color: AddadColors.petrol,
            )
          : Text(
              '$number',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: state == _StampState.done
                    ? AddadColors.gold
                    : AddadColors.petrol,
              ),
            ),
    );
  }
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({
    super.key,
    required this.draft,
    required this.editable,
    required this.onChanged,
    required this.onRemove,
  });

  final _RewardDraft draft;
  final bool editable;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final d = draft;
    final isGift = d.type == LoyaltyRewardType.freeGift;
    return _Panel(
      gap: 12,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'المكافأة: ${d.summary}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              d.isActive ? 'مفعّلة' : 'متوقفة',
              style: TextStyle(
                fontSize: 12,
                color:
                    d.isActive ? AddadColors.statusGood : AddadColors.inkMuted,
              ),
            ),
            Switch(
              value: d.isActive,
              onChanged: editable
                  ? (v) {
                      d.isActive = v;
                      onChanged();
                    }
                  : null,
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Labeled(
                label: 'تُمنح في الزيارة رقم',
                child: _Field(
                  controller: d.visits,
                  enabled: editable,
                  numeric: true,
                  bold: true,
                  onChanged: onChanged,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _Labeled(
                label: isGift
                    ? 'الهدية'
                    : d.type == LoyaltyRewardType.percentageDiscount
                        ? 'نسبة الخصم %'
                        : 'مبلغ الخصم (د.ل)',
                child: _Field(
                  controller: isGift ? d.gift : d.value,
                  enabled: editable,
                  numeric: !isGift,
                  onChanged: onChanged,
                ),
              ),
            ),
          ],
        ),
        _Labeled(
          label: 'نوع المكافأة',
          child: _Segments<LoyaltyRewardType>(
            values: LoyaltyRewardType.values,
            selected: d.type,
            label: (t) => switch (t) {
              LoyaltyRewardType.percentageDiscount => 'خصم %',
              LoyaltyRewardType.fixedDiscount => 'مبلغ ثابت',
              LoyaltyRewardType.freeGift => 'هدية / خدمة',
            },
            onChanged: editable
                ? (t) {
                    d.type = t;
                    onChanged();
                  }
                : null,
          ),
        ),
        _Labeled(
          label: 'بعد صرفها',
          child: _Segments<bool>(
            values: const [true, false],
            selected: d.isRecurring,
            label: (r) => r ? 'تبدأ البطاقة من جديد' : 'تُصرف مرة واحدة',
            onChanged: editable
                ? (r) {
                    d.isRecurring = r;
                    onChanged();
                  }
                : null,
          ),
        ),
        if (d.error != null)
          Text(
            d.error!,
            style: const TextStyle(
              fontSize: 12,
              color: AddadColors.statusLate,
            ),
          ),
        if (editable)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: onRemove,
              style: TextButton.styleFrom(
                foregroundColor: AddadColors.statusLate,
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('حذف المكافأة'),
            ),
          ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children, this.gap = 14});

  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AddadColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      );
}

class _Labeled extends StatelessWidget {
  const _Labeled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// مجموعة اختيار كما في التصميم: خلفية رمادية والخيار المحدد أبيض.
class _Segments<T> extends StatelessWidget {
  const _Segments({
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE3EAE8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: _segment(values[i])),
          ],
        ],
      ),
    );
  }

  Widget _segment(T value) {
    final on = value == selected;
    return Semantics(
      selected: on,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: Material(
        color: on ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onChanged == null || on ? null : () => onChanged!(value),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Text(
              label(value),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                color: on ? AddadColors.petrol : AddadColors.inkMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.enabled,
    required this.onChanged,
    this.numeric = false,
    this.bold = false,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool numeric;
  final bool bold;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: AddadColors.border),
    );
    return TextField(
      controller: controller,
      enabled: enabled,
      onChanged: (_) => onChanged(),
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        color: bold ? AddadColors.petrol : AddadColors.ink,
      ),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        border: border,
        enabledBorder: border,
        disabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: AddadColors.petrol, width: 1.5),
        ),
      ),
    );
  }
}

class _DashedButton extends StatelessWidget {
  const _DashedButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AddadColors.petrol,
          side: const BorderSide(color: Color(0xFF9FB0AE), width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            fontFamily: AddadTheme.fontFamily,
          ),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
