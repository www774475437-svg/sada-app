import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/live.dart';
import 'kit.dart';
import 'sign_in.dart';

const _ink = Color(0xFFF6EBD3);
const _dim = Color(0xFFC7B48C);
const _wood1 = Color(0xFF3A2416), _wood2 = Color(0xFF1C120C);

/// The live room: one dark wooden hall, a golden voice in its middle, the talk below.
/// No pictures of people anywhere: names are written, the voice is a ring of light.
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
  late final AnimationController _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  int _seen = 0, _lastNote = 0;
  bool _askedSpeak = false;

  @override
  void initState() {
    super.initState();
    _open();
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
    _wave.dispose();
    _text.dispose();
    _list.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    final r = room;
    if (r != null && r.isHost && !r.ended) {
      final end = await confirm(context, 'الخروج من البث', 'أنت الشيخ في هذا البث. هل تنهيه الآن؟ يُحفظ التسجيل ويظهر في «البثوث المسجّلة».',
          yes: 'أنهِ البث', danger: true);
      if (!end || !mounted) return;
      final why = await r.endLive();
      if (why != null && mounted) return toast(context, why, bad: true);
    }
    await r?.leave();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final r = room;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _leave();
      },
      child: Theme(
        data: Theme.of(context).copyWith(brightness: Brightness.dark),
        child: Scaffold(
          backgroundColor: _wood2,
          resizeToAvoidBottomInset: true,
          body: Stack(children: [
            const Positioned.fill(child: _Hall()),
            SafeArea(
              child: r == null
                  ? _loading()
                  : Column(children: [
                      _head(r),
                      _stage(r),
                      if (r.isHost && !r.ended) _hostBar(r),
                      if (!r.isHost && r.invited && !r.speaking) _invite(r),
                      if (!r.isHost && r.speaking) _speakingBar(r),
                      Expanded(child: _chat(r)),
                      if (!r.ended) _input(r) else _endedBar(),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _loading() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (failed == null) const CircularProgressIndicator(color: kGold) else const Icon(CupertinoIcons.wifi_exclamationmark, color: _dim, size: 40),
          const SizedBox(height: 16),
          Text(failed ?? 'جارٍ الدخول إلى البث…', style: const TextStyle(color: _ink, fontSize: 15)),
          const SizedBox(height: 20),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('رجوع', style: TextStyle(color: kGoldLight))),
        ]),
      );

  // ── the top: leave, the live mark and clock, listeners, share ──
  Widget _head(LiveRoom r) {
    final live = !r.ended && r.status == 'live';
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: Row(children: [
        _round(CupertinoIcons.chevron_down, _leave, tip: 'خروج'),
        const SizedBox(width: 8),
        if (live)
          _chip(Row(mainAxisSize: MainAxisSize.min, children: [
            Pulse(low: .35, child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle))),
            const SizedBox(width: 6),
            const Text('مباشر', style: TextStyle(color: _ink, fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(width: 8),
            Text(clock(r.elapsed.inSeconds), style: const TextStyle(color: _dim, fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
          ]))
        else
          _chip(Text(r.ended ? 'انتهى البث' : 'لم يبدأ بعد', style: const TextStyle(color: _dim, fontWeight: FontWeight.w700, fontSize: 13))),
        const Spacer(),
        _chip(Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(CupertinoIcons.headphones, size: 15, color: _dim),
          const SizedBox(width: 5),
          Text(fig(r.count), style: const TextStyle(color: _ink, fontWeight: FontWeight.w700, fontSize: 13)),
        ])),
        const SizedBox(width: 8),
        _round(CupertinoIcons.share, () => Share.share('${r.title}\n${r.who}\nبث مباشر الآن في تطبيق صدى السلفية\n$kApi/get'), tip: 'شارك'),
      ]),
    );
  }

  // ── the stage: the golden voice, the title, who speaks ──
  Widget _stage(LiveRoom r) {
    final voice = r.speakers.isNotEmpty && !r.ended;
    final hostTalks = r.speakers.any((s) => s.host && !s.muted);
    final talking = r.speakers.where((s) => !s.host).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
      child: Column(children: [
        SizedBox(
          height: 168,
          child: AnimatedBuilder(
            animation: _wave,
            builder: (_, __) => CustomPaint(
              painter: _VoicePainter(t: _wave.value, on: voice && (hostTalks || talking.isNotEmpty)),
              child: Center(
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(colors: [Color(0xFFF1D58E), kGold, Color(0xFF8A5E24)], stops: [0, .55, 1]),
                    boxShadow: [BoxShadow(color: kGold.withValues(alpha: voice ? .55 : .2), blurRadius: voice ? 34 : 14)],
                  ),
                  child: Icon(r.ended ? CupertinoIcons.checkmark_alt : (voice ? CupertinoIcons.waveform : CupertinoIcons.mic_fill), size: 40, color: _wood2),
                ),
              ),
            ),
          ),
        ),
        Text(r.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _ink, fontSize: 19, fontWeight: FontWeight.w800, height: 1.5)),
        if (r.who.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 2), child: Text(r.who, style: const TextStyle(color: kGoldLight, fontSize: 14.5, fontWeight: FontWeight.w600))),
        const SizedBox(height: 6),
        Text(
          r.ended
              ? 'انتهى البث. جزاكم الله خيرًا، والتسجيل في «البثوث المسجّلة».'
              : !r.connected
                  ? 'يُعاد الاتصال…'
                  : !voice
                      ? 'في انتظار صوت الشيخ…'
                      : (talking.isNotEmpty ? 'يتكلم الآن: ${talking.map((s) => s.name).join('، ')}' : (hostTalks ? 'الشيخ يتكلم' : 'الشيخ أوقف الصوت قليلًا')),
          textAlign: TextAlign.center,
          style: const TextStyle(color: _dim, fontSize: 13.5),
        ),
        if (r.recording && !r.ended)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 6, height: 6, decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('يُسجَّل · ${clock(r.rec)}', style: TextStyle(color: _dim.withValues(alpha: .8), fontSize: 12)),
            ]),
          ),
        if (talking.isNotEmpty || (r.isHost && r.speakers.length > 1)) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            for (final s in r.speakers.where((s) => !s.host)) _speakerChip(r, s),
          ]),
        ],
      ]),
    );
  }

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
        child: _chip(Row(mainAxisSize: MainAxisSize.min, children: [
          NameCircle(s.name, size: 24),
          const SizedBox(width: 7),
          Text(s.name, style: const TextStyle(color: _ink, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(width: 6),
          Icon(s.muted ? CupertinoIcons.mic_slash_fill : CupertinoIcons.mic_fill, size: 14, color: s.muted ? kRed : kGoldLight),
        ])),
      );

  // ── the sheikh's bar: his voice, hands, the talk, the end ──
  Widget _hostBar(LiveRoom r) {
    final hands = r.hands.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: _glass(
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _tool(
            r.speaking ? (r.micOn ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill) : CupertinoIcons.mic_circle,
            r.busy ? 'يتصل…' : (!r.speaking ? 'شغّل صوتي' : (r.micOn ? 'صوتي يعمل' : 'صوتي متوقف')),
            color: !r.speaking || !r.micOn ? kRed : kGoldLight,
            onTap: r.busy ? null : () => r.speaking ? r.toggleMic() : _hostSpeak(),
          ),
          _tool(CupertinoIcons.hand_raised_fill, hands == 0 ? 'الأيدي' : 'الأيدي ($hands)', color: hands > 0 ? kGoldLight : _dim, onTap: () => _handsSheet(r)),
          _tool(
            r.chat == 'all' ? CupertinoIcons.chat_bubble_2_fill : (r.chat == 'staff' ? CupertinoIcons.person_2_fill : CupertinoIcons.chat_bubble_2),
            r.chat == 'all' ? 'الدردشة للجميع' : (r.chat == 'staff' ? 'للمشرفين' : 'الدردشة مغلقة'),
            onTap: () async {
              final v = await showGlassMenuFrom<String>(context, [
                const MenuItem('all', 'للجميع', CupertinoIcons.chat_bubble_2_fill),
                const MenuItem('staff', 'للمشرفين فقط', CupertinoIcons.person_2_fill),
                const MenuItem('off', 'أغلقها', CupertinoIcons.nosign, kRed),
              ]);
              if (v != null) r.setChat(v);
            },
          ),
          _tool(CupertinoIcons.stop_circle_fill, 'أنهِ البث', color: kRed, onTap: () async {
            if (!await confirm(context, 'إنهاء البث', 'يتوقف البث عن الجميع ويُحفظ التسجيل في «البثوث المسجّلة».', yes: 'أنهِ', danger: true)) return;
            final why = await r.endLive();
            if (why != null && mounted) toast(context, why, bad: true);
          }),
        ]),
      ),
    );
  }

  void _handsSheet(LiveRoom r) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (_) => ListenableBuilder(
        listenable: r,
        builder: (c, _) => Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          decoration: BoxDecoration(color: const Color(0xFF2A1B12), borderRadius: BorderRadius.circular(26), border: Border.all(color: kGold.withValues(alpha: .3))),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Text('من رفع يده', style: TextStyle(color: _ink, fontSize: 17, fontWeight: FontWeight.w800)),
                const Spacer(),
                if (r.hands.isNotEmpty) TextButton(onPressed: r.lowerAll, child: const Text('أنزل الكل', style: TextStyle(color: _dim))),
              ]),
              const SizedBox(height: 4),
              const Text('حين تأذن لأحد يصله تنبيه، فإذا قبل سمعه الجميع. ويمكنك إنهاء كلامه متى شئت.', style: TextStyle(color: _dim, fontSize: 12.5, height: 1.7)),
              const SizedBox(height: 10),
              if (r.hands.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 22), child: Center(child: Text('لم يرفع أحد يده بعد.', style: TextStyle(color: _dim))))
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView(shrinkWrap: true, children: [
                    for (final h in r.hands)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(children: [
                          NameCircle('${h['name']}', size: 34),
                          const SizedBox(width: 10),
                          Expanded(child: Text('${h['name']}', style: const TextStyle(color: _ink, fontSize: 15, fontWeight: FontWeight.w600))),
                          if (r.allowed.contains('${h['uid']}'))
                            const Text('أُذن له', style: TextStyle(color: kGoldLight, fontSize: 12.5))
                          else
                            FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: kGold, foregroundColor: _wood2, visualDensity: VisualDensity.compact),
                              onPressed: () => r.accept('${h['uid']}'),
                              child: const Text('ائذن له', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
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
  Widget _invite(LiveRoom r) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        child: _glass(
          Column(children: [
            const Text('أذن لك الشيخ بالكلام', style: TextStyle(color: _ink, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('سيسمعك كل من في البث، وتُسجَّل كلماتك مع الدرس.', style: TextStyle(color: _dim, fontSize: 12.5)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: kGold, foregroundColor: _wood2, minimumSize: const Size.fromHeight(44)),
                  onPressed: r.busy
                      ? null
                      : () async {
                          final why = await r.speak();
                          if (why != null && mounted) toast(context, why, bad: true);
                        },
                  icon: const Icon(CupertinoIcons.mic_fill, size: 18),
                  label: Text(r.busy ? 'يتصل…' : 'تكلّم الآن', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(width: 10),
              TextButton(onPressed: r.declineInvite, child: const Text('ليس الآن', style: TextStyle(color: _dim))),
            ]),
          ]),
        ),
      );

  Widget _speakingBar(LiveRoom r) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
        child: _glass(Row(children: [
          Icon(r.micOn && !r.mutedByHost ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash_fill, color: r.micOn && !r.mutedByHost ? kGoldLight : kRed),
          const SizedBox(width: 10),
          Expanded(
              child: Text(r.mutedByHost ? 'أوقف الشيخ صوتك' : (r.micOn ? 'أنت تتكلم الآن، والجميع يسمعك' : 'صوتك متوقف'),
                  style: const TextStyle(color: _ink, fontWeight: FontWeight.w700))),
          _round(r.micOn ? CupertinoIcons.mic_slash : CupertinoIcons.mic, r.toggleMic, tip: 'الصوت'),
          const SizedBox(width: 8),
          TextButton(onPressed: r.doneSpeaking, child: const Text('أنهيت', style: TextStyle(color: kRed, fontWeight: FontWeight.w800))),
        ])),
      );

  // ── the talk ──
  Widget _chat(LiveRoom r) {
    final staff = Account.I.isStaff || r.isHost;
    final list = r.msgs.reversed.toList();
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 2, 10, 0),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .22),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: kGold.withValues(alpha: .14)),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(children: [
            const Icon(CupertinoIcons.chat_bubble_text_fill, size: 15, color: _dim),
            const SizedBox(width: 6),
            const Text('المجلس', style: TextStyle(color: _ink, fontWeight: FontWeight.w800, fontSize: 14)),
            const Spacer(),
            if (r.chat != 'all')
              Text(r.chat == 'staff' ? 'الكتابة للمشرفين الآن' : 'الكتابة مغلقة الآن', style: const TextStyle(color: _dim, fontSize: 12)),
          ]),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(
                  child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('اكتب سؤالك أو فائدة، وتأدّب في المجلس.\nلا روابط ولا أرقام.', textAlign: TextAlign.center, style: TextStyle(color: _dim, height: 1.9, fontSize: 13)),
                ))
              : ListView.builder(
                  controller: _list,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  itemCount: list.length,
                  itemBuilder: (_, i) => _Msg(list[i], me: list[i].uid == r.me, host: list[i].uid == r.host, onLong: staff ? () => _msgMenu(r, list[i]) : null),
                ),
        ),
      ]),
    );
  }

  Future<void> _msgMenu(LiveRoom r, LiveMsg m) async {
    HapticFeedback.selectionClick();
    final v = await showGlassMenuFrom<String>(context, [
      const MenuItem('copy', 'نسخ', CupertinoIcons.doc_on_doc),
      const MenuItem('del', 'احذف الرسالة', CupertinoIcons.trash, kRed),
    ]);
    if (v == 'copy') Clipboard.setData(ClipboardData(text: m.text));
    if (v == 'del') r.deleteMsg(m.id);
  }

  Widget _input(LiveRoom r) {
    final signed = Account.I.signedIn;
    final canHand = signed && !r.isHost && !r.speaking && !r.invited;
    return Container(
      color: Colors.black.withValues(alpha: .22),
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: EdgeInsets.fromLTRB(8, 6, 8, 8 + MediaQuery.of(context).padding.bottom * 0),
      child: Row(children: [
        if (canHand)
          _round(
            r.handUp ? CupertinoIcons.hand_raised_fill : CupertinoIcons.hand_raised,
            () {
              HapticFeedback.lightImpact();
              r.raiseHand(!r.handUp);
              toast(context, r.handUp ? 'رفعت يدك، وينتظر إذن الشيخ.' : 'أنزلت يدك.');
            },
            tip: 'ارفع يدك',
            on: r.handUp,
          ),
        if (canHand) const SizedBox(width: 6),
        Expanded(
          child: !signed
              ? GestureDetector(
                  onTap: () => ensureAccount(context, why: 'سجّل الدخول لتكتب في المجلس وترفع يدك.'),
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .07), borderRadius: BorderRadius.circular(22)),
                    child: const Text('سجّل الدخول لتشارك في المجلس', style: TextStyle(color: kGoldLight, fontWeight: FontWeight.w700)),
                  ),
                )
              : TextField(
                  controller: _text,
                  enabled: r.canWrite,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 400,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(r),
                  style: const TextStyle(color: _ink, fontSize: 15),
                  cursorColor: kGold,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: r.canWrite ? 'اكتب في المجلس…' : 'الكتابة مغلقة الآن',
                    hintStyle: const TextStyle(color: _dim),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: .07),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                  ),
                ),
        ),
        if (signed && r.canWrite) ...[
          const SizedBox(width: 6),
          _round(CupertinoIcons.arrow_up, () => _send(r), tip: 'أرسل', on: true),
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

  Widget _endedBar() => Padding(
        padding: const EdgeInsets.all(14),
        child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kGold, foregroundColor: _wood2, minimumSize: const Size.fromHeight(48)),
          onPressed: _leave,
          child: const Text('رجوع', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
      );

  // ── small pieces ──
  Widget _chip(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kGold.withValues(alpha: .22)),
        ),
        child: child,
      );

  Widget _glass(Widget child) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: kGold.withValues(alpha: .25)),
        ),
        child: child,
      );

  Widget _round(IconData icon, VoidCallback? onTap, {String? tip, bool on = false}) => Tooltip(
        message: tip ?? '',
        child: InkResponse(
          onTap: onTap,
          radius: 26,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? kGold : Colors.white.withValues(alpha: .09),
              border: Border.all(color: kGold.withValues(alpha: on ? 0 : .25)),
            ),
            child: Icon(icon, size: 19, color: on ? _wood2 : _ink),
          ),
        ),
      );

  Widget _tool(IconData icon, String label, {Color color = _ink, VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: _ink, fontSize: 11.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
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
    return GestureDetector(
      onLongPress: onLong,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          NameCircle(m.name, size: 30),
          const SizedBox(width: 9),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
              decoration: BoxDecoration(
                color: host ? kGold.withValues(alpha: .18) : (me ? Colors.white.withValues(alpha: .10) : Colors.white.withValues(alpha: .05)),
                borderRadius: BorderRadius.circular(16),
                border: host ? Border.all(color: kGold.withValues(alpha: .45)) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(m.name, overflow: TextOverflow.ellipsis, style: TextStyle(color: host ? kGoldLight : _dim, fontSize: 12.5, fontWeight: FontWeight.w800))),
                  if (tag.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: kGold.withValues(alpha: .25), borderRadius: BorderRadius.circular(8)),
                      child: Text(tag, style: const TextStyle(color: kGoldLight, fontSize: 10.5, fontWeight: FontWeight.w800)),
                    ),
                  ],
                  const Spacer(),
                  Text('${d.hour}:${d.minute.toString().padLeft(2, '0')}', style: TextStyle(color: _dim.withValues(alpha: .7), fontSize: 11)),
                ]),
                const SizedBox(height: 3),
                Text(m.text, style: const TextStyle(color: _ink, fontSize: 14.5, height: 1.6)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The room's walls: dark wood with a quiet golden rosette pattern.
class _Hall extends StatelessWidget {
  const _Hall();
  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_wood1, _wood2]),
        ),
        child: CustomPaint(painter: _RosettePainter()),
      );
}

