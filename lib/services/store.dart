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

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    themeMode = _p.getInt('theme') ?? 0;
    speed = _p.getDouble('speed') ?? 1;
    favSeries.addAll((_p.getStringList('fav_series') ?? const []).map(int.parse));
    heard.addAll((_p.getStringList('heard') ?? const []).map(int.parse));
    try {
      final m = jsonDecode(_p.getString('fav_lessons') ?? '{}') as Map<String, dynamic>;
      m.forEach((k, v) => favLessons[int.parse(k)] = Map<String, dynamic>.from(v as Map));
      recent = [for (final r in jsonDecode(_p.getString('recent') ?? '[]') as List) Map<String, dynamic>.from(r as Map)];
      (jsonDecode(_p.getString('places') ?? '{}') as Map<String, dynamic>).forEach((k, v) => places[int.parse(k)] = (v as num).toInt());
    } catch (_) {}
  }

  void setTheme(int m) {
    themeMode = m;
    _p.setInt('theme', m);
    notifyListeners();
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
