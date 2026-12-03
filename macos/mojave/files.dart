import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

// lib/platform/files.dart for file_picker 11, which the Mac app (built for
// Mojave) uses; macos/mojave/prepare.sh copies it over that file.

/// A file the user picks (an image, or a file with one of [extensions]);
/// its path, or null if they don't pick one.
Future<String?> pickFilePath({
  FileType type = FileType.any,
  List<String>? extensions,
}) async {
  final picked = await FilePicker.pickFiles(
    type: type,
    allowedExtensions: extensions,
  );
  final files = picked?.files ?? const <PlatformFile>[];
  return files.isEmpty ? null : files.first.path;
}

/// Saves [bytes] where the user chooses, as [fileName]; false if they
/// don't choose a place. (On macOS this file_picker writes the bytes.)
Future<bool> saveFileAs({
  required String title,
  required String fileName,
  required String mimeType,
  required Uint8List bytes,
}) async =>
    await FilePicker.saveFile(
      dialogTitle: title,
      fileName: fileName,
      bytes: bytes,
    ) !=
    null;
