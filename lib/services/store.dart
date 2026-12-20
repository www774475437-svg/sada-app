import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the listener keeps on his phone: the look he chose, what he marked, and where he stopped.
class Store extends ChangeNotifier {
  Store._();
  static final Store I = Store._();
  late SharedPreferences _p;

  int themeMode = 0; // 0 as the phone, 1 light, 2 dark
  final Set<int> favSeries = {};
  final Map<int, Map<String, dynamic>> favLessons = {}; // src → {sid, n, m, t}
  final Set<int> heard = {}; // lessons listened to the end
  List<Map<String, dynamic>> recent = []; // {sid, src, pos, at}
  final Map<int, int> places = {}; // src → second he stopped at
  double speed = 1;
  final Set<String> blocked = {}; // writers he chose not to see in the forum
  bool forumOk = false; // he read the forum's manners and agreed

  /// His own lists of lessons: the first is always there, the rest he names himself.
  static const kLater = 'للاستماع لاحقًا';
  final Map<String, List<Map<String, dynamic>>> lists = {kLater: []}; // name → [{src, sid, n, m, t}]
  /// What he wrote at a minute of a lesson: {id, src, sid, n, m, t, pos, text, at}
  List<Map<String, dynamic>> notes = [];

  /// What he did, kept on his phone for «صفحتي»: seconds listened in all, and day by day.
  int listenSecs = 0;
  final Map<String, int> days = {}; // 2026-12-20 → seconds
  int firstOpen = 0;

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    themeMode = _p.getInt('theme') ?? 0;
    speed = _p.getDouble('speed') ?? 1;
    blocked.addAll(_p.getStringList('blocked') ?? const []);
    forumOk = _p.getBool('forum_ok') ?? false;
    listenSecs = _p.getInt('listen_secs') ?? 0;
    firstOpen = _p.getInt('first_open') ?? 0;
    if (firstOpen == 0) {
      firstOpen = DateTime.now().millisecondsSinceEpoch;
      _p.setInt('first_open', firstOpen);
    }
    try {
      days.addAll(Map<String, int>.from(jsonDecode(_p.getString('listen_days') ?? '{}') as Map));
    } catch (_) {}
    favSeries.addAll((_p.getStringList('fav_series') ?? const []).map(int.parse));
    heard.addAll((_p.getStringList('heard') ?? const []).map(int.parse));
    try {
      final m = jsonDecode(_p.getString('fav_lessons') ?? '{}') as Map<String, dynamic>;
      m.forEach((k, v) => favLessons[int.parse(k)] = Map<String, dynamic>.from(v as Map));
      recent = [for (final r in jsonDecode(_p.getString('recent') ?? '[]') as List) Map<String, dynamic>.from(r as Map)];
      (jsonDecode(_p.getString('places') ?? '{}') as Map<String, dynamic>).forEach((k, v) => places[int.parse(k)] = (v as num).toInt());
    } catch (_) {}
    try {
      (jsonDecode(_p.getString('lists') ?? '{}') as Map<String, dynamic>)
          .forEach((k, v) => lists[k] = [for (final r in v as List) Map<String, dynamic>.from(r as Map)]);
      notes = [for (final r in jsonDecode(_p.getString('notes') ?? '[]') as List) Map<String, dynamic>.from(r as Map)];
    } catch (_) {}
    lists.putIfAbsent(kLater, () => []);
  }

  void _keepLists() {
    _p.setString('lists', jsonEncode(lists));
    notifyListeners();
  }

  bool inList(String name, int src) => lists[name]?.any((r) => r['src'] == src) ?? false;
  bool inAnyList(int src) => lists.values.any((l) => l.any((r) => r['src'] == src));

  /// Puts the lesson in the list, or takes it out when it is there. True when it is now in.
  bool toggleInList(String name, int src, int sid, int? number, int? msg, String title) {
    final l = lists.putIfAbsent(name, () => []);
    final had = l.indexWhere((r) => r['src'] == src);
    if (had >= 0) {
      l.removeAt(had);
    } else {
      l.insert(0, {'src': src, 'sid': sid, 'n': number, 'm': msg, 't': title});
    }
    _keepLists();
    return had < 0;
  }

  bool addList(String name) {
    name = name.trim();
    if (name.isEmpty || lists.containsKey(name)) return false;
    lists[name] = [];
    _keepLists();
    return true;
  }

  void removeList(String name) {
    if (name == kLater) {
      lists[kLater] = [];
    } else {
      lists.remove(name);
    }
    _keepLists();
  }

  bool renameList(String from, String to) {
    to = to.trim();
    if (from == kLater || to.isEmpty || lists.containsKey(to) || !lists.containsKey(from)) return false;
    final out = <String, List<Map<String, dynamic>>>{};
    lists.forEach((k, v) => out[k == from ? to : k] = v);
    lists
      ..clear()
      ..addAll(out);
    _keepLists();
    return true;
  }

  void _keepNotes() {
    _p.setString('notes', jsonEncode(notes));
    notifyListeners();
  }

  void addNote(int src, int sid, int? number, int? msg, String title, int pos, String text) {
    notes.insert(0, {'id': DateTime.now().millisecondsSinceEpoch, 'src': src, 'sid': sid, 'n': number, 'm': msg, 't': title, 'pos': pos, 'text': text.trim()});
    _keepNotes();
  }

  void editNote(int id, String text) {
    final n = notes.where((x) => x['id'] == id).toList();
    if (n.isEmpty) return;
    n.first['text'] = text.trim();
    _keepNotes();
  }

  void removeNote(int id) {
    notes.removeWhere((x) => x['id'] == id);
    _keepNotes();
  }

  List<Map<String, dynamic>> notesOf(int src) => notes.where((x) => x['src'] == src).toList()..sort((a, b) => (a['pos'] as num).compareTo(b['pos'] as num));

  void setTheme(int m) {
    themeMode = m;
    _p.setInt('theme', m);
    notifyListeners();
  }

  void block(String uid, bool on) {
    if (on) {
      blocked.add(uid);
    } else {
      blocked.remove(uid);
    }
    _p.setStringList('blocked', blocked.toList());
    notifyListeners();
  }

  void agreeForum() {
    forumOk = true;
    _p.setBool('forum_ok', true);
  }

  void setSpeed(double s) {
    speed = s;
    _p.setDouble('speed', s);
    notifyListeners();
  }

  bool toggleSeries(int sid) {
    final on = !favSeries.remove(sid);
    if (on) favSeries.add(sid);
    _p.setStringList('fav_series', favSeries.map((e) => '$e').toList());
    notifyListeners();
    return on;
  }

  bool toggleLesson(int src, int sid, int? number, int? msg, String title) {
    final on = favLessons.remove(src) == null;
    if (on) favLessons[src] = {'sid': sid, 'n': number, 'm': msg, 't': title};
    _p.setString('fav_lessons', jsonEncode(favLessons.map((k, v) => MapEntry('$k', v))));
    notifyListeners();
    return on;
  }

  /// Where he is in a lesson; kept so «تابع الاستماع» brings him back to the very second.
  void keepPlace(int sid, int src, int seconds, {bool silent = true}) {
    places[src] = seconds;
    recent.removeWhere((r) => r['sid'] == sid);
    recent.insert(0, {'sid': sid, 'src': src, 'pos': seconds, 'at': DateTime.now().millisecondsSinceEpoch});
    if (recent.length > 12) recent = recent.sublist(0, 12);
    if (places.length > 400) {
      final old = places.keys.take(places.length - 400).toList();
      for (final k in old) {
        places.remove(k);
      }
    }
    _p.setString('recent', jsonEncode(recent));
    _p.setString('places', jsonEncode(places.map((k, v) => MapEntry('$k', v))));
    if (!silent) notifyListeners();
  }

  static String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Seconds that passed while a lesson played.
  void addListen(int secs) {
    if (secs <= 0 || secs > 30) return;
    listenSecs += secs;
    final k = dayKey(DateTime.now());
    days[k] = (days[k] ?? 0) + secs;
    _p.setInt('listen_secs', listenSecs);
    if (days.length > 400) days.remove((days.keys.toList()..sort()).first);
    _p.setString('listen_days', jsonEncode(days));
  }

  /// Days in a row up to today on which he listened at least a minute.
  int get streak {
    var n = 0;
    var d = DateTime.now();
    if ((days[dayKey(d)] ?? 0) < 60) d = d.subtract(const Duration(days: 1));
    while ((days[dayKey(d)] ?? 0) >= 60) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  void markHeard(int src) {
    if (!heard.add(src)) return;
    places.remove(src);
    _p.setStringList('heard', heard.map((e) => '$e').toList());
    notifyListeners();
  }

  void forgetRecent() {
    recent = [];
    _p.setString('recent', '[]');
    notifyListeners();
  }
}
