import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fb_config.dart';

/// The listener's account: the lessons open without one. An account is asked for only where a name
/// is needed: writing to the administration, the forum, and the supervisors' work. He signs in with
/// Apple or Google and writes his name once.
class Account extends ChangeNotifier {
  Account._();
  static final Account I = Account._();

  static const devEmail = 'www774475437@gmail.com';

  static bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get onApple => !kIsWeb && Platform.isIOS;
  static bool get appleOffered => kIsWeb || onApple;

  bool started = false, ready = false, busy = false;
  User? user;
  String name = '';
  String role = ''; // '' a listener, 'adm' a supervisor, 'gen' a general supervisor
  bool live = false; // may start a live lesson
  String liveAs = ''; // the sheikh's name shown on his lives
  String _uid = '';
  StreamSubscription? _roleSub;

  bool get signedIn => user != null;
  bool get complete => user != null && _uid == user!.uid && name.isNotEmpty;
  bool get isDev => (user?.email ?? '').toLowerCase() == devEmail && (user?.emailVerified ?? false);
  bool get isStaff => isDev || role == 'adm' || role == 'gen';
  bool get isGeneral => isDev || role == 'gen';
  bool get canLive => isDev || live;
  String get email => user?.email ?? '';
  String get uid => user?.uid ?? '';
  String get roleName => isDev ? 'المطوّر' : (role == 'gen' ? 'مشرف عام' : (role == 'adm' ? 'مشرف' : ''));

  FirebaseFirestore get db => FirebaseFirestore.instance;
  Future<void>? _starting;

  Future<void> init() => _starting ??= _init();

