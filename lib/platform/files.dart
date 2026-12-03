import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

// Choosing and saving files, in one place: the Mac app is built with an
// older file_picker, whose calls differ, and swaps this file for
// macos/mojave/files.dart (see macos/mojave/prepare.sh).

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
  return picked.isEmpty ? null : picked.first.path;
}

/// Saves [bytes] where the user chooses, as [fileName]; false if they
/// don't choose a place.
Future<bool> saveFileAs({
  required String title,
  required String fileName,
  required String mimeType,
  required Uint8List bytes,
}) async =>
    await FilePicker.saveFile(
      dialogTitle: title,
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
    ) !=
    null;
