import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/downloads.dart';
import '../services/live.dart';
import '../services/player.dart';
import 'kit.dart';
import 'live_room.dart';
import 'parts.dart';
import 'sign_in.dart';

const _months = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// «الخميس 24 ديسمبر · 8:30 م»
String liveWhen(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12, m = d.minute.toString().padLeft(2, '0'), ap = d.hour < 12 ? 'ص' : 'م';
  final today = DateTime(now.year, now.month, now.day), day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  final name = diff == 0 ? 'اليوم' : (diff == 1 ? 'غدًا' : (diff == -1 ? 'أمس' : '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}'));
  return '$name · $h:$m $ap';
}

/// The lives section: what is on now, what is coming, and what was kept.
class LiveTab extends StatefulWidget {
  final ScrollController controller;
  const LiveTab({super.key, required this.controller});
  @override
  State<LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends State<LiveTab> {
  @override
  void initState() {
    super.initState();
    Lives.I.start();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: Listenable.merge([Lives.I, Account.I, Player.I]),
      builder: (context, _) {
        final L = Lives.I, acc = Account.I;
        return RefreshIndicator(
          color: toneOf(context),
          onRefresh: () => L.load(force: true),
          child: ListView(
            controller: widget.controller,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: EdgeInsets.only(top: top, bottom: barRoom(context)),
            children: [
              const PageHead(title: 'البث المباشر'),
              if (!L.loaded)
                const Padding(padding: EdgeInsets.only(top: 80), child: Waiting())
              else ...[
                if (L.failed && L.live.isEmpty && L.past.isEmpty)
                  Waiting(failed: true, onRetry: () => L.load(force: true))
                else ...[
                  for (final l in L.live) LiveNowCard(l),
                  if (L.live.isEmpty) const _Quiet(),
                  if (acc.canLive) _HostCard(on: L.on),
                  if (L.soon.isNotEmpty)
                    GroupCard(title: 'جدول البثوث', children: [for (final l in L.soon) _SoonTile(l)]),
                  if (L.past.isNotEmpty) ...[
                    SectionHead('البثوث المسجّلة'),
                    RowsCard(indent: 70, children: [for (final l in L.past) _PastTile(l, all: L.past)]),
                  ],
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

/// When nothing is on: a calm card with a slow wave, and the next appointment if there is one.
class _Quiet extends StatelessWidget {
  const _Quiet();
  @override
  Widget build(BuildContext context) {
    final next = Lives.I.soon.isEmpty ? null : Lives.I.soon.first;
    return Sheet(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
      child: Column(children: [
        SizedBox(height: 46, width: 120, child: Bars(moving: false, color: toneOf(context).withValues(alpha: .55))),
        const SizedBox(height: 12),
        const Text('لا بثّ الآن', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          next == null ? 'حين يبدأ أحد المشايخ درسًا مباشرًا يظهر هنا، فتسمعه وتشارك في المجلس.' : 'البث القادم: ${next.title}\n${liveWhen(next.at)}',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.8, color: mutedOf(context)),
        ),
      ]),
    );
  }
}

/// A live lesson on now: red, breathing, one tap to enter.
class LiveNowCard extends StatelessWidget {
  final LiveInfo l;
  const LiveNowCard(this.l);
  @override
  Widget build(BuildContext context) {
    final mins = l.started == 0 ? 0 : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(l.started)).inMinutes;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: GestureDetector(
        onTap: () => openLive(context, l.id),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF5A2A1A), Color(0xFF2B1A12)]),
            boxShadow: [BoxShadow(color: kRed.withValues(alpha: .25), blurRadius: 24, offset: const Offset(0, 10))],
            border: Border.all(color: kGold.withValues(alpha: .35)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const _LivePill(),
              const Spacer(),
              Icon(CupertinoIcons.time, size: 15, color: Colors.white.withValues(alpha: .7)),
              const SizedBox(width: 4),
              Text(mins < 1 ? 'بدأ الآن' : 'منذ ${span(mins * 60)}', style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: .75))),
            ]),
            const SizedBox(height: 14),
            Text(l.title, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.5)),
            if (l.who.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(l.who, style: const TextStyle(color: kGoldLight, fontSize: 14.5, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 14),
            Row(children: [
              SizedBox(width: 54, height: 26, child: Bars(moving: true, color: kGoldLight)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(color: kGold, borderRadius: BorderRadius.circular(22)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(CupertinoIcons.headphones, size: 18, color: Color(0xFF2B1A12)),
                  SizedBox(width: 6),
                  Text('ادخل واستمع', style: TextStyle(color: Color(0xFF2B1A12), fontWeight: FontWeight.w800, fontSize: 14.5)),
                ]),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _LivePill extends StatelessWidget {
  const _LivePill();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(14)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Pulse(low: .4, child: Container(width: 7, height: 7, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))),
          const SizedBox(width: 6),
          const Text('مباشر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ]),
      );
}

/// What the sheikh (or one the developer let) sees: start now, or set a time.
class _HostCard extends StatelessWidget {
  final bool on;
  const _HostCard({required this.on});
  @override
  Widget build(BuildContext context) => GroupCard(title: 'للشيخ', children: [
        if (!on)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text('خادم البث يُجهَّز الآن. سيعمل البث حين يكتمل.', style: TextStyle(fontSize: 13.5, height: 1.7, color: mutedOf(context))),
          ),
        GroupTile(
          icon: CupertinoIcons.mic_circle_fill,
          color: kRed,
          title: 'ابدأ بثًّا الآن',
          subtitle: 'يُسجَّل الدرس كله ويُحفظ بعد انتهائه',
          onTap: on ? () => startLive(context) : null,
        ),
        GroupTile(
          icon: CupertinoIcons.calendar_badge_plus,
          title: 'أضف موعدًا إلى الجدول',
          subtitle: 'يراه الناس قبل البث فيستعدون له',
          onTap: () => scheduleLive(context),
        ),
      ]);
}

class _SoonTile extends StatelessWidget {
  final LiveInfo l;
  const _SoonTile(this.l);
  @override
  Widget build(BuildContext context) {
    final mine = Account.I.isDev || (Account.I.canLive && Lives.I.soon.contains(l));
    return GroupTile(
      icon: CupertinoIcons.calendar,
      title: l.title,
      subtitle: [liveWhen(l.at), if (l.who.isNotEmpty) l.who].join('\n'),
      trailing: mine ? Icon(CupertinoIcons.ellipsis, color: mutedOf(context)) : null,
      onTap: !mine
          ? null
          : () async {
              final v = await showGlassMenuFrom<String>(context, [
                if (Lives.I.on) const MenuItem('start', 'ابدأه الآن', CupertinoIcons.mic_fill, kRed),
                const MenuItem('rename', 'غيّر العنوان', CupertinoIcons.pencil),
                const MenuItem('del', 'احذف الموعد', CupertinoIcons.trash, kRed),
              ]);
              if (!context.mounted) return;
              if (v == 'start') return startLive(context, from: l);
              if (v == 'rename') {
                final t = await askText(context, 'عنوان البث', initial: l.title);
                if (t == null || !context.mounted) return;
                final j = await Lives.call('rename', {'id': l.id, 'title': t});
                if (context.mounted && j['error'] != null) toast(context, '${j['error']}', bad: true);
              }
              if (v == 'del') {
                if (!await confirm(context, 'حذف الموعد', 'يُحذف «${l.title}» من الجدول.', yes: 'احذف', danger: true)) return;
                final j = await Lives.call('unschedule', {'id': l.id});
                if (context.mounted && j['error'] != null) toast(context, '${j['error']}', bad: true);
              }
              Lives.I.load(force: true);
            },
    );
  }
}

/// A kept live lesson: play it like any lesson, keep it on the phone, share it.
class _PastTile extends StatelessWidget {
  final LiveInfo l;
  final List<LiveInfo> all;
  const _PastTile(this.l, {required this.all});
  @override
  Widget build(BuildContext context) {
    final lesson = l.lesson();
    final p = Player.I;
    final on = p.current?.src == lesson.src;
    final kept = Downloads.I.pathOf(lesson.src) != null;
    return InkWell(
      onTap: () => _play(lesson),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(shape: BoxShape.circle, color: toneOf(context).withValues(alpha: .12)),
            child: Icon(on && p.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: toneOf(context), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.5, color: on ? toneOf(context) : null)),
              const SizedBox(height: 3),
              if (l.who.isNotEmpty)
                Text(l.who, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: toneOf(context), fontWeight: FontWeight.w600)),
              Text(
                [liveWhen(l.started > 0 ? l.started : l.at), if (l.dur > 0) span(l.dur)].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: mutedOf(context)),
              ),
            ]),
          ),
          if (kept) Padding(padding: const EdgeInsets.only(left: 2), child: Icon(CupertinoIcons.arrow_down_circle_fill, size: 16, color: kGreen.withValues(alpha: .85))),
          Builder(
            builder: (c) => IconButton(
              icon: Icon(CupertinoIcons.ellipsis, color: mutedOf(context)),
              onPressed: () => _menu(c, lesson, kept),
            ),
          ),
        ]),
      ),
    );
  }

  void _play(Lesson lesson) {
    final p = Player.I;
    if (p.current?.src == lesson.src) return p.toggle();
    final list = [for (final x in all) x.lesson()];
    p.open(LiveInfo.series, list, list.firstWhere((x) => x.src == lesson.src, orElse: () => lesson));
  }

  Future<void> _menu(BuildContext c, Lesson lesson, bool kept) async {
    final mine = Account.I.isDev;
    final v = await showGlassMenuFrom<String>(c, [
      const MenuItem('play', 'استمع', CupertinoIcons.play_fill),
      MenuItem('dl', kept ? 'احذفه من الجوال' : 'نزّله للاستماع بلا إنترنت', kept ? CupertinoIcons.trash : CupertinoIcons.arrow_down_circle),
      const MenuItem('share', 'شارك', CupertinoIcons.share),
      if (mine) const MenuItem('rename', 'غيّر العنوان', CupertinoIcons.pencil),
      if (mine) const MenuItem('del', 'احذف التسجيل', CupertinoIcons.delete, kRed),
    ]);
    if (!c.mounted || v == null) return;
    switch (v) {
      case 'play':
        _play(lesson);
      case 'dl':
        if (kept) {
          Downloads.I.remove(lesson.src);
        } else {
          downloadLesson(c, LiveInfo.series, lesson);
        }
      case 'share':
        Share.share('${l.title}\n${l.who}\nبث مسجّل في تطبيق صدى السلفية\n${l.audioUrl}');
      case 'rename':
        final t = await askText(c, 'عنوان البث', initial: l.title);
        if (t == null || !c.mounted) return;
        final j = await Lives.call('rename', {'id': l.id, 'title': t});
        if (c.mounted && j['error'] != null) toast(c, '${j['error']}', bad: true);
        Lives.I.load(force: true);
      case 'del':
        if (!await confirm(c, 'حذف التسجيل', 'يُحذف «${l.title}» وتسجيله للأبد.', yes: 'احذف', danger: true)) return;
        final j = await Lives.call('delete', {'id': l.id});
        if (c.mounted && j['error'] != null) toast(c, '${j['error']}', bad: true);
        Lives.I.load(force: true);
    }
  }
}

