import 'dart:convert';
import 'dart:typed_data';
import 'package:share_plus/share_plus.dart';

Future<XFile> createCalendarXFile(String icsContent, String fileName) async {
  final bytes = Uint8List.fromList(utf8.encode(icsContent));
  return XFile.fromData(
    bytes,
    name: fileName,
    mimeType: 'text/calendar',
  );
}
