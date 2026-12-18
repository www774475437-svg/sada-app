import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';

/// The lessons he keeps on the phone to hear with no network.
class Downloads extends ChangeNotifier {
  Downloads._();
  static final Downloads I = Downloads._();

  final Map<int, Map<String, dynamic>> items = {}; // src → {sid, n, m, t, who, size, file, at}
  final Map<int, double> busy = {}; // src → how much has come, 0..1 (-1 when the size is not known)
  final Set<int> _stop = {};
  String _dir = '';
  late SharedPreferences _p;
  bool get can => !kIsWeb;

  Future<void> load() async {
    if (kIsWeb) return;
    try {
      _p = await SharedPreferences.getInstance();
      final d = Directory('${(await getApplicationSupportDirectory()).path}/lessons');
      if (!d.existsSync()) d.createSync(recursive: true);
      _dir = d.path;
      (jsonDecode(_p.getString('downloads') ?? '{}') as Map<String, dynamic>).forEach((k, v) {
        final m = Map<String, dynamic>.from(v as Map);
        if (File('$_dir/${m['file']}').existsSync()) items[int.parse(k)] = m;
      });
      // what was left half-way by a closed app
      for (final f in d.listSync()) {
        if (f.path.endsWith('.part')) {
          try {
            f.deleteSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  void _keep() {
    _p.setString('downloads', jsonEncode(items.map((k, v) => MapEntry('$k', v))));
    notifyListeners();
  }

  bool has(int src) => items.containsKey(src);

  /// The file of the lesson on the phone, when it is there.
  String? pathOf(int src) {
    final m = items[src];
    if (m == null || _dir.isEmpty) return null;
    final f = '$_dir/${m['file']}';
    return File(f).existsSync() ? f : null;
  }

  int get bytes => items.values.fold(0, (a, m) => a + ((m['size'] as num?)?.toInt() ?? 0));

  static String size(int b) {
    if (b >= 1024 * 1024 * 1024) return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(1)} جيجا';
    if (b >= 1024 * 1024) return '${(b / (1024 * 1024)).toStringAsFixed(b >= 100 * 1024 * 1024 ? 0 : 1)} ميجا';
    return '${(b / 1024).ceil()} كيلو';
  }

  static const _ext = {'audio/mpeg': 'mp3', 'audio/mp4': 'm4a', 'audio/aac': 'aac', 'audio/ogg': 'ogg', 'audio/wav': 'wav', 'audio/x-wav': 'wav', 'audio/amr': 'amr', 'audio/3gpp': '3gp'};

  /// Brings the lesson to the phone. Returns null when it is kept, or a short reason when it is not.
  Future<String?> fetch(Lesson l, Series s) async {
    if (kIsWeb) return 'التنزيل يعمل في تطبيق الجوال.';
    if (!l.playable) return 'هذا الدرس يُضاف إلى التطبيق قريبًا.';
    if (has(l.src)) return null;
    if (busy.containsKey(l.src)) return null;
    if (_dir.isEmpty) return 'تعذّر الوصول إلى مساحة الجوال.';
    busy[l.src] = 0;
    _stop.remove(l.src);
    notifyListeners();
    final part = File('$_dir/${l.src}.part');
    final client = http.Client();
    IOSink? out;
    try {
      final r = await client.send(http.Request('GET', Uri.parse(l.audioUrl))).timeout(const Duration(seconds: 40));
      if (r.statusCode == 413) return 'هذا الدرس أكبر من أن يُنزَّل الآن.';
      if (r.statusCode != 200) return 'تعذّر تنزيل الدرس الآن. جرّب بعد قليل.';
      final total = r.contentLength ?? 0;
      final type = (r.headers['content-type'] ?? '').split(';').first.trim();
      out = part.openWrite();
      var got = 0, shown = 0.0;
      await for (final chunk in r.stream.timeout(const Duration(seconds: 60))) {
        if (_stop.contains(l.src)) throw const _Stopped();
        out.add(chunk);
        got += chunk.length;
        final now = total > 0 ? got / total : -1.0;
        if (total <= 0 || now - shown >= 0.02) {
          shown = now;
          busy[l.src] = now;
          notifyListeners();
        }
      }
      await out.flush();
      await out.close();
      out = null;
      if (got < 1024) return 'تعذّر تنزيل الدرس الآن. جرّب بعد قليل.';
      final name = '${l.src}.${_ext[type] ?? 'mp3'}';
      await part.rename('$_dir/$name');
      items[l.src] = {
        'sid': s.sid,
        'n': l.number,
        'm': l.msg,
        't': l.number != null ? '${s.name} - ${l.label(s.name)}' : (l.title.isEmpty ? s.name : l.title),
        'who': s.who,
        'size': got,
        'file': name,
        'at': DateTime.now().millisecondsSinceEpoch,
      };
      _keep();
      return null;
    } on _Stopped {
      return '';
    } catch (_) {
      return 'انقطع التنزيل. تأكد من اتصال الشبكة.';
    } finally {
      try {
        await out?.close();
      } catch (_) {}
      client.close();
      busy.remove(l.src);
      _stop.remove(l.src);
      if (part.existsSync()) {
        try {
          part.deleteSync();
        } catch (_) {}
      }
      notifyListeners();
    }
  }

  void cancel(int src) {
    if (busy.containsKey(src)) _stop.add(src);
  }

  void remove(int src) {
    final m = items.remove(src);
    if (m != null) {
      try {
        File('$_dir/${m['file']}').deleteSync();
      } catch (_) {}
    }
    _keep();
  }

  void removeAll() {
    for (final k in items.keys.toList()) {
      final m = items.remove(k);
      try {
        File('$_dir/${m!['file']}').deleteSync();
      } catch (_) {}
    }
    _keep();
  }
}

class _Stopped implements Exception {
  const _Stopped();
}
