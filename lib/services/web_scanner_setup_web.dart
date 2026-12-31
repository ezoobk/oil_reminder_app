import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:mobile_scanner/mobile_scanner.dart';

/// Served from the app itself (web/vendor), Apache-2.0.
const String zxingScriptPath = 'vendor/zxing-library-0.23.0.min.js';

void configureWebScanner() {
  if (globalContext.has('BarcodeDetector')) return;
  final base = (globalContext['document'] as JSObject?)?['baseURI'];
  final url = Uri.parse(base is JSString ? base.toDart : Uri.base.toString())
      .resolve(zxingScriptPath)
      .toString();
  MobileScannerPlatform.instance
    ..setWebBarcodeReader(WebBarcodeReader.zxingJs)
    ..setBarcodeLibraryScriptUrl(url);
}
