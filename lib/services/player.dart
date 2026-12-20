import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../data/api.dart';
import 'downloads.dart';
import 'store.dart';

/// The one player of the app: a series is given to it with the lesson to begin from, and the
/// lessons after it follow by themselves. It goes on with the screen off and shows on the lock screen.
class Player extends ChangeNotifier {
  Player._();
  static final Player I = Player._();

  final AudioPlayer _p = AudioPlayer();
  List<Lesson> queue = [];
  Series? series;
  int index = -1;
  bool playing = false, waiting = false;
  Duration position = Duration.zero, duration = Duration.zero, buffered = Duration.zero;
  String? problem; // a short reason when a lesson could not be played
  DateTime? sleepAt;
  Timer? _sleep;
  int _kept = 0;
  bool _started = false;

  Lesson? get current => index >= 0 && index < queue.length ? queue[index] : null;
  bool get active => current != null;
  bool get hasNext => index + 1 < queue.length;
  bool get hasPrev => index > 0;

  String titleOf(Lesson l) {
    final s = series;
    if (s == null) return l.title.isEmpty ? 'درس' : l.title;
    return l.number != null ? '${s.name} - ${l.label(s.name)}' : (l.title.isEmpty ? s.name : l.title);
  }

  void _start() {
    if (_started) return;
    _started = true;
    _p.playerStateStream.listen((st) {
      playing = st.playing && st.processingState != ProcessingState.completed;
      waiting = st.processingState == ProcessingState.loading || st.processingState == ProcessingState.buffering;
      if (st.processingState == ProcessingState.completed) {
        final c = current;
        if (c != null) Store.I.markHeard(c.src);
      }
      notifyListeners();
    });
    _p.positionStream.listen((d) {
      position = d;
      final c = current, s = series;
      if (c != null && s != null && (d.inSeconds - _kept).abs() >= 5) {
        if (playing && d.inSeconds > _kept) Store.I.addListen(((d.inSeconds - _kept) / (_p.speed <= 0 ? 1 : _p.speed)).round());
        _kept = d.inSeconds;
        Store.I.keepPlace(s.sid, c.src, d.inSeconds);
      }
      notifyListeners();
    });
    _p.bufferedPositionStream.listen((d) => buffered = d);
    _p.durationStream.listen((d) {
      duration = d ?? Duration.zero;
      notifyListeners();
    });
    _p.currentIndexStream.listen((i) {
      if (i == null || i == index || i >= queue.length) return;
      final before = current;
      if (before != null && position.inSeconds > 30 && duration.inSeconds > 0 && position.inSeconds >= duration.inSeconds - 20) {
        Store.I.markHeard(before.src);
      }
      index = i;
      _kept = 0;
      problem = null;
      final c = current, s = series;
      if (c != null && s != null) Store.I.keepPlace(s.sid, c.src, 0, silent: false);
      notifyListeners();
    });
    _p.errorStream.listen((e) => _failed());
  }

  void _failed() {
    problem = 'تعذّر تشغيل هذا الدرس الآن. جرّب درسًا آخر أو عُد إليه بعد قليل.';
    waiting = false;
    playing = false;
    notifyListeners();
  }

  /// Plays [all] beginning from the lesson at [at]; only the lessons that can be played are queued.
  Future<void> open(Series s, List<Lesson> all, Lesson first, {bool resume = true, int? at0}) async {
    _start();
    final list = all.where((l) => l.playable).toList();
    final at = list.indexWhere((l) => l.src == first.src);
    if (at < 0) return;
    series = s;
    queue = list;
    index = at;
    problem = null;
    waiting = true;
    position = Duration.zero;
    duration = Duration.zero;
    _kept = 0;
    notifyListeners();
    final from = at0 != null ? at0 + 3 : (resume && !Store.I.heard.contains(first.src) ? (Store.I.places[first.src] ?? 0) : 0);
    try {
      await _p.setAudioSources(
        [
          for (final l in list)
            AudioSource.uri(Downloads.I.pathOf(l.src) != null ? Uri.file(Downloads.I.pathOf(l.src)!) : Uri.parse(l.audioUrl),
                tag: MediaItem(id: '${l.src}', title: titleOf(l), album: s.name, artist: s.who.isEmpty ? 'مؤسسة صدى السلفية' : s.who))
        ],
        initialIndex: at,
        initialPosition: Duration(seconds: from > 5 ? from - 3 : 0),
      );
      await _p.setSpeed(Store.I.speed);
      Store.I.keepPlace(s.sid, first.src, from, silent: false);
      unawaited(_p.play());
    } catch (_) {
      _failed();
    }
  }

  void toggle() {
    if (!active) return;
    if (_p.playing) {
      _p.pause();
    } else {
      if (_p.processingState == ProcessingState.completed) _p.seek(Duration.zero, index: index);
      _p.play();
    }
  }

  void seek(Duration d) {
    if (d < Duration.zero) d = Duration.zero;
    if (duration > Duration.zero && d > duration) d = duration;
    _p.seek(d);
  }

  void jump(int seconds) => seek(position + Duration(seconds: seconds));
  void next() {
    if (hasNext) _p.seek(Duration.zero, index: index + 1);
  }

  void prev() {
    if (position.inSeconds > 5 || !hasPrev) {
      _p.seek(Duration.zero);
    } else {
      _p.seek(Duration.zero, index: index - 1);
    }
  }

  void goTo(int i) {
    if (i >= 0 && i < queue.length) {
      _p.seek(Duration.zero, index: i);
      _p.play();
    }
  }

  void setSpeed(double s) {
    Store.I.setSpeed(s);
    _p.setSpeed(s);
    notifyListeners();
  }

  /// Stops by itself after [minutes]; zero cancels it.
  void sleepIn(int minutes) {
    _sleep?.cancel();
    sleepAt = null;
    if (minutes > 0) {
      sleepAt = DateTime.now().add(Duration(minutes: minutes));
      _sleep = Timer(Duration(minutes: minutes), () {
        _p.pause();
        sleepAt = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  Future<void> close() async {
    _sleep?.cancel();
    sleepAt = null;
    final c = current, s = series;
    if (c != null && s != null) Store.I.keepPlace(s.sid, c.src, position.inSeconds, silent: false);
    await _p.stop();
    queue = [];
    index = -1;
    series = null;
    playing = false;
    notifyListeners();
  }
}
