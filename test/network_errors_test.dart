import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/services/network_errors.dart';
import 'package:oil_reminder_app/services/remote_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a weak or missing connection gets one Arabic sentence', () {
    for (final e in <Object>[
      AuthRetryableFetchException(
          message:
              'ClientException with SocketException: Failed host lookup: \'x.supabase.co\' (OS Error: No address associated with hostname, errno = 7)'),
      const AuthException('ClientException: XMLHttpRequest error.'),
      TimeoutException('after 20s'),
      Exception('SocketException: Connection refused'),
      Exception('TypeError: Failed to fetch'),
      const PostgrestException(message: 'Connection timed out'),
    ]) {
      expect(NetworkErrors.isNetwork(e), isTrue, reason: '$e');
      expect(NetworkErrors.describe(e), NetworkErrors.message);
    }
    expect(NetworkErrors.message, isNot(contains('lookup')));
  });

  test('other failures are not called a network problem', () {
    expect(
        NetworkErrors.isNetwork(
            const AuthException('Invalid login credentials')),
        isFalse);
    expect(NetworkErrors.describe(StateError('x'), fallback: 'غيره'), 'غيره');
    expect(NetworkErrors.clean('لا توجد سيارة'), 'لا توجد سيارة');
    expect(
        NetworkErrors.clean('Failed host lookup: a.b'), NetworkErrors.message);
  });

  test('profile errors never show server text', () {
    expect(
        RemoteAuthService.profileErrorMessage('XX000', 'some internal error'),
        'تعذّر حفظ البيانات. حاول مرة أخرى.');
    expect(
        RemoteAuthService.profileErrorMessage(
            null, 'ClientException with SocketException: Failed host lookup'),
        NetworkErrors.message);
    expect(RemoteAuthService.profileErrorMessage('23505', ''),
        'هذا الرقم مسجّل لحساب آخر');
  });
}
