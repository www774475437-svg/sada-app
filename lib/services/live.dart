import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../data/api.dart';
import 'account.dart';
import 'player.dart';

/// A live lesson: on now, coming, or kept as a recording.
class LiveInfo {
  final String id, title, who, hostName, status, chat, note;
  final int at, started, ended, dur, size, peak, plays;
  LiveInfo(Map m)
      : id = '${m['id']}',
        title = '${m['title'] ?? ''}',
        who = '${m['who'] ?? ''}',
        hostName = '${m['hostName'] ?? ''}',
        status = '${m['status'] ?? ''}',
        chat = '${m['chat'] ?? 'all'}',
        note = '${m['note'] ?? ''}',
        at = (m['at'] as num?)?.toInt() ?? 0,
        started = (m['started'] as num?)?.toInt() ?? 0,
        ended = (m['ended'] as num?)?.toInt() ?? 0,
        dur = (m['dur'] as num?)?.toInt() ?? 0,
        size = (m['size'] as num?)?.toInt() ?? 0,
        peak = (m['peak'] as num?)?.toInt() ?? 0,
        plays = (m['plays'] as num?)?.toInt() ?? 0;
  bool get isLive => status == 'live';
  String get audioUrl => '$kApi/live/audio/$id.mp3';

  /// A steady number for the lesson made of its id, so its place, «heard» and download are kept like a lesson's.
  int get src {
    var h = 0x811c9dc5;
    for (final c in id.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0x7fffffff;
    }
    return -(h % 900000000) - 100000000;
  }

  static final Series series = Series(-7, 'البثوث المسجّلة', 'مؤسسة صدى السلفية', '', 0, 0, 0, 0);

  Lesson lesson() {
    final day = DateTime.fromMillisecondsSinceEpoch(started > 0 ? started : at);
    return Lesson(src, -7, null, 0, '$title\n${dur > 0 ? '⏱ ${clock(dur)}\n' : ''}📅 ${day.year}/${day.month}/${day.day}')..url = audioUrl;
  }
}

/// The list of live lessons, fetched when the section opens and now and then after.
class Lives extends ChangeNotifier {
  Lives._();
  static final Lives I = Lives._();
  List<LiveInfo> live = [], soon = [], past = [];
  bool on = false, loaded = false, failed = false;
  DateTime _at = DateTime(2000);
  Timer? _t;

  void start() {
    _t ??= Timer.periodic(const Duration(seconds: 75), (_) => load(quiet: true));
    load(quiet: true);
  }

  Future<void> load({bool quiet = false, bool force = false}) async {
    if (!force && DateTime.now().difference(_at).inSeconds < 8) return;
    _at = DateTime.now();
    try {
      final r = await http.get(Uri.parse('$kApi/live')).timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) throw 'x';
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      live = [for (final m in j['live'] as List) LiveInfo(m as Map)];
      soon = [for (final m in j['soon'] as List) LiveInfo(m as Map)];
      past = [for (final m in j['past'] as List) LiveInfo(m as Map)];
      on = j['on'] == true;
      failed = false;
    } catch (_) {
      failed = true;
    }
    loaded = true;
    notifyListeners();
  }

  /// A request that needs his sign-in (start, schedule, end, delete).
  static Future<Map<String, dynamic>> call(String path, Map body) async {
    final tok = await Account.I.token();
    try {
      final r = await http
          .post(Uri.parse('$kApi/live/$path'),
              headers: {'content-type': 'application/json', if (tok != null) 'authorization': 'Bearer $tok'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 30));
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      if (r.statusCode >= 300 && j['error'] == null) j['error'] = 'تعذّر الاتصال الآن.';
      return j;
    } catch (_) {
      return {'error': 'تعذّر الاتصال. تحقّق من الإنترنت.'};
    }
  }
}

class LiveMsg {
  final int id;
  final String uid, name, text, tag;
  final int at;
  LiveMsg(Map m)
      : id = (m['id'] as num).toInt(),
        uid = '${m['uid']}',
        name = '${m['name'] ?? ''}',
        text = '${m['text'] ?? ''}',
        tag = '${m['tag'] ?? ''}',
        at = (m['at'] as num?)?.toInt() ?? 0;
}

