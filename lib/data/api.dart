import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Where the lessons come from: the same list the Telegram guide of «صدى» reads.
const kApi = String.fromEnvironment('API', defaultValue: 'https://sada-bot.www774475437.workers.dev/app');
const kSourceChannel = 'alawe1434';
const kSortedChannel = 'alsalafai';
const kBot = 'sada_salafia_dorous_bot';

/// Numbers are written 1 2 3 everywhere in the app.
String en(String s) {
  const a = '٠١٢٣٤٥٦٧٨٩';
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = a.indexOf(c);
    b.write(i >= 0 ? '$i' : c);
  }
  return b.toString();
}

/// Letters made alike, so a search finds the word however it was typed.
String plain(String s) {
  final b = StringBuffer();
  for (final r in en(s).runes) {
    if (r >= 0x64B && r <= 0x65F || r == 0x670 || r == 0x640) continue;
    var c = String.fromCharCode(r);
    if ('أإآٱ'.contains(c)) c = 'ا';
    if (c == 'ى') c = 'ي';
    if (c == 'ة') c = 'ه';
    b.write(c);
  }
  return b.toString().toLowerCase();
}

/// 118294 → «118,294»
String fig(int n) {
  final s = n.abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

/// 3725 seconds → «1:02:05»
String clock(int sec) {
  if (sec < 0) sec = 0;
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60, s = sec % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// A length in plain words: «38 دقيقة», «ساعتان و5 دقائق».
String span(int sec) {
  if (sec <= 0) return '';
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60;
  String hours(int v) => v == 1 ? 'ساعة' : (v == 2 ? 'ساعتان' : (v <= 10 ? '$v ساعات' : '$v ساعة'));
  String mins(int v) => v == 1 ? 'دقيقة' : (v == 2 ? 'دقيقتان' : (v <= 10 ? '$v دقائق' : '$v دقيقة'));
  if (h == 0) return m == 0 ? 'أقل من دقيقة' : mins(m);
  return m == 0 ? hours(h) : '${hours(h)} و${mins(m)}';
}

String countOf(int n, String one, String two, String few, String many) =>
    n == 1 ? one : (n == 2 ? two : (n >= 3 && n <= 10 ? '$n $few' : '${fig(n)} $many'));
String lessonsOf(int n) => countOf(n, 'درس واحد', 'درسان', 'دروس', 'درسًا');
String seriesOf(int n) => countOf(n, 'سلسلة واحدة', 'سلسلتان', 'سلاسل', 'سلسلة');

class Series {
  final int sid, n, pub, newest, dur;
  final String name, who, section;
  late final String key = plain('$name $who');
  Series(this.sid, this.name, this.who, this.section, this.n, this.pub, this.newest, this.dur);
  factory Series.of(List r) => Series((r[0] as num).toInt(), en('${r[1]}'), en('${r[2]}'), '${r[3]}', (r[4] as num).toInt(), (r[5] as num).toInt(),
      (r[6] as num).toInt(), (r[7] as num).toInt());
  bool get isQuran => section.isNotEmpty;

  /// The whole length, when the figure kept for it is a believable one (some old lists hold a wrong sum).
  int get length => n > 0 && dur / n <= 4 * 3600 ? dur : 0;
}

class Sheikh {
  final String name;
  final List<Series> series = [];
  int lessons = 0, newest = 0;
  late final String key = plain(name);
  Sheikh(this.name);

  /// The name as people say it, without the long kunya before it when one is there.
  String get short {
    final p = name.split(' ');
    if (p.length > 3 && (p[0] == 'أبو' || p[0] == 'ابو')) return p.sublist(2).join(' ');
    return name;
  }
}

class Lesson {
  final int src, sid;
  final int? number, msg;
  final String cap;
  late final String title, length, date;

  /// Which piece of its lesson this is, when one lesson came as several recordings (0 when it is whole).
  int part = 0;

  /// A recording kept somewhere else than the lessons' channel (a live lesson): its own address.
  String? url;

  /// Who of the supervisors confirmed this lesson is in its right place (its sheikh, series and order); empty when none yet.
  String vby = '';

  /// The Hijri day alone, as written with the lesson.
  String get day => date.split('–').first.split(' - ').first.trim();
  Lesson(this.src, this.sid, this.number, this.msg, this.cap) {
    var t = '', l = '', d = '';
    for (final raw in cap.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('⏱')) {
        l = line.replaceFirst(RegExp(r'^⏱\s*(المدة:)?\s*'), '');
      } else if (line.startsWith('📅')) {
        d = line.replaceFirst(RegExp(r'^📅\s*'), '');
      } else if (t.isEmpty && !line.startsWith('#') && !line.startsWith('🎙') && !line.startsWith('🔗') && !line.startsWith('⏰')) {
        t = line.replaceFirst(RegExp(r'^[^\p{L}\p{N}(«]+', unicode: true), '');
      }
    }
    title = en(t);
    length = en(l);
    date = en(d);
  }
  bool get playable => msg != null;
  String get audioUrl => url ?? '$kApi/audio?m=$msg';
  String get telegram => msg != null ? 'https://t.me/$kSortedChannel/$msg' : 'https://t.me/$kSourceChannel/$src';

  /// What to call it inside its own series: «الدرس 12», or its own title when it has no number.
  String label(String seriesName) {
    if (number != null) return part > 0 ? 'الدرس $number · الجزء $part' : 'الدرس $number';
    if (title.isEmpty) return 'درس';
    return title;
  }
}

/// The whole list of «صدى»: read once, kept on the phone, and renewed when the guide's own list changes.
class Library extends ChangeNotifier {
  Library._();
  static final Library I = Library._();

  List<Series> series = [];
  List<Sheikh> sheikhs = [];
  final Map<int, Series> byId = {};
  final Map<String, Sheikh> byName = {};
  String version = '';
  bool loading = false, failed = false;
  int get lessons => series.fold(0, (a, s) => a + s.n);
  bool get ready => series.isNotEmpty;

  final Map<int, List<Lesson>> _lessons = {};

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final kept = p.getString('lib_json');
    if (kept != null && series.isEmpty) {
      try {
        _take(jsonDecode(kept) as Map<String, dynamic>);
      } catch (_) {}
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    failed = false;
    notifyListeners();
    try {
      final r = await http.get(Uri.parse('$kApi/index${version.isEmpty ? '' : '?v=$version'}')).timeout(const Duration(seconds: 25));
      if (r.statusCode == 200) {
        final body = utf8.decode(r.bodyBytes);
        final m = jsonDecode(body) as Map<String, dynamic>;
        if (m['same'] != true && m['series'] is List) {
          _take(m);
          _lessons.clear();
          final p = await SharedPreferences.getInstance();
          await p.setString('lib_json', body);
        }
      } else {
        failed = series.isEmpty;
      }
    } catch (_) {
      failed = series.isEmpty;
    }
    loading = false;
    notifyListeners();
  }

  void _take(Map<String, dynamic> m) {
    final list = [for (final r in (m['series'] as List)) Series.of(r as List)];
    final names = <String, Sheikh>{};
    for (final s in list) {
      if (s.isQuran || s.who.isEmpty) continue;
      final sh = names.putIfAbsent(s.who, () => Sheikh(s.who));
      sh.series.add(s);
      sh.lessons += s.n;
      if (s.newest > sh.newest) sh.newest = s.newest;
    }
    final all = names.values.toList()..sort((a, b) => b.lessons.compareTo(a.lessons));
    for (final sh in all) {
      sh.series.sort((a, b) => b.n.compareTo(a.n));
    }
    series = list;
    sheikhs = all;
    byId
      ..clear()
      ..addEntries(list.map((s) => MapEntry(s.sid, s)));
    byName
      ..clear()
      ..addAll(names);
    version = '${m['v'] ?? ''}';
  }

  List<Series> get quran => series.where((s) => s.isQuran).toList()..sort((a, b) => b.n.compareTo(a.n));
  List<Series> get latest => (series.where((s) => s.newest > 0).toList()..sort((a, b) => b.newest.compareTo(a.newest))).take(14).toList();

  Future<List<Lesson>> lessonsOfSeries(int sid) async {
    final had = _lessons[sid];
    if (had != null) return had;
    final r = await http.get(Uri.parse('$kApi/items?sid=$sid')).timeout(const Duration(seconds: 25));
    if (r.statusCode != 200) throw Exception('net');
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final list = [
      for (final i in (m['items'] as List))
        Lesson((i[0] as num).toInt(), sid, (i[1] as num?)?.toInt(), (i[2] as num?)?.toInt(), '${i[3] ?? ''}')..vby = (i as List).length > 4 ? '${i[4] ?? ''}' : ''
    ];
    final seen = <int, int>{};
    for (final l in list) {
      if (l.number != null) seen[l.number!] = (seen[l.number!] ?? 0) + 1;
    }
    final at = <int, int>{};
    for (final l in list) {
      if (l.number != null && seen[l.number!]! > 1) l.part = at[l.number!] = (at[l.number!] ?? 0) + 1;
    }
    _lessons[sid] = list;
    return list;
  }

  /// Words typed in the search: the series and sheikhs are found on the phone at once.
  List<Series> findSeries(String q) {
    final words = plain(q).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final out = series.where((s) => words.every(s.key.contains)).toList()..sort((a, b) => b.n.compareTo(a.n));
    return out.take(60).toList();
  }

  List<Sheikh> findSheikhs(String q) {
    final words = plain(q).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    return sheikhs.where((s) => words.every(s.key.contains)).take(20).toList();
  }

  /// The lessons whose own title holds the words (asked from the guide).
  Future<List<Lesson>> findLessons(String q) async {
    final r = await http.get(Uri.parse('$kApi/search?q=${Uri.encodeQueryComponent(q)}')).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) return const [];
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return [
      for (final i in (m['items'] as List))
        Lesson((i[0] as num).toInt(), (i[1] as num).toInt(), (i[2] as num?)?.toInt(), (i[3] as num?)?.toInt(), '${i[4] ?? ''}')
    ];
  }

  Future<Map<String, dynamic>?> stats() async {
    try {
      final r = await http.get(Uri.parse('$kApi/stats')).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return null;
      return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  void opened() {
    http.post(Uri.parse('$kApi/open')).timeout(const Duration(seconds: 10)).then((_) {}, onError: (_) {});
  }
}