/// Enters a room; the listener must sign in only to write or raise his hand, not to listen.
Future<void> openLive(BuildContext c, String id) async {
  pushOver(c, LiveRoomPage(id: id));
}

Future<void> startLive(BuildContext c, {LiveInfo? from}) async {
  if (!await ensureAccount(c, why: 'سجّل الدخول لتبدأ البث.') || !c.mounted) return;
  final title = from?.title ?? await askText(c, 'عنوان الدرس', hint: 'مثل: شرح الأصول الثلاثة - الدرس الأول');
  if (title == null || title.trim().length < 3 || !c.mounted) return;
  final j = await Lives.call('start', {'title': title.trim(), if (from != null) 'id': from.id, 'who': Account.I.liveAs});
  if (!c.mounted) return;
  if (j['error'] != null) return toast(c, '${j['error']}', bad: true);
  Lives.I.load(force: true);
  pushOver(c, LiveRoomPage(id: '${j['id']}', host: true));
}

Future<void> scheduleLive(BuildContext c) async {
  final title = await askText(c, 'عنوان الدرس القادم', hint: 'مثل: شرح كتاب التوحيد');
  if (title == null || title.trim().length < 3 || !c.mounted) return;
  final now = DateTime.now();
  final d = await showDatePicker(context: c, firstDate: now, lastDate: now.add(const Duration(days: 120)), initialDate: now, helpText: 'يوم البث');
  if (d == null || !c.mounted) return;
  final t = await showTimePicker(context: c, initialTime: const TimeOfDay(hour: 20, minute: 0), helpText: 'وقت البث');
  if (t == null || !c.mounted) return;
  final at = DateTime(d.year, d.month, d.day, t.hour, t.minute);
  if (at.isBefore(now)) return toast(c, 'اختر وقتًا قادمًا.', bad: true);
  final j = await Lives.call('schedule', {'title': title.trim(), 'at': at.millisecondsSinceEpoch, 'who': Account.I.liveAs});
  if (!c.mounted) return;
  if (j['error'] != null) return toast(c, '${j['error']}', bad: true);
  toast(c, 'أُضيف إلى الجدول: ${liveWhen(at.millisecondsSinceEpoch)}');
  Lives.I.load(force: true);
}
