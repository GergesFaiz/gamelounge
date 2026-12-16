import 'dart:convert';

import 'package:gl_api/gl_api.dart';

export 'local_store_io.dart' if (dart.library.js_interop) 'local_store_web.dart' show openLocalStore;

/// Where the till keeps its state between runs. One writer, a few hundred records: one JSON document.
abstract class LocalStore {
  Future<Json?> read();

  /// Replaces the whole document; a crash leaves the old one or the new one, never half of either.
  Future<void> write(Json state);
}

/// For tests; copies through JSON like the real ones.
class MemoryLocalStore implements LocalStore {
  String? _text;
  var broken = false;

  @override
  Future<Json?> read() async => _text == null ? null : jsonDecode(_text!) as Json;

  @override
  Future<void> write(Json state) async {
    if (broken) throw const FormatException('disk full');
    _text = jsonEncode(state);
  }
}
