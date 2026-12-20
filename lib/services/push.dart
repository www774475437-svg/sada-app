import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account.dart';

/// Notifications that reach the phone while the app is closed: a live lesson starting, and the
/// administration's word to everyone. Each kind is a topic the phone joins or leaves.
class Push extends ChangeNotifier {
  Push._();
  static final Push I = Push._();

  static const topics = {'live': 'حين يبدأ بث مباشر', 'news': 'إعلانات المؤسسة'};
  final Map<String, bool> on = {'live': true, 'news': true};
  bool allowed = true, ready = false;

  /// What the app should open when a notification is tapped (set by the shell).
  void Function(Map<String, dynamic> data)? onOpen;
  Map<String, dynamic>? _pending;

  // the iPhone too: Apple carries them through the app's notification key
  bool get supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> start() async {
    if (!supported || ready) return;
    final p = await SharedPreferences.getInstance();
    for (final k in topics.keys) {
      on[k] = p.getBool('push_$k') ?? true;
    }
    await Account.I.init();
    if (!Account.I.ready) return;
    try {
      final m = FirebaseMessaging.instance;
      final st = await m.requestPermission(alert: true, badge: true, sound: true);
      allowed = st.authorizationStatus == AuthorizationStatus.authorized || st.authorizationStatus == AuthorizationStatus.provisional;
      for (final k in topics.keys) {
        await _apply(k);
      }
      final first = await m.getInitialMessage();
      if (first != null) _open(first.data);
      FirebaseMessaging.onMessageOpenedApp.listen((r) => _open(r.data));
      ready = true;
      notifyListeners();
    } catch (_) {}
  }

  void _open(Map<String, dynamic> d) {
    if (onOpen != null) {
      onOpen!(d);
    } else {
      _pending = d;
    }
  }

  /// The shell calls this once it can open pages.
  void attach(void Function(Map<String, dynamic>) f) {
    onOpen = f;
    final d = _pending;
    _pending = null;
    if (d != null) f(d);
  }

  Future<void> _apply(String k) async {
    try {
      if (on[k] == true && allowed) {
        await FirebaseMessaging.instance.subscribeToTopic(k);
      } else {
        await FirebaseMessaging.instance.unsubscribeFromTopic(k);
      }
    } catch (_) {}
  }

  Future<void> set(String k, bool v) async {
    on[k] = v;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool('push_$k', v);
    if (v && !allowed) {
      try {
        final st = await FirebaseMessaging.instance.requestPermission();
        allowed = st.authorizationStatus == AuthorizationStatus.authorized;
      } catch (_) {}
    }
    await _apply(k);
    notifyListeners();
  }
}
