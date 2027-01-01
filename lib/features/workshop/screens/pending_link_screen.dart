import 'package:flutter/material.dart';

import '../../../theme/addad_theme.dart';
import '../models/workshop_models.dart';

/// Shown to the workshop after recording a change for a car that belongs to
/// another workshop: the change is saved, and the visit counts once the
/// customer approves. The other workshop's name is never shown.
class PendingLinkScreen extends StatelessWidget {
  const PendingLinkScreen({super.key, required this.record});

  final WorkshopServiceRecord record;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final t = record.servicedAt;
    final now = DateTime.now();
    final time = '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}';
    final car = [
      if (record.plateNumber.isNotEmpty) 'اللوحة ${record.plateNumber}',
    ].join(' · ');

    Widget step(String title, {String? body, required bool done}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? AddadColors.statusSoonText : null,
                  border: done
                      ? null
                      : Border.all(color: AddadColors.statusSoonText, width: 2),
                ),
                child: done
                    ? const Icon(Icons.check, size: 16, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: done ? FontWeight.w400 : FontWeight.w600,
                        color: AddadColors.statusSoonText,
                      ),
                    ),
                    if (body != null)
                      Text(
                        body,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AddadColors.statusSoonText,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );

    Widget outcome(Color dot, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text,
                    style: const TextStyle(fontSize: 13, height: 1.6)),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('سيارة جديدة عليك')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(
              record.carSummary,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            if (car.isNotEmpty)
              Text(car, style: TextStyle(fontSize: 13, color: muted)),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AddadColors.statusSoonBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'بانتظار موافقة الزبون',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AddadColors.statusSoonText,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'هذه السيارة مرتبطة بورشة أخرى. ظهر للزبون طلب لنقلها '
                      'إليك، ولن يتم النقل إلا بموافقته.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.6,
                        color: AddadColors.statusSoonText,
                      ),
                    ),
                    const SizedBox(height: 14),
                    step('مسحت رمز السيارة · $time', done: true),
                    step(
                      'حُفظت التغييرة في سجل سيارته · '
                      '${t.day}/${t.month}',
                      done: true,
                    ),
                    step(
                      'موافقة الزبون',
                      body: 'اطلب منه فتح «عدّاد» الآن والضغط على '
                          '«متابعة التغيير».',
                      done: false,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            outcome(
              AddadColors.statusGood,
              'إن وافق: يصبح زبونك، وتُحتسب هذه الزيارة الأولى في بطاقته لديك.',
            ),
            outcome(
              muted,
              'إن رفض: تبقى التغييرة في سجله، ولا يظهر في قائمة زبائنك.',
            ),
            const SizedBox(height: 6),
            Text(
              'لا نعرض لك اسم الورشة السابقة، كما لا نعرض اسمك لغيرك.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: theme.colorScheme.onPrimary,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }
}
