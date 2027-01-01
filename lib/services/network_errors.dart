import 'dart:async';

/// Turns a failed server call into words for the screen. A weak or missing
/// connection («Failed host lookup», socket, timeout, «Failed to fetch» on
/// the web) always gets the same Arabic sentence; technical text never
/// reaches the user.
class NetworkErrors {
  const NetworkErrors._();

  static const String message =
      'الاتصال بالإنترنت ضعيف أو غير متاح. تحقق من الشبكة ثم حاول مرة أخرى.';

  static const String generic = 'تعذّر إتمام العملية. حاول مرة أخرى.';

  static final RegExp _network = RegExp(
    r'failed host lookup|socketexception|clientexception|connection (refused|reset|closed|failed|timed out|abort)|'
    r'network is unreachable|no address associated|timed? ?out|timeoutexception|'
    r'failed to fetch|networkerror|xmlhttprequest|load failed|handshakeexception|'
    r'software caused connection abort|os error|errno',
    caseSensitive: false,
  );

  /// True for a lost, refused or timed-out connection.
  static bool isNetwork(Object? error) {
    if (error == null) return false;
    if (error is TimeoutException) return true;
    final type = error.runtimeType.toString();
    if (type.contains('Socket') ||
        type.contains('ClientException') ||
        type.contains('RetryableFetch') ||
        type.contains('Handshake')) {
      return true;
    }
    return _network.hasMatch(error.toString());
  }

  /// [message] for a connection problem, otherwise [fallback].
  static String describe(Object? error, {String fallback = generic}) =>
      isNetwork(error) ? message : fallback;

  /// Text from the server that may be a raw network error: the Arabic
  /// sentence then, the text itself otherwise.
  static String clean(String text, {String fallback = generic}) =>
      _network.hasMatch(text)
          ? message
          : (text.trim().isEmpty ? fallback : text);
}
