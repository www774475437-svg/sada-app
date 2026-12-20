import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../services/forum.dart';
import '../services/player.dart';
import 'kit.dart';

String _mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Recording a voice message: it starts at once, shows the seconds, and is sent or thrown away.
/// Three minutes at most.
class VoiceRecorder extends StatefulWidget {
  final Future<void> Function(String b64, int secs) onSend;
  final VoidCallback onCancel;
  const VoiceRecorder({super.key, required this.onSend, required this.onCancel});
  @override
  State<VoiceRecorder> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorder> {
  final _rec = AudioRecorder();
  Timer? _t;
  int _secs = 0;
  String? _path;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    if (!await _rec.hasPermission()) {
      if (mounted) toast(context, 'اسمح للتطبيق بالميكروفون من إعدادات الجوال.', bad: true);
      widget.onCancel();
      return;
    }
    if (Player.I.playing) Player.I.toggle();
    final d = await getTemporaryDirectory();
    _path = '${d.path}/fv_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, sampleRate: 22050, numChannels: 1), path: _path!);
    HapticFeedback.mediumImpact();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _secs++);
      if (_secs >= 180) _send();
    });
  }

  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    _t?.cancel();
    final p = await _rec.stop();
    if (p == null || _secs < 1) {
      widget.onCancel();
      return;
    }
    setState(() {});
    final b = await File(p).readAsBytes();
    await widget.onSend(base64Encode(b), _secs);
    try {
      File(p).deleteSync();
    } catch (_) {}
  }

  Future<void> _cancel() async {
    _t?.cancel();
    await _rec.cancel();
    widget.onCancel();
  }

  @override
  void dispose() {
    _t?.cancel();
    _rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: kRed.withValues(alpha: .08), borderRadius: BorderRadius.circular(28)),
        child: Row(children: [
          IconButton(tooltip: 'إلغاء', icon: const Icon(CupertinoIcons.trash, color: kRed), onPressed: _sending ? null : _cancel),
          const Pulse(low: 0.4, child: Icon(CupertinoIcons.circle_fill, color: kRed, size: 12)),
          const SizedBox(width: 8),
          Text(_mmss(_secs), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(width: 8),
          Expanded(child: Text(_sending ? 'يُرسل…' : 'يسجّل… (ثلاث دقائق على الأكثر)', style: TextStyle(color: mutedOf(context), fontSize: 12.5))),
          SizedBox(
            width: 46,
            height: 46,
            child: Material(
              color: toneOf(context),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _sending ? null : _send,
                child: _sending
                    ? const Padding(padding: EdgeInsets.all(13), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(CupertinoIcons.paperplane_fill, color: Colors.white, size: 21),
              ),
            ),
          ),
        ]),
      );
}

/// A voice message in a card: play and pause, a line that fills, and its length.
class VoiceView extends StatefulWidget {
  final int id, secs;
  const VoiceView(this.id, this.secs, {super.key});
  @override
  State<VoiceView> createState() => _VoiceViewState();
}

class _VoiceViewState extends State<VoiceView> {
  static _VoiceViewState? _now; // only one voice plays at a time
  AudioPlayer? _p;
  final _subs = <StreamSubscription<dynamic>>[];
  bool _playing = false, _loading = false;
  int _pos = 0;
  late int _dur = widget.secs * 1000;

  AudioPlayer get _player {
    if (_p != null) return _p!;
    final p = AudioPlayer();
    _subs.add(p.onPositionChanged.listen((d) {
      if (mounted) setState(() => _pos = d.inMilliseconds);
    }));
    _subs.add(p.onDurationChanged.listen((d) {
      if (mounted && d.inMilliseconds > 0) setState(() => _dur = d.inMilliseconds);
    }));
    _subs.add(p.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playing = false;
          _pos = 0;
        });
      }
    }));
    return _p = p;
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _p?.pause();
      setState(() => _playing = false);
      return;
    }
    if (_now != null && _now != this) _now!._stop();
    _now = this;
    if (Player.I.playing) Player.I.toggle();
    setState(() => _loading = true);
    try {
      await _player.play(UrlSource(Forum.img(widget.id)), position: Duration(milliseconds: _pos));
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر تشغيل الرسالة الصوتية.', bad: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _stop() {
    _p?.pause();
    if (mounted) setState(() => _playing = false);
  }

  @override
  void dispose() {
    if (_now == this) _now = null;
    for (final s in _subs) {
      s.cancel();
    }
    _p?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tone = toneOf(context);
    final left = ((_dur - _pos) / 1000).ceil();
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
      decoration: BoxDecoration(color: tone.withValues(alpha: .1), borderRadius: BorderRadius.circular(28)),
      child: Row(children: [
        SizedBox(
          width: 42,
          height: 42,
          child: Material(
            color: tone,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _toggle,
              child: _loading
                  ? const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(_playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: Colors.white, size: 19),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: _dur <= 0 ? 0 : (_pos / _dur).clamp(0.0, 1.0), minHeight: 5, color: tone, backgroundColor: tone.withValues(alpha: .2)),
          ),
        ),
        const SizedBox(width: 10),
        Text(_mmss(_playing || _pos > 0 ? left : widget.secs), style: TextStyle(color: tone, fontWeight: FontWeight.w700, fontSize: 13)),
      ]),
    );
  }
}