class _RosettePainter extends CustomPainter {
  const _RosettePainter();
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = kGold.withValues(alpha: .07);
    const step = 74.0;
    for (var y = -step / 2; y < s.height + step; y += step) {
      for (var x = -step / 2; x < s.width + step; x += step) {
        final o = Offset(x + ((y / step).round().isOdd ? step / 2 : 0), y);
        c.drawCircle(o, step / 2, p);
        for (var k = 0; k < 8; k++) {
          final a = k * math.pi / 4;
          c.drawCircle(o + Offset(math.cos(a), math.sin(a)) * (step / 4), step / 4, p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Rings of light that spread from the voice while someone talks.
class _VoicePainter extends CustomPainter {
  final double t;
  final bool on;
  _VoicePainter({required this.t, required this.on});
  @override
  void paint(Canvas c, Size s) {
    final o = s.center(Offset.zero);
    if (!on) {
      c.drawCircle(o, 60, Paint()..color = kGold.withValues(alpha: .08));
      return;
    }
    for (var i = 0; i < 3; i++) {
      final f = (t + i / 3) % 1;
      final r = 48 + f * 40;
      c.drawCircle(
          o,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..color = kGold.withValues(alpha: (1 - f) * .5));
    }
    // a soft ring of bars around the circle, like a voice
    final bars = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = kGoldLight.withValues(alpha: .55);
    for (var k = 0; k < 36; k++) {
      final a = k * 2 * math.pi / 36;
      final h = 4 + 7 * (0.5 + 0.5 * math.sin(t * 2 * math.pi * 3 + k * 1.7)) * (0.6 + 0.4 * math.sin(k * 0.9));
      final d = Offset(math.cos(a), math.sin(a));
      c.drawLine(o + d * 52, o + d * (52 + h), bars);
    }
  }

  @override
  bool shouldRepaint(covariant _VoicePainter old) => old.t != t || old.on != on;
}
