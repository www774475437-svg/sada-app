import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as im;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import 'account.dart';
import 'more.dart';

/// One message of the forum.
class FMsg {
  final int id, img, rid, at, lv, ph, voice, dur;
  final String uid, name, role, text, rname, rtext;
  final bool flagged;
  FMsg(Map m)
      : id = (m['id'] as num).toInt(),
        img = (m['img'] as num? ?? 0).toInt(),
        rid = (m['rid'] as num? ?? 0).toInt(),
        at = (m['at'] as num? ?? 0).toInt(),
        lv = (m['lv'] as num? ?? 0).toInt(),
        ph = (m['ph'] as num? ?? 0).toInt(),
        voice = (m['voice'] as num? ?? 0).toInt(),
        dur = (m['dur'] as num? ?? 0).toInt(),
        uid = '${m['uid'] ?? ''}',
        name = '${m['name'] ?? ''}',
        role = '${m['role'] ?? ''}',
        text = '${m['text'] ?? ''}',
        rname = '${m['rname'] ?? ''}',
        rtext = '${m['rtext'] ?? ''}',
        flagged = m['flag'] == 1;
  Map<String, dynamic> toMap() => {'id': id, 'img': img, 'voice': voice, 'dur': dur, 'rid': rid, 'at': at, 'lv': lv, 'ph': ph, 'uid': uid, 'name': name, 'role': role, 'text': text, 'rname': rname, 'rtext': rtext};

  String get badge => role == 'dev' ? 'المطوّر' : (role == 'gen' ? 'مشرف عام' : (role == 'adm' ? 'مشرف' : ''));

  /// The writer's rank in the forum, from how much he wrote: 1 to 9.
  int get rank => lv <= 0 ? 1 : (lv < 10 ? 1 : (lv < 30 ? 2 : (lv < 70 ? 3 : (lv < 150 ? 4 : (lv < 300 ? 5 : (lv < 600 ? 6 : (lv < 1000 ? 7 : (lv < 2000 ? 8 : 9))))))));
  List<String> get links => RegExp(r'(https?://\S+|www\.\S+)').allMatches(text).map((x) => x.group(0)!).toList();
}

/// The forum's state and the person's place in it. Reading needs no account and costs no Firebase
/// read: the messages come from the server's own database, a small request every few seconds
/// only while the forum page is open.
class Forum extends ChangeNotifier {
  Forum._();
  static final Forum I = Forum._();

  static String img(int id) => '$kApi/forum/img?id=$id';

  Map<String, dynamic> state = const {};
  Map<String, dynamic> me = const {};
  int last = 0, seen = 0;
  bool bell = false;
  List<String> ready = const ['وعليكم السلام ورحمة الله وبركاته', 'جزاك الله خيرًا', 'وصلت رسالتك، وسأنظر فيها بإذن الله.', 'تمّ بحمد الله.'];
  final Map<int, Map<String, dynamic>> saved = {}; // messages he kept on his phone
  final Map<String, String> _names = {}; // names of those he blocked

  String nameOf(String uid) => _names[uid] ?? 'عضو';

  Future<void> blockName(String uid, String name) async {
    _names[uid] = name;
    final p = await SharedPreferences.getInstance();
    await p.setString('forum_bnames', jsonEncode(_names));
  }

  int get unread => last > seen ? last - seen : 0;
  bool get hidden => state['hide'] == true;
  bool get open => state['open'] == true;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    seen = p.getInt('forum_seen') ?? 0;
    bell = p.getBool('forum_bell') ?? false;
    final r = p.getStringList('forum_ready');
    if (r != null) ready = r;
    try {
      final s = jsonDecode(p.getString('forum_saved') ?? '{}') as Map<String, dynamic>;
      saved.addAll(s.map((k, v) => MapEntry(int.parse(k), Map<String, dynamic>.from(v as Map))));
    } catch (_) {}
    try {
      _names.addAll(Map<String, String>.from(jsonDecode(p.getString('forum_bnames') ?? '{}') as Map));
    } catch (_) {}
    unawaited(peek());
  }

  /// One light look when the app opens: how many new messages since he last read.
  Future<void> peek() async {
    try {
      final r = await http.get(Uri.parse('$kApi/forum/list?after=${seen > 0 ? seen : 1 << 30}')).timeout(const Duration(seconds: 15));
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      state = Map<String, dynamic>.from(j['state'] as Map);
      last = (j['last'] as num? ?? 0).toInt();
      if (seen == 0) await markSeen(last);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> markSeen(int id) async {
    if (id <= seen) return;
    seen = id;
    final p = await SharedPreferences.getInstance();
    await p.setInt('forum_seen', id);
    notifyListeners();
  }

  Future<Map<String, dynamic>> get(String q) async {
    try {
      final r = await http.get(Uri.parse('$kApi/forum/$q')).timeout(const Duration(seconds: 20));
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
    } catch (_) {
      return {'error': 'تعذّر الاتصال. تحقّق من الإنترنت.'};
    }
  }

  Future<Map<String, dynamic>> call(String path, [Map<String, dynamic> body = const {}]) =>
      More.I.call('forum/$path', {...body, 'name': Account.I.name, 'tz': DateTime.now().timeZoneOffset.inMinutes * -1});

  Future<void> refreshMe() async {
    if (!Account.I.signedIn) return;
    final j = await call('me');
    if (j['error'] == null) {
      me = j;
      notifyListeners();
    }
  }

  Future<void> setBell(bool on) async {
    bell = on;
    final p = await SharedPreferences.getInstance();
    await p.setBool('forum_bell', on);
    notifyListeners();
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        on ? await FirebaseMessaging.instance.subscribeToTopic('forum') : await FirebaseMessaging.instance.unsubscribeFromTopic('forum');
      } catch (_) {}
    }
  }

  Future<void> setReady(List<String> l) async {
    ready = l;
    final p = await SharedPreferences.getInstance();
    await p.setStringList('forum_ready', l);
    notifyListeners();
  }

  Future<bool> toggleSave(FMsg m) async {
    final on = saved.remove(m.id) == null;
    if (on) saved[m.id] = m.toMap();
    final p = await SharedPreferences.getInstance();
    await p.setString('forum_saved', jsonEncode(saved.map((k, v) => MapEntry('$k', v))));
    notifyListeners();
    return on;
  }

  /// A picture made light before it leaves the phone: at most [side] pixels, JPEG.
  static Future<String?> shrink(Uint8List bytes, {int side = 1280, int q = 74}) => compute(_shrink, [bytes, side, q]);
  static String? _shrink(List a) {
    final src = im.decodeImage(a[0] as Uint8List);
    if (src == null) return null;
    final side = a[1] as int;
    final big = src.width > src.height ? src.width : src.height;
    final out = big > side ? im.copyResize(src, width: src.width >= src.height ? side : null, height: src.height > src.width ? side : null, interpolation: im.Interpolation.average) : src;
    return base64Encode(im.encodeJpg(out, quality: a[2] as int));
  }
}
