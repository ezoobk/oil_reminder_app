import 'web_scanner_setup_stub.dart'
    if (dart.library.js_interop) 'web_scanner_setup_web.dart' as impl;

/// The web QR scanner must not depend on an outside site: browsers with the
/// built-in BarcodeDetector (Chrome, Edge on Android/macOS) need nothing;
/// the others use the ZXing library shipped with the app (web/vendor/).
void configureWebScanner() => impl.configureWebScanner();
