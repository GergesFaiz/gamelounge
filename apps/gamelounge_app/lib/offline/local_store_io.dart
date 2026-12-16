import 'dart:convert';
import 'dart:io';

import 'package:gl_api/gl_api.dart';
import 'package:path_provider/path_provider.dart';

import 'local_store.dart';

LocalStore openLocalStore() => FileLocalStore(() async => File('${(await getApplicationSupportDirectory()).path}/till.json'));

class FileLocalStore implements LocalStore {
  FileLocalStore(this._locate);

  final Future<File> Function() _locate;

  @override
  Future<Json?> read() async {
    final file = await _locate();
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString()) as Json;
    } on FormatException {
      // Keep the unreadable file for recovery, and say so: it may hold actions the server never saw.
      await file.rename('${file.path}.bad-${DateTime.now().millisecondsSinceEpoch}');
      return <String, dynamic>{'lost': true};
    }
  }

  @override
  Future<void> write(Json state) async {
    final file = await _locate();
    await file.parent.create(recursive: true);
    final next = File('${file.path}.tmp');
    await next.writeAsString(jsonEncode(state), flush: true);
    await next.rename(file.path);
  }
}
