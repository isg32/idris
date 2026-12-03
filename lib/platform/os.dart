import 'dart:io';

/// Linux or macOS: the desktop app, which finds streams with the NewPipe
/// helper (`DesktopExtractor`), plays through libmpv, reads music from
/// folders on disk and updates itself by replacing its own file.
bool get isDesktop => Platform.isLinux || Platform.isMacOS;