class Speaker {
  final String uid, name, session, track;
  final bool host, muted;
  Speaker(Map m)
      : uid = '${m['uid']}',
        name = '${m['name'] ?? ''}',
        session = '${m['session']}',
        track = '${m['track']}',
        host = m['host'] == true,
        muted = m['muted'] == true;
}

/// The room he is in: its talk, its hands, its voices. One at a time.
class LiveRoom extends ChangeNotifier {
  static LiveRoom? current;
  final String id;
  LiveRoom._(this.id);

  static const _ice = [
    {'urls': 'stun:stun.cloudflare.com:3478'}
  ];

  WebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  Timer? _ping, _clock;
  int _tries = 0;
  bool closed = false;

  // what the room says
  String title = '', who = '', hostName = '', host = '', status = 'live', chat = 'all';
  int started = 0, count = 0, rec = 0;
  bool recording = false;
  List<Speaker> speakers = [];
  List<Map> hands = [];
  List<String> allowed = [];
  final List<LiveMsg> msgs = [];
  String? note; // a short line shown for a moment (an error or a change)
  int noteAt = 0;
  bool connected = false, ended = false;

  // listening
  RTCPeerConnection? _sub;
  String? _subSession;
  final Set<String> _pulled = {};
  bool _pulling = false;
  bool heard = false; // a voice has come

  // speaking
  RTCPeerConnection? _pub;
  MediaStream? _mic;
  bool speaking = false, micOn = true, invited = false, handUp = false, mutedByHost = false, busy = false;

