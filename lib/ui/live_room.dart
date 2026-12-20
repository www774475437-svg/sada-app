import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/live.dart';
import '../services/more.dart';
import 'kit.dart';
import 'live_studio.dart';
import 'parts.dart';
import 'sign_in.dart';

const _wood1 = Color(0xFF5A2A1A), _wood2 = Color(0xFF2B1A12);

/// The live room, in the app's own look: the voice in a wooden card at the top, a circle of light that
/// grows and settles with the real loudness of the voice, the sheikh's buttons below it, then the talk.
/// No pictures of people anywhere: names are written, the voice is a circle of light.
class LiveRoomPage extends StatefulWidget {
  final String id;
  final bool host;
  const LiveRoomPage({super.key, required this.id, this.host = false});
  @override
  State<LiveRoomPage> createState() => _LiveRoomPageState();
}

class _LiveRoomPageState extends State<LiveRoomPage> with TickerProviderStateMixin {
  LiveRoom? room;
  String? failed;
  final _text = TextEditingController();
  final _list = ScrollController();
  late final AnimationController _beat = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  int _seen = 0, _lastNote = 0;
  bool _askedSpeak = false;
  Set<String> _hands = {};
  final Set<String> _blocked = {};

  @override
  void initState() {
    super.initState();
    _open();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _blocked.addAll(p.getStringList('live_blocked') ?? const []));
    });
  }

  Future<void> _open() async {
    try {
      final r = await LiveRoom.join(widget.id);
      if (!mounted) return;
      setState(() => room = r);
      r.addListener(_changed);
      if (widget.host) _hostSpeak();
    } catch (_) {
      if (mounted) setState(() => failed = 'تعذّر الدخول إلى البث.');
    }
  }

  Future<void> _hostSpeak() async {
    final r = room;
    if (r == null || r.speaking) return;
    final why = await r.speak();
    if (why != null && mounted) toast(context, why, bad: true);
  }

  void _changed() {
    final r = room!;
    if (r.note != null && r.noteAt != _lastNote && mounted) {
      _lastNote = r.noteAt;
      toast(context, r.note!, bad: r.note!.startsWith('تعذّر') || r.note!.startsWith('لا ') || r.note!.startsWith('انقطع'));
    }
    if (r.invited && !_askedSpeak && mounted) {
      _askedSpeak = true;
      HapticFeedback.mediumImpact();
    }
    if (!r.invited) _askedSpeak = false;
    // the sheikh hears of each new raised hand at once, without opening the list
    if (r.isHost) {
      final now = {for (final h in r.hands) '${h['uid']}'};
      for (final h in r.hands) {
        if (!_hands.contains('${h['uid']}') && mounted) {
          HapticFeedback.lightImpact();
          toast(context, '${h['name']} رفع يده');
        }
      }
      _hands = now;
    }
    if (r.msgs.length != _seen) {
      final grew = r.msgs.length > _seen;
      _seen = r.msgs.length;
      if (grew) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_list.hasClients && _list.position.pixels < 160) _list.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        });
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    room?.removeListener(_changed);
    _beat.dispose();
    _text.dispose();
    _list.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    final r = room;
    if (r != null && r.isHost && !r.ended) {
      final end = await confirm(context, 'الخروج من البث', 'أنت الشيخ في هذا البث. هل تنهيه الآن؟ يُحفظ التسجيل عندك لتحرّره وتنشره.', yes: 'أنهِ البث', danger: true);
      if (!end || !mounted) return;
      final why = await r.endLive();
      if (why != null && mounted) return toast(context, why, bad: true);
      return; // the ended card shows, with the way to the editor
    }
    await r?.leave();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _end(LiveRoom r) async {
    if (!await confirm(context, 'إنهاء البث', 'يتوقف البث عن الجميع، ويُحفظ التسجيل عندك لتقصّ منه ما شئت ثم تنشره.', yes: 'أنهِ', danger: true)) return;
    final why = await r.endLive();
    if (why != null && mounted) toast(context, why, bad: true);
  }

  @override
  Widget build(BuildContext context) {
    final r = room;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _leave();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          bottom: false,
          child: r == null
              ? _loading()
              : Column(children: [
                  _head(r),
                  // while he writes, the stage folds to one line so the talk keeps its room
                  if (MediaQuery.viewInsetsOf(context).bottom > 80) _small(r) else _stage(r),
                  if (r.isHost && !r.ended && MediaQuery.viewInsetsOf(context).bottom <= 80) _hostBar(r),
                  if (!r.isHost && r.invited && !r.speaking) _invite(r),
                  if (!r.isHost && r.speaking) _speakingBar(r),
                  if (r.ended) _endedCard(r),
                  Expanded(child: _chat(r)),
                  if (!r.ended) _input(r) else SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
                ]),
        ),
      ),
    );
  }

  Widget _loading() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (failed == null) CircularProgressIndicator(color: toneOf(context)) else Icon(CupertinoIcons.wifi_exclamationmark, color: mutedOf(context), size: 40),
          const SizedBox(height: 16),
          Text(failed ?? 'جارٍ الدخول إلى البث…', style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 20),
          SizedBox(width: 160, child: SoftButton(label: 'رجوع', soft: true, height: 46, onTap: () => Navigator.of(context).pop())),
        ]),
      );

  // ── the top: leave, the live mark and clock, listeners, share ──
  Widget _head(LiveRoom r) {
    final live = !r.ended && r.status == 'live';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
      child: Row(children: [
        GlassCircle(CupertinoIcons.chevron_down, size: 42, onTap: _leave, tip: 'خروج'),
        const SizedBox(width: 10),
        if (live)
          _pill(Row(mainAxisSize: MainAxisSize.min, children: [
            Pulse(low: .35, child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle))),
            const SizedBox(width: 6),
            const Text('مباشر', style: TextStyle(color: kRed, fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(width: 8),
            Text(clock(r.elapsed.inSeconds), style: TextStyle(color: mutedOf(context), fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()])),
          ]))
        else
          _pill(Text(r.ended ? 'انتهى البث' : 'لم يبدأ بعد', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700, fontSize: 13))),
        const Spacer(),
        _pill(Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(CupertinoIcons.person_2_fill, size: 15, color: toneOf(context)),
          const SizedBox(width: 5),
          Text(fig(r.ended ? math.max(r.count, r.endSeen) : r.count), style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w800, fontSize: 13.5)),
        ])),
        const SizedBox(width: 8),
        GlassCircle(CupertinoIcons.share, size: 42, onTap: () => Share.share('${r.title}\n${r.who}\nبث مباشر الآن في تطبيق صدى السلفية\n$kApi/get'), tip: 'شارك'),
      ]),
    );
  }

  Widget _pill(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark(context) ? .3 : .06), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: child,
      );

  // ── the stage: a wooden card with the voice circle, the title, who speaks ──
  Widget _stage(LiveRoom r) {
    final voice = r.speakers.isNotEmpty && !r.ended;
    final hostTalks = r.speakers.any((s) => s.host && !s.muted);
    final talking = r.speakers.where((s) => !s.host).toList();
    final status = r.ended
        ? 'انتهى البث. جزاكم الله خيرًا.'
        : !r.connected
            ? 'يُعاد الاتصال…'
            : !voice
                ? (r.isHost ? (r.busy ? 'يتصل صوتك…' : 'اضغط «صوتي» ليسمعك الناس') : 'في انتظار صوت الشيخ…')
                : (talking.isNotEmpty ? 'يتكلم الآن: ${talking.map((s) => s.name).join('، ')}' : (hostTalks ? 'الشيخ يتكلم' : 'الشيخ أوقف الصوت قليلًا'));
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [_wood1, _wood2]),
        boxShadow: [BoxShadow(color: _wood2.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 10))],
        border: Border.all(color: kGold.withValues(alpha: .35)),
      ),
      child: Column(children: [
        SizedBox(
          height: 176,
          child: AnimatedBuilder(
            animation: Listenable.merge([_beat, r.level]),
            builder: (_, __) => CustomPaint(
              size: const Size(double.infinity, 176),
              painter: VoiceOrb(t: _beat.value, level: voice ? r.level.value : 0, on: voice && (hostTalks || talking.isNotEmpty), ended: r.ended),
              child: Center(
                child: Icon(
                  r.ended ? CupertinoIcons.checkmark_alt : (voice ? CupertinoIcons.waveform : CupertinoIcons.mic_fill),
                  size: 38,
                  color: _wood2,
                ),
              ),
            ),
          ),
        ),
        Text(r.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.5)),
        if (r.who.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 2), child: Text(r.who, style: const TextStyle(color: kGoldLight, fontSize: 14.5, fontWeight: FontWeight.w700))),
        const SizedBox(height: 6),
        Text(status, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withValues(alpha: .72), fontSize: 13.5)),
        const SizedBox(height: 12),
        Row(children: [
          _figure(fig(r.ended ? math.max(r.count, r.endSeen) : r.count), r.ended ? 'حضروا' : 'يسمعون الآن'),
          _figure(clock(r.ended && r.rec > 0 ? r.rec : r.elapsed.inSeconds), 'المدة'),
          _figure(r.recording || r.rec > 0 ? clock(r.rec) : '—', 'التسجيل', dot: r.recording && !r.ended),
        ]),
        if (talking.isNotEmpty || (r.isHost && r.speakers.length > 1)) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final s in r.speakers.where((s) => !s.host)) _speakerChip(r, s),
          ]),
        ],
      ]),
    );
  }

  Widget _small(LiveRoom r) {
    final voice = r.speakers.isNotEmpty && !r.ended;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [_wood1, _wood2]),
      ),
      child: Row(children: [
        SizedBox(
          width: 52,
          height: 52,
          child: AnimatedBuilder(
            animation: Listenable.merge([_beat, r.level]),
            builder: (_, __) => Transform.scale(
              scale: .5,
              child: OverflowBox(
                maxWidth: 104,
                maxHeight: 104,
                child: CustomPaint(size: const Size(104, 104), painter: VoiceOrb(t: _beat.value, level: voice ? r.level.value : 0, on: voice)),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15)),
            if (r.who.isNotEmpty) Text(r.who, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kGoldLight, fontSize: 12.5)),
          ]),
        ),
      ]),
    );
  }

  Widget _figure(String n, String label, {bool dot = false}) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08), borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (dot) ...[Pulse(low: .3, child: Container(width: 6, height: 6, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle))), const SizedBox(width: 5)],
              Text(n, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: 11.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      );

  Widget _speakerChip(LiveRoom r, Speaker s) => GestureDetector(
        onTap: !r.isHost
            ? null
            : () async {
                final v = await showGlassMenuFrom<String>(context, [
                  MenuItem('mute', s.muted ? 'أعد صوته' : 'أوقف صوته', s.muted ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill),
                  const MenuItem('drop', 'أنهِ كلامه', CupertinoIcons.xmark_circle_fill, kRed),
                ]);
                if (v == 'mute') r.mute(s.uid, !s.muted);
                if (v == 'drop') r.drop(s.uid);
              },
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            NameCircle(s.name, size: 24),
            const SizedBox(width: 7),
            Text(s.name, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(width: 6),
            Icon(s.muted ? CupertinoIcons.mic_slash_fill : CupertinoIcons.mic_fill, size: 14, color: s.muted ? kRed : kGoldLight),
          ]),
        ),
      );

  // ── the sheikh's buttons: the app's own round glass buttons, with a word under each ──
  Widget _hostBar(LiveRoom r) {
    final hands = r.hands.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        _ctl(
          r.speaking ? (r.micOn ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill) : CupertinoIcons.mic_circle,
          r.busy ? 'يتصل…' : (!r.speaking ? 'شغّل صوتي' : (r.micOn ? 'صوتي' : 'صوتي متوقف')),
          color: !r.speaking || !r.micOn ? kRed : kGreen,
          onTap: r.busy ? null : () => r.speaking ? r.toggleMic() : _hostSpeak(),
        ),
        _ctl(CupertinoIcons.hand_raised_fill, 'الأيدي', badge: hands, color: hands > 0 ? toneOf(context) : null, onTap: () => _handsSheet(r)),
        _ctl(
          r.chat == 'all' ? CupertinoIcons.chat_bubble_2_fill : (r.chat == 'staff' ? CupertinoIcons.person_2_fill : CupertinoIcons.chat_bubble_2),
          r.chat == 'all' ? 'التعليقات' : (r.chat == 'staff' ? 'للمشرفين' : 'مغلقة'),
          color: r.chat == 'off' ? kRed : null,
          onTap: () async {
            final v = await showGlassMenuFrom<String>(context, [
              const MenuItem('all', 'التعليقات للجميع', CupertinoIcons.chat_bubble_2_fill),
              const MenuItem('staff', 'للمشرفين فقط', CupertinoIcons.person_2_fill),
              const MenuItem('off', 'أغلق التعليقات', CupertinoIcons.nosign, kRed),
            ]);
            if (v != null) r.setChat(v);
          },
        ),
        _ctl(CupertinoIcons.stop_fill, 'أنهِ البث', color: kRed, onTap: () => _end(r)),
      ]),
    );
  }

  Widget _ctl(IconData icon, String label, {Color? color, int badge = 0, VoidCallback? onTap}) => SizedBox(
        width: 78,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            GlassCircle(icon, size: 58, color: color, onTap: onTap),
            if (badge > 0)
              PositionedDirectional(
                top: -2,
                end: -2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white, width: 1.5)),
                  child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: inkOf(context))),
        ]),
      );

  void _handsSheet(LiveRoom r) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (_) => ListenableBuilder(
        listenable: r,
        builder: (c, _) => SafeArea(
          top: false,
          child: Sheet(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Text('من رفع يده', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Spacer(),
                if (r.hands.isNotEmpty) TopPill(icon: CupertinoIcons.hand_raised_slash, label: 'أنزل الكل', onTap: r.lowerAll),
              ]),
              const SizedBox(height: 6),
              Text('حين تأذن لأحد يصله تنبيه، فإذا قبل سمعه الجميع وسُجّل صوته مع الدرس. وتنهي كلامه متى شئت.',
                  style: TextStyle(color: mutedOf(c), fontSize: 13, height: 1.7)),
              const SizedBox(height: 10),
              if (r.hands.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('لم يرفع أحد يده بعد.', style: TextStyle(color: mutedOf(c)))))
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView(shrinkWrap: true, children: [
                    for (final h in r.hands)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          NameCircle('${h['name']}', size: 36),
                          const SizedBox(width: 10),
                          Expanded(child: Text('${h['name']}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600))),
                          if (r.allowed.contains('${h['uid']}'))
                            Text('أُذن له', style: TextStyle(color: toneOf(c), fontSize: 13, fontWeight: FontWeight.w700))
                          else
                            SizedBox(width: 110, child: SoftButton(label: 'ائذن له', icon: CupertinoIcons.mic_fill, height: 40, onTap: () => r.accept('${h['uid']}'))),
                        ]),
                      ),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  // ── a listener the sheikh let speak ──
  Widget _invite(LiveRoom r) => Sheet(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(children: [
          const Text('أذن لك الشيخ بالكلام', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('سيسمعك كل من في البث، وتُسجَّل كلماتك مع الدرس.', style: TextStyle(color: mutedOf(context), fontSize: 13)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              flex: 3,
              child: SoftButton(
                label: r.busy ? 'يتصل…' : 'تكلّم الآن',
                icon: CupertinoIcons.mic_fill,
                height: 48,
                onTap: r.busy
                    ? null
                    : () async {
                        final why = await r.speak();
                        if (why != null && mounted) toast(context, why, bad: true);
                      },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: SoftButton(label: 'ليس الآن', soft: true, height: 48, onTap: r.declineInvite)),
          ]),
        ]),
      );

  Widget _speakingBar(LiveRoom r) => Sheet(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        child: Row(children: [
          Icon(r.micOn && !r.mutedByHost ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill, color: r.micOn && !r.mutedByHost ? kGreen : kRed),
          const SizedBox(width: 10),
          Expanded(
              child: Text(r.mutedByHost ? 'أوقف الشيخ صوتك' : (r.micOn ? 'أنت تتكلم الآن، والجميع يسمعك' : 'صوتك متوقف'),
                  style: const TextStyle(fontWeight: FontWeight.w700))),
          GlassCircle(r.micOn ? CupertinoIcons.mic_slash : CupertinoIcons.mic, size: 40, onTap: r.toggleMic, tip: 'الصوت'),
          const SizedBox(width: 8),
          SizedBox(width: 86, child: SoftButton(label: 'أنهيت', color: kRed, height: 40, onTap: r.doneSpeaking)),
        ]),
      );

  // ── when it ends: the sheikh goes on to trim and publish; the listener goes back ──
  Widget _endedCard(LiveRoom r) {
    if (!r.isHost) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: SoftButton(label: 'رجوع', soft: true, height: 50, onTap: _leave),
      );
    }
    return Sheet(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconSquare(CupertinoIcons.waveform, size: 38, color: kGreen),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('حُفظ التسجيل عندك', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text('لا يراه الناس حتى تنشره. قصّ منه ما لا تريد، وسمّه، ثم انشره.', style: TextStyle(fontSize: 13, height: 1.6, color: mutedOf(context))),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        SoftButton(
          label: 'حرّر التسجيل وانشره',
          icon: CupertinoIcons.scissors,
          height: 50,
          onTap: () async {
            final id = r.id;
            await r.leave();
            if (!mounted) return;
            Navigator.of(context).pop();
            if (mounted) pushOver(context, LiveEditorPage(id: id));
          },
        ),
        const SizedBox(height: 8),
        SoftButton(label: 'لاحقًا', soft: true, height: 46, onTap: _leave),
      ]),
    );
  }

  // ── the talk ──
  Widget _chat(LiveRoom r) {
    final staff = Account.I.isStaff || r.isHost || r.isMod;
    final list = r.msgs.reversed.where((m) => !_blocked.contains(m.uid)).toList();
    return Sheet(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: EdgeInsets.zero,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
          child: Row(children: [
            Icon(CupertinoIcons.chat_bubble_text_fill, size: 16, color: toneOf(context)),
            const SizedBox(width: 6),
            const Text('المجلس', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const Spacer(),
            if (r.isMod && !r.isHost && !r.ended)
              TopPill(
                icon: r.chat == 'off' ? CupertinoIcons.nosign : CupertinoIcons.chat_bubble_2,
                label: r.chat == 'all' ? 'التعليقات للجميع' : (r.chat == 'staff' ? 'للمشرفين' : 'مغلقة'),
                onTap: () async {
                  final v = await showGlassMenuFrom<String>(context, [
                    const MenuItem('all', 'التعليقات للجميع', CupertinoIcons.chat_bubble_2_fill),
                    const MenuItem('staff', 'للمشرفين فقط', CupertinoIcons.person_2_fill),
                    const MenuItem('off', 'أغلق التعليقات', CupertinoIcons.nosign, kRed),
                  ]);
                  if (v != null) r.setChat(v);
                },
              )
            else if (r.chat != 'all')
              Text(r.chat == 'staff' ? 'الكتابة للمشرفين الآن' : 'التعليقات مغلقة الآن', style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('اكتب سؤالك أو فائدة، وتأدّب في المجلس.\nلا روابط ولا أرقام.',
                      textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.9, fontSize: 13.5)),
                ))
              : ListView.builder(
                  controller: _list,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _Msg(list[i], me: list[i].uid == r.me, host: list[i].uid == r.host, onLong: () => staff ? _msgMenu(r, list[i]) : _userMenu(r, list[i])),
                ),
        ),
      ]),
    );
  }

  /// Any listener can report a comment to the supervisors, or hide its writer for himself.
  Future<void> _userMenu(LiveRoom r, LiveMsg m) async {
    if (m.uid == r.me) return;
    HapticFeedback.selectionClick();
    final v = await showGlassMenuFrom<String>(context, [
      const MenuItem('copy', 'نسخ', CupertinoIcons.doc_on_doc),
      const MenuItem('report', 'إبلاغ عن التعليق', CupertinoIcons.flag, kRed),
      const MenuItem('block', 'حجب كاتبه عني', CupertinoIcons.hand_raised_slash),
    ]);
    if (!mounted) return;
    if (v == 'copy') Clipboard.setData(ClipboardData(text: m.text));
    if (v == 'report') {
      if (!await ensureAccount(context, why: 'سجّل الدخول ليصل بلاغك.') || !mounted) return;
      final j = await More.I.call('report', {'kind': 'تعليق في البث', 'title': m.text, 'series': r.title, 'who': r.who, 'note': 'كاتبه: ${m.name}'});
      if (mounted) toast(context, j['error'] != null ? '${j['error']}' : 'وصل بلاغك إلى المشرفين.', bad: j['error'] != null);
    }
    if (v == 'block') {
      setState(() => _blocked.add(m.uid));
      final p = await SharedPreferences.getInstance();
      await p.setStringList('live_blocked', _blocked.toList());
      if (mounted) toast(context, 'لن تظهر لك تعليقات ${m.name}.');
    }
  }

  Future<void> _msgMenu(LiveRoom r, LiveMsg m) async {
    HapticFeedback.selectionClick();
    final v = await showGlassMenuFrom<String>(context, [
      const MenuItem('copy', 'نسخ', CupertinoIcons.doc_on_doc),
      if (r.isHost && m.uid.isNotEmpty && m.uid != r.me && m.uid != r.host) const MenuItem('mod', 'اجعله مشرفًا على التعليقات', CupertinoIcons.person_badge_plus),
      const MenuItem('del', 'احذف التعليق', CupertinoIcons.trash, kRed),
    ]);
    if (v == 'copy') Clipboard.setData(ClipboardData(text: m.text));
    if (v == 'del') r.deleteMsg(m.id);
    if (v == 'mod' && mounted) {
      if (!await confirm(context, 'مشرف التعليقات', '«${m.name}» يحذف التعليقات، ويفتحها ويغلقها في بثوثك. وتزيله من صفحتك متى شئت.', yes: 'اجعله مشرفًا')) return;
      final j = await Lives.call('mods', {'uid': m.uid, 'name': m.name, 'on': true});
      if (mounted) toast(context, j['error'] != null ? '${j['error']}' : 'صار «${m.name}» مشرفًا على تعليقاتك. يظهر له ذلك حين يدخل البث القادم.', bad: j['error'] != null);
    }
  }

  Widget _input(LiveRoom r) {
    final signed = Account.I.signedIn;
    final canHand = signed && !r.isHost && !r.speaking && !r.invited;
    final dark = isDark(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 2, 14, 10 + MediaQuery.of(context).padding.bottom * .6),
      child: Row(children: [
        if (canHand) ...[
          GlassCircle(
            r.handUp ? CupertinoIcons.hand_raised_fill : CupertinoIcons.hand_raised,
            size: 46,
            color: r.handUp ? toneOf(context) : null,
            tip: 'ارفع يدك',
            onTap: () {
              HapticFeedback.lightImpact();
              r.raiseHand(!r.handUp);
              toast(context, r.handUp ? 'رفعت يدك، وينتظر إذن الشيخ.' : 'أنزلت يدك.');
            },
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: !signed
              ? SoftButton(label: 'سجّل الدخول لتشارك في المجلس', soft: true, height: 46, onTap: () => ensureAccount(context, why: 'سجّل الدخول لتكتب في المجلس وترفع يدك.'))
              : TextField(
                  controller: _text,
                  enabled: r.canWrite,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 400,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(r),
                  style: const TextStyle(fontSize: 15),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: r.canWrite ? 'اكتب في المجلس…' : 'التعليقات مغلقة الآن',
                    hintStyle: TextStyle(color: mutedOf(context)),
                    filled: true,
                    fillColor: dark ? const Color(0xFF1C1C1E) : Colors.white,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                ),
        ),
        if (signed && r.canWrite) ...[
          const SizedBox(width: 8),
          GlassCircle(CupertinoIcons.arrow_up, size: 46, color: toneOf(context), onTap: () => _send(r), tip: 'أرسل'),
        ],
      ]),
    );
  }

  void _send(LiveRoom r) {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    r.sendChat(t);
    _text.clear();
  }
}

