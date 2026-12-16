import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<XFile> createCalendarXFile(String icsContent, String fileName) async {
  final tempDir = await getTemporaryDirectory();
  final file = File('${tempDir.path}/$fileName');
  await file.writeAsString(icsContent, flush: true);
  return XFile(file.path, mimeType: 'text/calendar');
}
