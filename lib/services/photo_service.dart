import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../config/supabase_config.dart';

/// Invoice and odometer photos in the private Storage bucket `car-photos`
/// (migration 0011). Each user writes and reads only their own folder.
class PhotoService {
  PhotoService._();

  static final PhotoService instance = PhotoService._();

  static const String bucket = 'car-photos';
  static const Duration _timeout = Duration(seconds: 30);

  SupabaseClient? get _client => SupabaseConfig.clientOrNull;

  /// Photos need an account on the server; local demo accounts have none.
  bool get isAvailable => _client?.auth.currentUser != null;

  /// Uploads a JPEG and returns its path in the bucket.
  Future<String> upload(Uint8List jpegBytes) async {
    final client = _client!;
    final uid = client.auth.currentUser!.id;
    final path = '$uid/${const Uuid().v4()}.jpg';
    await client.storage
        .from(bucket)
        .uploadBinary(
          path,
          jpegBytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        )
        .timeout(_timeout);
    return path;
  }

  /// A link valid for an hour, to show the photo.
  Future<String> signedUrl(String path) => _client!.storage
      .from(bucket)
      .createSignedUrl(path, 3600)
      .timeout(_timeout);
}
