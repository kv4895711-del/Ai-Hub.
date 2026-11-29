import 'dart:convert';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'builder_ai.dart';

/// Saved copy of the current Builder project (website code + short chat).
class BuilderSnapshot {
  final String html;
  final List<BuilderMessage> messages;

  const BuilderSnapshot({required this.html, required this.messages});

  bool get isEmpty => html.trim().isEmpty && messages.isEmpty;
}

/// Saves and loads the current Builder project as one small JSON file.
/// Uses the same folder where sqflite keeps databases, so no new package
/// is needed. All methods swallow errors: saving must never crash the app.
class BuilderStore {
  static const String _fileName = 'orbit_builder_current.json';

  static Future<File> _file() async {
    final dir = await getDatabasesPath();
    await Directory(dir).create(recursive: true);
    return File('$dir/$_fileName');
  }

  static Future<void> save({
    required String html,
    required List<BuilderMessage> messages,
  }) async {
    try {
      final f = await _file();
      final data = <String, dynamic>{
        'version': 1,
        'html': html,
        'messages': [
          for (final m in messages)
            <String, dynamic>{
              'user': m.isUser,
              'content': '${m.content}',
            },
        ],
      };
      await f.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // ignore
    }
  }

  static Future<BuilderSnapshot?> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return null;
      final raw = await f.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;

      final html = decoded['html'] is String ? decoded['html'] as String : '';
      final List<BuilderMessage> msgs = [];
      final list = decoded['messages'];
      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            final content = '${item['content'] ?? ''}';
            final isUser = item['user'] == true;
            msgs.add(
              isUser
                  ? BuilderMessage.user(content)
                  : BuilderMessage.assistant(content),
            );
          }
        }
      }
      final snap = BuilderSnapshot(html: html, messages: msgs);
      return snap.isEmpty ? null : snap;
    } catch (_) {
      return null;
    }
  }

  static Future<void> delete() async {
    try {
      final f = await _file();
      if (await f.exists()) await f.delete();
    } catch (_) {
      // ignore
    }
  }
}