  String get me => Account.I.uid;
  bool get isHost => me.isNotEmpty && me == host;
  bool get canWrite => Account.I.signedIn && (chat == 'all' || (chat == 'staff' && (isHost || Account.I.isStaff)) || (chat == 'off' && isHost));
  Duration get elapsed => started == 0 ? Duration.zero : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(started));

  static Future<LiveRoom> join(String id, {bool asHost = false}) async {
    if (current != null && current!.id != id) await current!.leave();
    if (current != null) return current!;
    final r = LiveRoom._(id);
    current = r;
    if (Player.I.playing) Player.I.toggle();
    await r._connect();
    r._clock = Timer.periodic(const Duration(seconds: 1), (_) => r.notifyListeners());
    return r;
  }

  void _say(String s) {
    note = s;
    noteAt = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
  }

  Future<void> _connect() async {
    if (closed) return;
    final base = kApi.replaceFirst('https://', 'wss://').replaceFirst('http://', 'ws://');
    try {
      final ws = WebSocketChannel.connect(Uri.parse('$base/live/room/$id'));
      _ws = ws;
      await ws.ready.timeout(const Duration(seconds: 15));
      _wsSub = ws.stream.listen(_onMsg, onDone: _lost, onError: (_) => _lost());
      final tok = await Account.I.token();
      ws.sink.add(jsonEncode({'t': 'hi', if (tok != null) 'token': tok, 'name': Account.I.name}));
      connected = true;
      _tries = 0;
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) => _send({'t': 'ping'}));
      notifyListeners();
    } catch (_) {
      _lost();
    }
  }

  void _lost() {
    connected = false;
    _ping?.cancel();
    if (closed || ended) return;
    notifyListeners();
    _tries++;
    if (_tries > 8) {
      _say('انقطع الاتصال بالبث.');
      return;
    }
    Future.delayed(Duration(seconds: _tries < 3 ? 2 : 5), _connect);
  }

  void _send(Map o) {
    try {
      _ws?.sink.add(jsonEncode(o));
    } catch (_) {}
  }

  void _onMsg(dynamic raw) {
    Map o;
    try {
      o = jsonDecode('$raw') as Map;
    } catch (_) {
      return;
    }
    switch (o['t']) {
      case 'state':
        title = '${o['title'] ?? ''}';
        who = '${o['who'] ?? ''}';
        hostName = '${o['hostName'] ?? ''}';
        host = '${o['host'] ?? ''}';
        status = '${o['status'] ?? 'live'}';
        chat = '${o['chat'] ?? 'all'}';
        started = (o['started'] as num?)?.toInt() ?? 0;
        count = (o['count'] as num?)?.toInt() ?? 0;
        rec = (o['rec'] as num?)?.toInt() ?? 0;
        recording = o['recording'] == true;
        speakers = [for (final s in (o['speakers'] as List? ?? const [])) Speaker(s as Map)];
        hands = [for (final h in (o['hands'] as List? ?? const [])) h as Map];
        allowed = [for (final a in (o['allowed'] as List? ?? const [])) '$a'];
        handUp = hands.any((h) => h['uid'] == me);
        if (status == 'ended') _end();
        _pullNew();
      case 'chat':
        msgs
          ..clear()
          ..addAll([for (final m in (o['list'] as List? ?? const [])) LiveMsg(m as Map)]);
      case 'msg':
        msgs.add(LiveMsg(o['m'] as Map));
        if (msgs.length > 300) msgs.removeRange(0, msgs.length - 300);
      case 'del':
        msgs.removeWhere((m) => m.id == (o['id'] as num).toInt());
      case 'err':
      case 'note':
        _say('${o['text']}');
        return;
      case 'go':
        invited = true;
        handUp = false;
      case 'stop':
        _stopSpeaking(tell: false);
        _say('انتهى وقت كلامك. جزاك الله خيرًا.');
      case 'mute':
        mutedByHost = o['on'] == true;
        _setMic(!mutedByHost && micOn);
      case 'ended':
        _end();
    }
    notifyListeners();
  }

  void _end() {
    if (ended) return;
    ended = true;
    status = 'ended';
    _stopSpeaking(tell: false);
    _closeSub();
    Lives.I.load(force: true);
    notifyListeners();
  }

  // ── listening ──
  Future<RTCPeerConnection> _newSub() async {
    final pc = await createPeerConnection({'iceServers': _ice, 'sdpSemantics': 'unified-plan', 'bundlePolicy': 'max-bundle'});
    pc.onTrack = (e) {
      heard = true;
      notifyListeners();
    };
    return pc;
  }

  Future<void> _pullNew() async {
    if (_pulling || ended || closed) return;
    final want = speakers.where((s) => s.uid != me && !_pulled.contains(s.track)).toList();
    if (want.isEmpty) return;
    _pulling = true;
    try {
      Map j;
      if (_subSession == null) {
        final r = await http.post(Uri.parse('$kApi/live/listen'), headers: {'content-type': 'application/json'}, body: jsonEncode({'id': id})).timeout(const Duration(seconds: 25));
        j = jsonDecode(r.body) as Map;
        if (j['error'] != null) throw '${j['error']}';
        _subSession = '${j['session']}';
        if (j['wait'] == true) {
          // no voice yet: the room's next state will bring it, and this session waits for it
          return;
        }
        for (final s in speakers) {
          if (s.uid != me) _pulled.add(s.track);
        }
      } else {
        final r = await http
            .post(Uri.parse('$kApi/live/pull'),
                headers: {'content-type': 'application/json'},
                body: jsonEncode({
                  'session': _subSession,
                  'tracks': [for (final s in want) {'session': s.session, 'track': s.track}]
                }))
            .timeout(const Duration(seconds: 25));
        j = jsonDecode(r.body) as Map;
        if (j['error'] != null) throw '${j['error']}';
        for (final s in want) {
          _pulled.add(s.track);
        }
      }
      if (j['sdp'] != null) {
        _sub ??= await _newSub();
        await _sub!.setRemoteDescription(RTCSessionDescription('${j['sdp']}', 'offer'));
        final ans = await _sub!.createAnswer();
        await _sub!.setLocalDescription(ans);
        await http.post(Uri.parse('$kApi/live/answer'),
            headers: {'content-type': 'application/json'}, body: jsonEncode({'session': _subSession, 'sdp': ans.sdp})).timeout(const Duration(seconds: 20));
        try {
          await Helper.setSpeakerphoneOn(true);
        } catch (_) {}
      }
    } catch (e) {
      _say('تعذّر وصول الصوت. نحاول مرة أخرى…');
      Future.delayed(const Duration(seconds: 4), () {
        if (!closed && !ended) _pullNew();
      });
    } finally {
      _pulling = false;
    }
    // a voice that came while this one was being joined
    if (speakers.any((s) => s.uid != me && !_pulled.contains(s.track))) _pullNew();
  }

  void _closeSub() {
    _sub?.close();
    _sub = null;
    _subSession = null;
    _pulled.clear();
  }

  // ── speaking ──
  /// The sheikh, or one he let speak, sends his voice. Returns a reason when it could not.
  Future<String?> speak() async {
    if (speaking || busy) return null;
    busy = true;
    notifyListeners();
    try {
      _mic = await navigator.mediaDevices.getUserMedia({
        'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
        'video': false,
      });
      final pc = await createPeerConnection({'iceServers': _ice, 'sdpSemantics': 'unified-plan', 'bundlePolicy': 'max-bundle'});
      _pub = pc;
      final track = _mic!.getAudioTracks().first;
      final tr = await pc.addTransceiver(
          track: track, kind: RTCRtpMediaType.RTCRtpMediaTypeAudio, init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendOnly, streams: [_mic!]));
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      final mid = tr.mid;
      final tok = await Account.I.token();
      final r = await http
          .post(Uri.parse('$kApi/live/publish'),
              headers: {'content-type': 'application/json', if (tok != null) 'authorization': 'Bearer $tok'}, body: jsonEncode({'id': id, 'sdp': offer.sdp, 'mid': mid}))
          .timeout(const Duration(seconds: 30));
      final j = jsonDecode(r.body) as Map;
      if (j['error'] != null) throw '${j['error']}';
      await pc.setRemoteDescription(RTCSessionDescription('${j['sdp']}', 'answer'));
      speaking = true;
      invited = false;
      micOn = true;
      try {
        await Helper.setSpeakerphoneOn(true);
      } catch (_) {}
      return null;
    } catch (e) {
      await _stopSpeaking(tell: false);
      final s = '$e';
      if (s.contains('Permission') || s.contains('NotAllowed') || s.contains('denied')) return 'اسمح للتطبيق باستعمال الميكروفون من إعدادات الجوال.';
      return s.length < 90 && !s.contains('Exception') ? s : 'تعذّر بدء الصوت. أعد المحاولة.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void _setMic(bool on) {
    for (final t in _mic?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = on;
    }
  }

  void toggleMic() {
    if (mutedByHost) {
      _say('الشيخ أوقف صوتك.');
      return;
    }
    micOn = !micOn;
    _setMic(micOn);
    notifyListeners();
  }

  Future<void> _stopSpeaking({bool tell = true}) async {
    if (tell && speaking) _send({'t': 'done'});
    speaking = false;
    invited = false;
    try {
      for (final t in _mic?.getTracks() ?? const <MediaStreamTrack>[]) {
        await t.stop();
      }
      await _mic?.dispose();
    } catch (_) {}
    _mic = null;
    await _pub?.close();
    _pub = null;
    notifyListeners();
  }

  Future<void> doneSpeaking() => _stopSpeaking();
  void declineInvite() {
    invited = false;
    _send({'t': 'done'});
    notifyListeners();
  }

  // ── the room's buttons ──
  void sendChat(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    _send({'t': 'chat', 'text': t});
  }

  void raiseHand(bool up) {
    handUp = up;
    _send({'t': 'hand', 'up': up});
    notifyListeners();
  }

  void accept(String uid) => _send({'t': 'accept', 'uid': uid});
  void drop(String uid) => _send({'t': 'drop', 'uid': uid});
  void lowerAll() => _send({'t': 'lower'});
  void mute(String uid, bool on) => _send({'t': 'mute', 'uid': uid, 'on': on});
  void setChat(String mode) => _send({'t': 'mode', 'chat': mode});
  void deleteMsg(int mid) => _send({'t': 'delmsg', 'id': mid});

  Future<String?> endLive() async {
    final j = await Lives.call('end', {'id': id});
    if (j['error'] != null) return '${j['error']}';
    _end();
    return null;
  }

  Future<void> leave() async {
    if (closed) return;
    closed = true;
    _ping?.cancel();
    _clock?.cancel();
    await _stopSpeaking(tell: true);
    _closeSub();
    await _wsSub?.cancel();
    try {
      await _ws?.sink.close();
    } catch (_) {}
    if (current == this) current = null;
    notifyListeners();
  }
}
