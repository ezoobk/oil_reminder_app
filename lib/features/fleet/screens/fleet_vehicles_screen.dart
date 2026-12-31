import 'package:flutter/material.dart';

import '../../../models/oil_reminder_config.dart';
import '../../../theme/addad_theme.dart';
import '../../../widgets/addad_brand.dart';
import '../services/fleet_status.dart';

enum _Filter { attention, all, stale }

/// The fleet's home: every vehicle, the ones that need the manager first.
class FleetVehiclesScreen extends StatefulWidget {
  const FleetVehiclesScreen({
    super.key,
    required this.cars,
    required this.companyName,
    required this.onOpenVehicle,
    required this.onAddVehicle,
    this.now,
  });

  final List<OilReminderConfig> cars;
  final String companyName;
  final ValueChanged<OilReminderConfig> onOpenVehicle;

  /// Null while the fleet is suspended: no new vehicles.
  final VoidCallback? onAddVehicle;

  /// Fixed in tests.
  final DateTime? now;

  @override
  State<FleetVehiclesScreen> createState() => _FleetVehiclesScreenState();
}

class _FleetVehiclesScreenState extends State<FleetVehiclesScreen> {
  _Filter? _filter;
  String _query = '';

  /// A department or branch, or null for all.
  String? _group;

  @override
  Widget build(BuildContext context) {
    final all =
        FleetVehicleStatus.sortedByAttention(widget.cars, now: widget.now);
    final attention = all.where((s) => s.level.needsAttention).toList();
    final stale = all.where((s) => s.level == FleetVehicleLevel.stale).toList();
    // Opens on «تحتاج انتباهاً» while there is something to look at.
    final filter =
        _filter ?? (attention.isEmpty ? _Filter.all : _Filter.attention);
    final groups = {
      for (final s in all)
        if ((s.car.groupLabel ?? '').trim().isNotEmpty)
          s.car.groupLabel!.trim(),
    }.toList()
      ..sort();
    final group = groups.contains(_group) ? _group : null;
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final s in switch (filter) {
        _Filter.attention => attention,
        _Filter.all => all,
        _Filter.stale => stale,
      })
        if ((group == null || s.car.groupLabel?.trim() == group) &&
            (q.isEmpty ||
                (s.car.groupLabel ?? '').toLowerCase().contains(q) ||
                s.car.carName.toLowerCase().contains(q) ||
                s.car.plateNumber.toLowerCase().contains(q) ||
                s.car.makeModelYearSummary.toLowerCase().contains(q)))
          s,
    ];

    return Scaffold(
      floatingActionButton: all.isEmpty || widget.onAddVehicle == null
          ? null
          : FloatingActionButton.extended(
              onPressed: widget.onAddVehicle,
              backgroundColor: AddadColors.gold,
              foregroundColor: AddadColors.petrol,
              icon: const Icon(Icons.add),
              label: const Text('إضافة مركبة'),
            ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              color: AddadColors.petrol,
              padding: EdgeInsets.fromLTRB(
                  16, MediaQuery.paddingOf(context).top + 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const AddadLogo(
                        size: 28,
                        arcColor: AddadColors.surface,
                        dropColor: AddadColors.gold,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.companyName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AddadColors.surface,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const Text(
                              'عدّاد للأساطيل',
                              style: TextStyle(
                                  color: Color(0xFF9FB8B6), fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${all.length} مركبة',
                        style: const TextStyle(
                            color: Color(0xFFC9D8D6), fontSize: 13),
                      ),
                    ],
                  ),
                  if (all.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    TextField(
                      onChanged: (v) => setState(() => _query = v),
                      style: const TextStyle(color: AddadColors.surface),
                      cursorColor: AddadColors.gold,
                      decoration: InputDecoration(
                        hintText: 'ابحث بالاسم أو رقم اللوحة',
                        hintStyle: const TextStyle(color: Color(0xFFC9D8D6)),
                        prefixIcon:
                            const Icon(Icons.search, color: Color(0xFFC9D8D6)),
                        filled: true,
                        fillColor: const Color(0x1AF3F6F5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: AddadColors.gold),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (all.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _Empty(onAdd: widget.onAddVehicle),
            )
          else ...[
            SliverToBoxAdapter(
              child: SizedBox(
                height: 64,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  children: [
                    for (final (f, label) in [
                      (
                        _Filter.attention,
                        'تحتاج انتباهاً (${attention.length})'
                      ),
                      (_Filter.all, 'الكل (${all.length})'),
                      (_Filter.stale, 'عداد قديم (${stale.length})'),
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: filter == f,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (groups.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: DropdownButton<String?>(
                      value: group,
                      hint: const Text('كل الأقسام'),
                      borderRadius: BorderRadius.circular(14),
                      underline: const SizedBox.shrink(),
                      icon: const Icon(Icons.account_tree_outlined, size: 18),
                      items: [
                        const DropdownMenuItem(
                            value: null, child: Text('كل الأقسام')),
                        for (final g in groups)
                          DropdownMenuItem(value: g, child: Text(g)),
                      ],
                      onChanged: (g) => setState(() => _group = g),
                    ),
                  ),
                ),
              ),
            if (shown.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    q.isNotEmpty
                        ? 'لا توجد مركبة بهذا الاسم أو الرقم.'
                        : filter == _Filter.attention
                            ? 'كل المركبات سليمة الآن.'
                            : 'لا توجد مركبات هنا.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AddadColors.inkMuted),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              sliver: SliverList.separated(
                itemCount: shown.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) => FleetVehicleRow(
                  status: shown[i],
                  onTap: () => widget.onOpenVehicle(shown[i].car),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One vehicle in the list: a coloured edge, its name, why and the reading.
class FleetVehicleRow extends StatelessWidget {
  const FleetVehicleRow({super.key, required this.status, required this.onTap});

  final FleetVehicleStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final car = status.car;
    final level = status.level;
    final theme = Theme.of(context);
    final group = (car.groupLabel ?? '').trim();
    final plate = [
      if (group.isNotEmpty) group,
      if (car.plateNumber.trim().isNotEmpty)
        'لوحة ${plateText(car.plateNumber)}',
    ].map((p) => '$p · ').join();
    return Material(
      color: theme.colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: level.color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              car.carName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FleetLevelChip(level: level),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$plate${status.reason}',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        status.reading,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FleetLevelChip extends StatelessWidget {
  const FleetLevelChip({super.key, required this.level});

  final FleetVehicleLevel level;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: level.background,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          level.label,
          style: TextStyle(
            color: level.color,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});

  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.local_shipping_outlined,
                size: 56, color: AddadColors.petrol),
            const SizedBox(height: 14),
            const Text(
              'أضف مركبات شركتك',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'لكل مركبة: العداد، وموعد تغيير الزيت، وانتهاء التأمين والفحص والدمغة، ومصاريفها. '
              'تظهر هنا المركبات التي تحتاج انتباهك أولاً.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AddadColors.inkMuted, height: 1.6),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('إضافة أول مركبة'),
            ),
          ],
        ),
      );
}