class _Msg extends StatelessWidget {
  final LiveMsg m;
  final bool me, host;
  final VoidCallback? onLong;
  const _Msg(this.m, {required this.me, required this.host, this.onLong});
  @override
  Widget build(BuildContext context) {
    final d = DateTime.fromMillisecondsSinceEpoch(m.at);
    final tag = host || m.tag == 'host' ? 'الشيخ' : (m.tag == 'staff' ? 'مشرف' : '');
    final dark = isDark(context);
    final tone = toneOf(context);
    return GestureDetector(
      onLongPress: onLong,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          NameCircle(m.name, size: 30),
          const SizedBox(width: 9),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
              decoration: BoxDecoration(
                color: host ? tone.withValues(alpha: .12) : (dark ? Colors.white.withValues(alpha: me ? .10 : .05) : (me ? const Color(0xFFEFEBE3) : const Color(0xFFF2F2F7))),
                borderRadius: BorderRadius.circular(18),
                border: host ? Border.all(color: tone.withValues(alpha: .4)) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(m.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: host ? tone : mutedOf(context), fontSize: 12.5, fontWeight: FontWeight.w800))),
                  if (tag.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(color: tone.withValues(alpha: .16), borderRadius: BorderRadius.circular(8)),
                      child: Text(tag, style: TextStyle(color: tone, fontSize: 10.5, fontWeight: FontWeight.w800)),
                    ),
                  ],
                  const Spacer(),
                  Text('${d.hour}:${d.minute.toString().padLeft(2, '0')}', style: TextStyle(color: mutedOf(context), fontSize: 11)),
                ]),
                const SizedBox(height: 3),
                Text(m.text, style: const TextStyle(fontSize: 14.5, height: 1.6)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The voice: a round of light in the app's gold. It breathes slowly when quiet, and when the voice comes it
/// swells and its soft edge ripples with the real loudness, like the phone's own voice circle. No lines, no bars.
class VoiceOrb extends CustomPainter {
  final double t, level;
  final bool on, ended;
  VoiceOrb({required this.t, required this.level, required this.on, this.ended = false});

  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    const base = 44.0;
    final lv = on ? level.clamp(0.0, 1.0) : 0.0;
    final breath = 0.5 + 0.5 * math.sin(t * 2 * math.pi * 2);

    // the glow far around it
    c.drawCircle(
        o,
        base * (1.9 + lv * .5),
        Paint()
          ..shader = RadialGradient(colors: [kGold.withValues(alpha: on ? .30 + lv * .25 : .14), kGold.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: o, radius: base * (1.9 + lv * .5))));

    // three soft rounds, each a little larger and lighter, moving with the voice
    for (var i = 3; i >= 1; i--) {
      final grow = on ? (lv * (0.18 + i * 0.16) + 0.04 * math.sin(t * 2 * math.pi * (3 + i) + i)) : 0.03 * breath * i;
      final r = base * (1 + i * 0.16 + grow);
      final path = _blob(o, r, on ? lv * (2.5 + i * 1.6) : 0.6, t * (1 + i * .35) + i * .7);
      c.drawPath(path, Paint()..color = Color.lerp(kGoldLight, kGold, i / 3)!.withValues(alpha: ended ? .10 : (0.13 + (on ? lv * .12 : 0)) * (4 - i) / 2));
    }

    // the heart of it
    final heart = base * (1 + (on ? lv * .10 : .02 * breath));
    c.drawCircle(
        o,
        heart,
        Paint()
          ..shader = const RadialGradient(colors: [Color(0xFFF4DEA0), kGold, kGoldDeep], stops: [0, .6, 1], center: Alignment(-.2, -.3))
              .createShader(Rect.fromCircle(center: o, radius: heart)));
    c.drawCircle(
        o,
        heart,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = Colors.white.withValues(alpha: .45));
  }

  /// A round whose edge gently waves, smoothly, never a jagged line.
  Path _blob(Offset o, double r, double amp, double ph) {
    final p = Path();
    const n = 72;
    for (var k = 0; k <= n; k++) {
      final a = k * 2 * math.pi / n;
      final w = amp * (math.sin(a * 3 + ph * 2 * math.pi) * .6 + math.sin(a * 5 - ph * 2 * math.pi * 1.3) * .4);
      final pt = o + Offset(math.cos(a), math.sin(a)) * (r + w);
      if (k == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    return p..close();
  }

  @override
  bool shouldRepaint(covariant VoiceOrb old) => old.t != t || old.level != level || old.on != on || old.ended != ended;
}
