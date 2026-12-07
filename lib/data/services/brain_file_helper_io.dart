import 'dart:io';

Future<String?> saveOrDownloadJsonFile(String filename, String content) async {
  try {
    Directory? targetDir;
    if (Platform.isAndroid) {
      final dl = Directory('/storage/emulated/0/Download');
      if (await dl.exists()) {
        targetDir = dl;
      }
    }
    targetDir ??= Directory.systemTemp;
    final file = File('${targetDir.path}${Platform.pathSeparator}$filename');
    await file.writeAsString(content);
    return file.path;
  } catch (_) {
    return null;
  }
}

Future<String?> pickJsonFileContent() async {
  return null;
}
