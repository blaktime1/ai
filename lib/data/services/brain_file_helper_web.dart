import 'dart:async';
import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<String?> saveOrDownloadJsonFile(String filename, String content) async {
  final blob = web.Blob(
    <JSAny>[content.toJS].toJS,
    web.BlobPropertyBag(type: 'application/json;charset=utf-8'),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = filename
    ..style.display = 'none';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
  return 'تم تنزيل الملف $filename في المتصفح ✅';
}

Future<String?> pickJsonFileContent() async {
  final completer = Completer<String?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.json,application/json';

  input.onChange.listen((_) async {
    try {
      final files = input.files;
      if (files == null || files.length == 0) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final file = files.item(0);
      if (file == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final jsText = await file.text().toDart;
      if (!completer.isCompleted) completer.complete(jsText.toDart);
    } catch (_) {
      if (!completer.isCompleted) completer.complete(null);
    }
  });

  input.click();
  return completer.future.timeout(
    const Duration(minutes: 2),
    onTimeout: () => null,
  );
}
