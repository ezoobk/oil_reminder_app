import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/services/customer_workshop_remote.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

class _Remote implements CustomerWorkshopRemote {
  final List<Object?> answers = [];
  final sent = <(String, int, String)>[];

  @override
  bool get isEnabled => true;

  @override
  Future<List<ServerWorkshopLink>> fetchLinks() async => const [];

  @override
  Future<void> respond(String linkId,
      {required bool approve, String reason = ''}) async {}

  @override
  Future<void> submitReview({
    required String workshopId,
    required int rating,
    required String comment,
  }) async {
    final a = answers.removeAt(0);
    if (a is Exception) throw a;
    sent.add((workshopId, rating, comment));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('offline reviews wait, the newest per workshop is sent once online',
      () async {
    const pending = PendingReviews();
    await pending.add('ws-1', 3, 'جيد');
    await pending.add('ws-1', 5, 'ممتاز'); // replaces the first
    await pending.add('ws-2', 4, '');

    final offline = _Remote()..answers.add(Exception('offline'));
    expect(await pending.flush(offline), 0);
    expect((await pending.read()).length, 2);

    final online = _Remote()
      ..answers.addAll([null, const PostgrestException(message: 'refused')]);
    expect(await pending.flush(online), 1);
    expect(online.sent.single, ('ws-1', 5, 'ممتاز'));
    // The refused one is dropped, not retried forever.
    expect(await pending.read(), isEmpty);
  });
}
