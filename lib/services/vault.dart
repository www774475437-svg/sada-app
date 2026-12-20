import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account.dart';
import 'more.dart';

/// The lock of private messages: each account has a key pair made on its own phone. The open half is kept on
/// the server so others can lock words for him; the secret half never leaves his phone, except locked by a
/// word that only he knows, so he can bring it to a new phone. No one else, the developer included, can read.
class Vault {
  Vault._();
  static final Vault I = Vault._();

  static final _x = X25519();
  static final _aes = AesGcm.with256bits();
  static final _kdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final _pass = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 120000, bits: 256);

  SimpleKeyPair? _kp;
  String _uid = '';
  String pub = '';

  /// 'ready': can read and write; 'locked': the key lives on another phone, and its word is needed here;
  /// 'none': not signed in.
  String state = 'none';

  /// Whether the secret half is kept on the server, locked by his word (so a new phone can open it).
  bool backedUp = false;

  String get _slot => 'vault_${Account.I.uid}';

  static String _b(List<int> x) => base64Url.encode(x);
  static Uint8List _u(String s) => Uint8List.fromList(base64Url.decode(base64Url.normalize(s)));

  /// Makes sure this phone has the key, makes one the first time, and tells the server its open half.
  /// True only when this phone already holds a key; never makes one, never asks.
  Future<bool> quiet() async {
    if (!Account.I.signedIn) return false;
    if (_kp != null && _uid == Account.I.uid) return true;
    final p = await SharedPreferences.getInstance();
    final seed = p.getString(_slot);
    if (seed == null) return false;
    _uid = Account.I.uid;
    _kp = await _x.newKeyPairFromSeed(_u(seed));
    pub = _b((await _kp!.extractPublicKey()).bytes);
    state = 'ready';
    return true;
  }

  Future<String> ready() async {
    if (!Account.I.signedIn) return state = 'none';
    if (_uid != Account.I.uid) forget();
    _uid = Account.I.uid;
    if (_kp != null && state == 'ready') return state;
    final p = await SharedPreferences.getInstance();
    final seed = p.getString(_slot);
    final mine = await More.I.call('keys/mine');
    backedUp = '${mine['wrap'] ?? ''}'.isNotEmpty;
    if (seed != null) {
      _kp = await _x.newKeyPairFromSeed(_u(seed));
      pub = _b((await _kp!.extractPublicKey()).bytes);
      if ('${mine['pub'] ?? ''}' != pub && mine['error'] == null) await More.I.call('keys/set', {'pub': pub, 'replace': true});
      return state = 'ready';
    }
    if ('${mine['pub'] ?? ''}'.isNotEmpty && backedUp) return state = 'locked';
    // first time here (or an old key that was never kept): a new key; what was locked for the old one stays closed
    await _new(replace: '${mine['pub'] ?? ''}'.isNotEmpty);
    return state;
  }

  Future<void> _new({bool replace = false}) async {
    _kp = await _x.newKeyPair();
    final seed = await _kp!.extractPrivateKeyBytes();
    pub = _b((await _kp!.extractPublicKey()).bytes);
    final p = await SharedPreferences.getInstance();
    await p.setString(_slot, _b(seed));
    await More.I.call('keys/set', {'pub': pub, 'replace': replace});
    backedUp = false;
    state = 'ready';
  }

  /// Keeps the secret half on the server, locked by his word, for a new phone.
  Future<String?> backup(String word) async {
    if (word.trim().length < 6) return 'اجعل الكلمة ست خانات أو أكثر.';
    if (await ready() != 'ready') return 'افتح رسائلك أولًا.';
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final k = await _pass.deriveKeyFromPassword(password: word.trim(), nonce: salt);
    final box = await _aes.encrypt(await _kp!.extractPrivateKeyBytes(), secretKey: k);
    final j = await More.I.call('keys/set', {'pub': pub, 'wrap': 'w1:${_b(box.concatenation())}', 'salt': _b(salt)});
    if (j['error'] != null) return '${j['error']}';
    backedUp = true;
    return null;
  }

  /// Brings the key to this phone with his word.
  Future<String?> restore(String word) async {
    final mine = await More.I.call('keys/mine');
    final wrap = '${mine['wrap'] ?? ''}', salt = '${mine['salt'] ?? ''}';
    if (!wrap.startsWith('w1:')) return 'لا مفتاح محفوظًا.';
    try {
      final k = await _pass.deriveKeyFromPassword(password: word.trim(), nonce: _u(salt));
      final seed = await _aes.decrypt(SecretBox.fromConcatenation(_u(wrap.substring(3)), nonceLength: 12, macLength: 16), secretKey: k);
      final kp = await _x.newKeyPairFromSeed(seed);
      if (_b((await kp.extractPublicKey()).bytes) != '${mine['pub']}') return 'الكلمة غير صحيحة.';
      final p = await SharedPreferences.getInstance();
      await p.setString(_slot, _b(seed));
      _kp = kp;
      pub = '${mine['pub']}';
      backedUp = true;
      state = 'ready';
      return null;
    } catch (_) {
      return 'الكلمة غير صحيحة.';
    }
  }

  /// Starts afresh on this phone when the word is lost: what was locked before stays closed for ever.
  Future<void> reset() => _new(replace: true);

  /// Locks words for the holder of [to] (an open half). Only his secret half opens them.
  static Future<String> seal(String text, String to) async {
    final eph = await _x.newKeyPair();
    final ephPub = (await eph.extractPublicKey()).bytes;
    final them = _u(to);
    final shared = await _x.sharedSecretKey(keyPair: eph, remotePublicKey: SimplePublicKey(them, type: KeyPairType.x25519));
    final k = await _kdf.deriveKey(secretKey: shared, nonce: [...ephPub, ...them], info: utf8.encode('sada-e1'));
    final box = await _aes.encrypt(utf8.encode(text), secretKey: k);
    return 'e1:${_b([...ephPub, ...box.concatenation()])}';
  }

  /// Opens words locked for this phone's key; null when they were locked for another key.
  Future<String?> open(String s) async {
    if (!s.startsWith('e1:')) return s.isEmpty ? '' : null;
    if (await ready() != 'ready') return null;
    try {
      final all = _u(s.substring(3));
      final ephPub = all.sublist(0, 32);
      final me = _u(pub);
      final shared = await _x.sharedSecretKey(keyPair: _kp!, remotePublicKey: SimplePublicKey(ephPub, type: KeyPairType.x25519));
      final k = await _kdf.deriveKey(secretKey: shared, nonce: [...ephPub, ...me], info: utf8.encode('sada-e1'));
      final clear = await _aes.decrypt(SecretBox.fromConcatenation(all.sublist(32), nonceLength: 12, macLength: 16), secretKey: k);
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  /// The open half of another account (to lock words for him).
  static Future<String> pubOf(String uid) async {
    final j = await More.I.call('keys/get', {'uid': uid});
    return '${j['pub'] ?? ''}';
  }

  void forget() {
    _kp = null;
    pub = '';
    state = 'none';
  }
}