  Future<void> _init() async {
    final p = await SharedPreferences.getInstance();
    _uid = p.getString('acc_uid') ?? '';
    name = p.getString('acc_name') ?? '';
    role = p.getString('acc_role') ?? '';
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: kIsWeb ? fbWeb : (onApple ? fbIos : fbAndroid));
      ready = true;
      user = FirebaseAuth.instance.currentUser;
      FirebaseAuth.instance.authStateChanges().listen(_onUser);
    } catch (_) {
      ready = false;
    }
    started = true;
    notifyListeners();
    if (user != null) unawaited(_profile());
  }

  Future<void> _onUser(User? u) async {
    final changed = u?.uid != user?.uid;
    user = u;
    notifyListeners();
    if (u != null && changed) await _profile();
  }

  Future<void> _keep() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('acc_uid', _uid);
    await p.setString('acc_name', name);
    await p.setString('acc_role', role);
  }

  Future<void> _profile() async {
    final u = user;
    if (u == null) return;
    try {
      final d = await db.collection('users').doc(u.uid).get();
      final m = d.data();
      if (m != null && '${m['name'] ?? ''}'.isNotEmpty) {
        _uid = u.uid;
        name = '${m['name']}';
      } else if (_uid != u.uid) {
        _uid = u.uid;
        name = '';
        role = '';
      }
      await _keep();
    } catch (_) {}
    notifyListeners();
    _watchRole();
  }

  /// His place among the supervisors is read live, so it shows the moment the developer accepts him.
  void _watchRole() {
    _roleSub?.cancel();
    final u = user;
    if (u == null) return;
    _roleSub = db.collection('staff').doc(u.uid).snapshots().listen((d) {
      final r = '${d.data()?['role'] ?? ''}';
      final lv = d.data()?['live'] == true, la = '${d.data()?['liveAs'] ?? ''}';
      if (lv != live || la != liveAs) {
        live = lv;
        liveAs = la;
        notifyListeners();
      }
      if (r != role) {
        role = r;
        _keep();
        notifyListeners();
      }
    }, onError: (_) {});
  }

  Future<String?> signInGoogle() async {
    await init();
    if (!ready) return 'تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.';
    busy = true;
    notifyListeners();
    try {
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}));
      } else {
        final g = GoogleSignIn(clientId: onApple ? fbIosClient : null, serverClientId: fbWebClient, scopes: const ['email']);
        try {
          await g.signOut();
        } catch (_) {}
        final acc = await g.signIn();
        if (acc == null) return '';
        final a = await acc.authentication;
        await FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: a.idToken, accessToken: a.accessToken));
      }
      user = FirebaseAuth.instance.currentUser;
      await _profile();
      return user == null ? 'لم يكتمل الدخول. أعد المحاولة.' : null;
    } catch (e) {
      return _why(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<String?> signInApple() async {
    await init();
    if (!ready) return 'تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.';
    busy = true;
    notifyListeners();
    try {
      final pr = AppleAuthProvider()
        ..addScope('email')
        ..addScope('name');
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(pr);
      } else {
        await FirebaseAuth.instance.signInWithProvider(pr);
      }
      user = FirebaseAuth.instance.currentUser;
      await _profile();
      return user == null ? 'لم يكتمل الدخول. أعد المحاولة.' : null;
    } catch (e) {
      return _why(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  String _why(Object e) {
    final s = '$e';
    if (s.contains('cancel') || s.contains('popup-closed') || s.contains('1001')) return '';
    if (s.contains('network')) return 'تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.';
    return 'تعذّر الدخول. أعد المحاولة بعد قليل.';
  }

  /// Writes his name; the first time, he is counted among those who joined.
  Future<String?> saveName(String n) async {
    final u = user;
    final nm = n.trim();
    if (u == null) return 'سجّل الدخول أولًا.';
    if (nm.length < 2) return 'اكتب اسمك.';
    if (nm.length > 40) return 'الاسم طويل. اختصره.';
    busy = true;
    notifyListeners();
    try {
      final me = db.collection('users').doc(u.uid);
      final counter = db.collection('meta').doc('counter');
      await db.runTransaction((tx) async {
        final mine = await tx.get(me);
        if (mine.exists) {
          tx.update(me, {'name': nm});
          return;
        }
        final c = await tx.get(counter);
        final n0 = c.exists ? ((c.data()?['n'] as num?)?.toInt() ?? 0) : 0;
        tx.set(me, {'name': nm, 'at': FieldValue.serverTimestamp(), 'via': onApple ? 'ios' : (_isAndroid ? 'android' : 'web')});
        tx.set(counter, {'n': n0 + 1});
      });
      _uid = u.uid;
      name = nm;
      await _keep();
      return null;
    } catch (e) {
      return '$e'.contains('unavailable') || '$e'.contains('network')
          ? 'تعذّر الاتصال. تحقّق من الإنترنت ثم أعد المحاولة.'
          : 'تعذّر الحفظ. أعد المحاولة بعد قليل.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// The token the lessons' server checks before it takes a supervisor's recording.
  Future<String?> token() async {
    try {
      return await user?.getIdToken();
    } catch (_) {
      return null;
    }
  }

  /// Deletes his account for good: his record, his letters to the administration, then the sign-in itself.
  Future<String?> deleteForever() async {
    final u = user;
    if (u == null) return 'سجّل الدخول أولًا.';
    busy = true;
    notifyListeners();
    try {
      try {
        final msgs = await db.collection('threads').doc(u.uid).collection('msgs').limit(400).get();
        final b = db.batch();
        for (final d in msgs.docs) {
          b.delete(d.reference);
        }
        b.delete(db.collection('threads').doc(u.uid));
        b.delete(db.collection('staff_req').doc(u.uid));
        await b.commit();
      } catch (_) {}
      await db.collection('users').doc(u.uid).delete();
      try {
        await u.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'requires-recent-login') {
          final again = (u.providerData.any((p) => p.providerId == 'apple.com')) ? await signInApple() : await signInGoogle();
          if (again != null && again.isNotEmpty) return again;
          await FirebaseAuth.instance.currentUser?.delete();
        } else {
          rethrow;
        }
      }
      await signOut();
      return null;
    } catch (_) {
      return 'تعذّر حذف الحساب. أعد المحاولة بعد قليل.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    _roleSub?.cancel();
    try {
      await FirebaseAuth.instance.signOut();
      if (!kIsWeb) await GoogleSignIn().signOut();
    } catch (_) {}
    user = null;
    _uid = '';
    name = '';
    role = '';
    await _keep();
    notifyListeners();
  }
}
