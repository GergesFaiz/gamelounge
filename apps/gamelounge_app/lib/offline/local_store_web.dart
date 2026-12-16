import 'dart:convert';

import 'package:gl_api/gl_api.dart';
import 'package:web/web.dart' as web;

import 'local_store.dart';

LocalStore openLocalStore() => _WebStore();

class _WebStore implements LocalStore {
  static const _key = 'gl.till';

  @override
  Future<Json?> read() async {
    final text = web.window.localStorage.getItem(_key);
    return text == null ? null : jsonDecode(text) as Json;
  }

  @override
  Future<void> write(Json state) async => web.window.localStorage.setItem(_key, jsonEncode(state));
}
