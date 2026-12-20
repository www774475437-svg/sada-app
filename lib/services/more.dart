import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import 'account.dart';
import 'live.dart';

/// What the app asks the server beside the lessons: reports of mistakes, the supervisors' confirmations,
/// following a sheikh, questions to him. Each is one small request when it is needed, never a stream.
class More extends ChangeNotifier {
  More._();
  static final More I = More._();

  /// Sheikhs this phone follows (their names without the title), kept on the phone.
  final Set<String> follows = {};

  /// What waits for this person: replies to his reports and answers to his questions; and for a sheikh,
  /// questions not yet answered; for a supervisor, reports still open.
  int replies = 0, answers = 0, asks = 0, open = 0;

  static String bare(String s) => s.replaceFirst(RegExp(r'^(الشيخ|العلامة|العلّامة|فضيلة|الإمام)\s+'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// The notifications topic of a sheikh's followers: the same reckoning as the server's.
  static String topicOf(String name) {
    final k = bare(name);
    var h = 5381;
    for (final c in k.codeUnits) {
      h = ((h * 33) ^ c) & 0xFFFFFFFF;
    }
    return 'sh_${h.toRadixString(36)}';
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    follows
      ..clear()
      ..addAll(p.getStringList('follows') ?? const []);
    notifyListeners();
  }

  Future<Map<String, dynamic>> call(String path, [Map<String, dynamic> body = const {}]) async {
    try {
      final tok = await Account.I.token();
      final r = await http
          .post(Uri.parse('$kApi/$path'), headers: {'content-type': 'application/json', if (tok != null) 'authorization': 'Bearer $tok'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 25));
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
    } catch (_) {
      return {'error': 'تعذّر الاتصال. تحقّق من الإنترنت.'};
    }
  }

  Future<Map<String, dynamic>> sheikh(String who) async {
    try {
      final r = await http.get(Uri.parse('$kApi/sheikh?who=${Uri.encodeQueryComponent(who)}')).timeout(const Duration(seconds: 15));
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
    } catch (_) {
      return {};
    }
  }

  /// Follows a sheikh or stops: his live lessons then reach the phone as notifications.
  Future<int?> follow(String who, bool on) async {
    final k = bare(who);
    on ? follows.add(k) : follows.remove(k);
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setStringList('follows', follows.toList());
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
      try {
        on ? await FirebaseMessaging.instance.subscribeToTopic(topicOf(k)) : await FirebaseMessaging.instance.unsubscribeFromTopic(topicOf(k));
      } catch (_) {}
    }
    final j = await call('follow', {'who': k, 'on': on, 'dev': await LiveRoom.device()});
    return (j['followers'] as num?)?.toInt();
  }

  bool following(String who) => follows.contains(bare(who));

  /// A lesson's confirmation changed: the lists that show the mark draw again.
  void changed() => notifyListeners();

  /// One light request when the app opens, so the person knows a reply came.
  /// Sheikhs who let this account read their questions: {host, who, n}.
  List<Map> qaFor = const [];

  Future<void> checkInbox() async {
    if (!Account.I.signedIn) return;
    final j = await call('inbox');
    if (j['error'] != null) return;
    replies = (j['reports'] as num?)?.toInt() ?? 0;
    answers = (j['answers'] as num?)?.toInt() ?? 0;
    asks = (j['asks'] as num?)?.toInt() ?? 0;
    open = (j['open'] as num?)?.toInt() ?? 0;
    qaFor = [for (final m in (j['qafor'] as List? ?? const [])) m as Map];
    notifyListeners();
  }
}
