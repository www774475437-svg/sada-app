import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account.dart';

/// A word from the administration to everyone, shown at the top of the first page until it is closed.
/// With it come the switches the developer keeps (the forum open or shut).
class Notice extends ChangeNotifier {
  Notice._();
  static final Notice I = Notice._();
  String text = '';
  int stamp = 0;
  bool forumOpen = true;

  /// The copy installed from a file, outside the stores: the developer may stop it and send its people to the store.
  bool apkStop = false;
  String apkPlay = '';
  int _closedStamp = 0;
  StreamSubscription? _sub;

  bool get closed => _closedStamp == stamp;

  Future<void> start() async {
    final p = await SharedPreferences.getInstance();
    _closedStamp = p.getInt('notice_closed') ?? 0;
    text = p.getString('notice_text') ?? '';
    stamp = p.getInt('notice_stamp') ?? 0;
    await Account.I.init();
    if (!Account.I.ready) return;
    _sub?.cancel();
    _sub = Account.I.db.collection('meta').doc('notice').snapshots().listen((d) {
      final m = d.data() ?? const {};
      text = '${m['text'] ?? ''}';
      stamp = (m['stamp'] as num?)?.toInt() ?? 0;
      forumOpen = m['forum'] != false;
      apkStop = m['apkStop'] == true;
      apkPlay = '${m['apkPlay'] ?? ''}';
      p.setString('notice_text', text);
      p.setInt('notice_stamp', stamp);
      notifyListeners();
    }, onError: (_) {});
  }

  Future<void> close() async {
    _closedStamp = stamp;
    final p = await SharedPreferences.getInstance();
    await p.setInt('notice_closed', stamp);
    notifyListeners();
  }
}
