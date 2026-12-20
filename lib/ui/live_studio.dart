import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart' as ja;

import '../data/api.dart';
import '../services/account.dart';
import '../services/live.dart';
import '../services/player.dart';
import 'kit.dart';
import 'live_room.dart';
import 'live_tab.dart';
import 'parts.dart';
import 'reports.dart';
import '../services/more.dart';
import 'sign_in.dart';

// ═══════════════════ the sheikh's page in the live section ═══════════════════

/// His own page: his figures, his buttons (live now, a time, a recording from the phone), what waits to be
/// published, his times, what he published series by series, and the other sheikhs who broadcast.
/// The developer and the general supervisor open any sheikh's page the same way, with [uid].
class LiveStudioPage extends StatefulWidget {
  final String? uid, who;
  const LiveStudioPage({super.key, this.uid, this.who});
  @override
  State<LiveStudioPage> createState() => _LiveStudioPageState();
}

class _LiveStudioPageState extends State<LiveStudioPage> {
  Map<String, dynamic>? data;
  String? failed;

  bool get other => widget.uid != null && widget.uid != Account.I.uid;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await Lives.call('mine', {if (other) 'uid': widget.uid});
    if (!mounted) return;
    setState(() {
      if (j['error'] != null) {
        failed = '${j['error']}';
      } else {
        data = j;
        failed = null;
      }
    });
  }

  List<LiveInfo> get list => [for (final m in (data?['list'] as List? ?? const [])) LiveInfo(m as Map)];
  List<String> get series => [for (final m in (data?['series'] as List? ?? const [])) '${(m as Map)['series']}'];

  @override
  Widget build(BuildContext context) {
    final who = widget.who ?? (other ? '' : (Account.I.liveAs.isNotEmpty ? Account.I.liveAs : Account.I.name));
    return Scaffold(
      appBar: AppBar(),
      body: data == null
          ? Waiting(failed: failed != null, onRetry: () {
              setState(() => failed = null);
              _load();
            })
          : RefreshIndicator(
              color: toneOf(context),
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                padding: EdgeInsets.only(bottom: barRoom(context) + 20),
                children: _body(who),
              ),
            ),
    );
  }

  List<Widget> _body(String who) {
    final all = list;
    final st = (data!['stats'] as Map?) ?? {}, tot = (data!['total'] as Map?) ?? {};
    final live = all.where((l) => l.isLive).toList();
    final drafts = all.where((l) => l.status == 'ended' && !l.pub).toList();
    final soon = all.where((l) => l.isSoon && l.at > DateTime.now().millisecondsSinceEpoch - 3 * 3600000).toList();
    final pub = all.where((l) => l.status == 'ended' && l.pub).toList();
    final groups = <String, List<LiveInfo>>{};
    for (final l in pub) {
      groups.putIfAbsent(l.series.isEmpty ? 'دروس مفردة' : l.series, () => []).add(l);
    }
    final hosts = [for (final h in (data!['hosts'] as List? ?? const [])) h as Map].where((h) => h['uid'] != (widget.uid ?? Account.I.uid)).toList();
    final secs = (st['secs'] as num?)?.toInt() ?? 0, allSecs = (tot['secs'] as num?)?.toInt() ?? 0;
    final share = allSecs == 0 ? 0 : (secs * 100 / allSecs).round();
    final name = who.isEmpty && all.isNotEmpty ? all.first.who : who;
    return [
      const SizedBox(height: 4),
      Center(child: NameCircle(name.isEmpty ? 'ش' : name, size: 84)),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Text(name.isEmpty ? 'صفحتي في البث' : name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.5)),
      ),
      Text(other ? 'صفحة الشيخ في البث' : 'صفحتك في البث المباشر', textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontSize: 13.5)),
      const SizedBox(height: 14),
      _figures([
        (fig((st['lives'] as num?)?.toInt() ?? 0), 'بثًّا'),
        (_hours(secs), 'من البث'),
        (fig((st['seen'] as num?)?.toInt() ?? 0), 'حضروا'),
      ]),
      const SizedBox(height: 10),
      _figures([
        (fig((st['plays'] as num?)?.toInt() ?? 0), 'استماعًا بعده'),
        (fig((st['best'] as num?)?.toInt() ?? 0), 'أعلى حضور'),
        ('$share%', 'من كل البث'),
      ]),
      // what the sheikh may do with his published recordings
      if (other && Account.I.isGeneral && widget.uid != null)
        GroupCard(title: 'صلاحياته', children: [
          GroupTile(
            icon: CupertinoIcons.shield_lefthalf_fill,
            color: data?['full'] == true ? kGreen : null,
            title: 'التحكم الكامل',
            subtitle: data?['full'] == true ? 'يحذف تسجيلاته المنشورة ويخفيها بنفسه' : 'حذفه وإخفاؤه للمنشور يصلانك طلبًا في «بلاغات الدروس»',
            trailing: CupertinoSwitch(
              value: data?['full'] == true,
              activeTrackColor: kGreen,
              onChanged: (v) async {
                final j = await Lives.call('full', {'uid': widget.uid, 'on': v});
                if (!mounted) return;
                if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
                _load();
              },
            ),
          ),
        ]),
      if (!other && data?['full'] != true)
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 4, 28, 0),
          child: Text('حذف ما نشرته أو إخفاؤه يُرسَل طلبًا إلى المشرف العام، وما لم تنشره بعد تحذفه بنفسك.',
              textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontSize: 12.5, height: 1.7)),
        ),
      if (!other || Account.I.isGeneral)
        GroupCard(title: 'ابدأ', children: [
          GroupTile(
            icon: CupertinoIcons.mic_circle_fill,
            color: kRed,
            title: 'ابدأ بثًّا الآن',
            subtitle: 'يُسجَّل كله، ثم تقصّ منه وتنشره',
            onTap: other || !Lives.I.on ? null : () => startLiveSheet(context, series: series).then((_) => _load()),
          ),
          GroupTile(
            icon: CupertinoIcons.calendar_badge_plus,
            title: 'أضف موعدًا إلى الجدول',
            subtitle: 'مرة واحدة، أو يتكرر كل أسبوع',
            onTap: other ? null : () => scheduleSheet(context, series: series).then((_) => _load()),
          ),
          GroupTile(
            icon: CupertinoIcons.arrow_up_doc_fill,
            title: 'ارفع تسجيلًا من جوالك',
            subtitle: 'درس قديم عندك، يُضمّ إلى دروسك هنا',
            onTap: other ? null : () => uploadLiveFile(context).then((_) => _load()),
          ),
        ]),
      GroupCard(title: 'الناس', children: [
        if (!other)
        GroupTile(
          icon: CupertinoIcons.question_circle_fill,
          title: 'أسئلة الناس',
          subtitle: !other && More.I.asks > 0 ? '${fig(More.I.asks)} سؤالًا ينتظر جوابك' : 'لا يراها إلا أنت ومن أذنت له، لا المطوّر ولا المشرفون',
          onTap: () => push(context, SheikhQuestionsPage(host: other ? widget.uid : null)),
        ),
        GroupTile(
          icon: CupertinoIcons.person_2_fill,
          title: 'مشرفوك',
          subtitle: 'يديرون تعليقات البث، ومن أذنت له منهم يقرأ أسئلة الناس ويجيب عنها',
          onTap: () => push(context, _ModsPage(host: other ? widget.uid : null)),
        ),
      ]),
      for (final l in live) LiveNowCard(l),
      if (drafts.isNotEmpty)
        GroupCard(title: 'لم تُنشر بعد (${drafts.length})', children: [
          for (final l in drafts)
            GroupTile(
              icon: l.isUpload ? CupertinoIcons.arrow_up_doc : CupertinoIcons.scissors,
              color: kRed,
              title: l.title,
              subtitle: [liveWhen(l.when), if (l.dur > 0) span(l.dur), if (l.seen > 0) 'حضره ${fig(l.seen)}'].join(' · '),
              onTap: () => _edit(l),
            ),
        ]),
      if (soon.isNotEmpty)
        GroupCard(title: 'مواعيده القادمة', children: [
          for (final l in soon)
            GroupTile(
              icon: CupertinoIcons.calendar,
              title: l.title,
              subtitle: [liveWhen(l.at), if (l.series.isNotEmpty) l.series].join('\n'),
              trailing: Icon(CupertinoIcons.ellipsis, color: mutedOf(context)),
              onTap: () => soonMenu(context, l).then((_) => _load()),
            ),
        ]),
      for (final e in groups.entries) ...[
        SectionHead(e.key),
        RowsCard(indent: 70, children: [for (final l in e.value) _MineTile(l, onTap: () => _edit(l))]),
      ],
      if (all.isEmpty)
        const Padding(padding: EdgeInsets.only(top: 30), child: Nothing(CupertinoIcons.mic, 'لا بثوث بعد. ابدأ أول بث، أو ارفع تسجيلًا.')),
      if (hosts.isNotEmpty)
        GroupCard(title: 'مشايخ البث', children: [
          for (final h in hosts)
            InkWell(
              onTap: () => Account.I.isGeneral
                  ? push(context, LiveStudioPage(uid: '${h['uid']}', who: '${h['who'] ?? ''}'))
                  : push(context, HostLivesPage(who: '${h['who'] ?? h['name'] ?? ''}')),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  NameCircle('${h['who'] ?? h['name'] ?? ''}', size: 36),
                  const SizedBox(width: 12),
                  Expanded(child: Text('${(h['who'] ?? '').toString().isEmpty ? h['name'] : h['who']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500))),
                  Icon(CupertinoIcons.chevron_left, size: 18, color: mutedOf(context)),
                ]),
              ),
            ),
        ]),
    ];
  }

  Future<void> _edit(LiveInfo l) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => LiveEditorPage(id: l.id)));
    _load();
  }

  Widget _figures(List<(String, String)> items) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 13),
                decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(22)),
                child: Column(children: [
                  Text(items[i].$1, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: toneOf(context), height: 1.2)),
                  const SizedBox(height: 3),
                  Text(items[i].$2, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: mutedOf(context))),
                ]),
              ),
            ),
          ],
        ]),
      );
}

String _hours(int secs) => secs >= 3600 ? '${(secs / 3600).toStringAsFixed(secs >= 36000 ? 0 : 1)} س' : '${secs ~/ 60} د';

class _MineTile extends StatelessWidget {
  final LiveInfo l;
  final VoidCallback onTap;
  const _MineTile(this.l, {required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(shape: BoxShape.circle, color: toneOf(context).withValues(alpha: .12)),
              child: Icon(l.isUpload ? CupertinoIcons.arrow_up_doc_fill : CupertinoIcons.dot_radiowaves_left_right, color: toneOf(context), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, height: 1.5)),
                const SizedBox(height: 2),
                Text([liveWhen(l.when), if (l.dur > 0) span(l.dur), if (l.plays > 0) '${fig(l.plays)} استماعًا', if (l.seen > 0) 'حضره ${fig(l.seen)}'].join(' · '),
                    maxLines: 2, style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
              ]),
            ),
            if (l.tg > 0) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(CupertinoIcons.paperplane_fill, size: 15, color: toneOf(context))),
            Icon(CupertinoIcons.chevron_left, size: 18, color: mutedOf(context)),
          ]),
        ),
      );
}

// ═══════════════════ starting, the schedule, a file from the phone ═══════════════════

/// The sheikh starts a live: its title, its series, and whether people may write.
Future<void> startLiveSheet(BuildContext c, {List<String> series = const [], LiveInfo? from}) async {
  if (!await ensureAccount(c, why: 'سجّل الدخول لتبدأ البث.') || !c.mounted) return;
  final r = await showModalBottomSheet<Map<String, String>>(
    context: c,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LiveForm(title: 'بث جديد', go: 'ابدأ البث الآن', series: series, initTitle: from?.title ?? '', initSeries: from?.series ?? '', chat: true),
  );
  if (r == null || !c.mounted) return;
  final j = await Lives.call('start', {'title': r['title'], 'series': r['series'], 'chat': r['chat'], if (from != null) 'id': from.id, 'who': Account.I.liveAs});
  if (!c.mounted) return;
  if (j['error'] != null) return toast(c, '${j['error']}', bad: true);
  Lives.I.load(force: true);
  await Navigator.of(c, rootNavigator: true).push(MaterialPageRoute(builder: (_) => LiveRoomPage(id: '${j['id']}', host: true)));
}

/// A time on the schedule, once or every week for a while.
Future<void> scheduleSheet(BuildContext c, {List<String> series = const []}) async {
  final r = await showModalBottomSheet<Map<String, String>>(
    context: c,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LiveForm(title: 'موعد في الجدول', go: 'أضفه إلى الجدول', series: series, when: true),
  );
  if (r == null || !c.mounted) return;
  final at = int.parse(r['at']!), weeks = int.parse(r['weeks'] ?? '1');
  final j = await Lives.call('schedule', {'title': r['title'], 'series': r['series'], 'at': at, 'weeks': weeks, 'who': Account.I.liveAs});
  if (!c.mounted) return;
  if (j['error'] != null) return toast(c, '${j['error']}', bad: true);
  toast(c, weeks > 1 ? 'أُضيف $weeks مواعيد، أولها ${liveWhen(at)}' : 'أُضيف إلى الجدول: ${liveWhen(at)}');
  Lives.I.load(force: true);
}

/// The menu of one time on the schedule.
Future<void> soonMenu(BuildContext c, LiveInfo l) async {
  final v = await showGlassMenuFrom<String>(c, [
    if (Lives.I.on && l.host == Account.I.uid) const MenuItem('start', 'ابدأه الآن', CupertinoIcons.mic_fill, kRed),
    const MenuItem('rename', 'غيّر العنوان', CupertinoIcons.pencil),
    const MenuItem('del', 'احذف هذا الموعد', CupertinoIcons.trash, kRed),
    const MenuItem('delall', 'احذف كل مواعيد هذا التكرار', CupertinoIcons.delete, kRed),
  ]);
  if (!c.mounted || v == null) return;
  if (v == 'start') return startLiveSheet(c, from: l);
  if (v == 'rename') {
    final t = await askText(c, 'عنوان البث', initial: l.title);
    if (t == null || !c.mounted) return;
    final j = await Lives.call('rename', {'id': l.id, 'title': t});
    if (c.mounted && j['error'] != null) toast(c, '${j['error']}', bad: true);
  }
  if (v == 'del' || v == 'delall') {
    if (!await confirm(c, 'حذف الموعد', v == 'del' ? 'يُحذف «${l.title}» من الجدول.' : 'تُحذف كل مواعيد «${l.title}» المتكررة القادمة.', yes: 'احذف', danger: true)) return;
    final j = await Lives.call('unschedule', {'id': l.id, if (v == 'delall') 'all': true});
    if (c.mounted && j['error'] != null) toast(c, '${j['error']}', bad: true);
  }
  Lives.I.load(force: true);
}

/// The sheikh puts up an old recording from his phone. It is kept here as not yet published, then the editor opens.
Future<void> uploadLiveFile(BuildContext c) async {
  if (!await ensureAccount(c, why: 'سجّل الدخول لترفع.') || !c.mounted) return;
  final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['mp3', 'm4a', 'aac', 'mp4']);
  final f = pick?.files.single;
  if (f == null || f.path == null || !c.mounted) return;
  final file = File(f.path!);
  final size = await file.length();
  if (size > 95 * 1024 * 1024) return toast(c, 'الملف أكبر من 95 ميجا.', bad: true);
  var dur = 0;
  try {
    final p = ja.AudioPlayer();
    dur = (await p.setFilePath(file.path))?.inSeconds ?? 0;
    await p.dispose();
  } catch (_) {}
  if (!c.mounted) return;
  final title = await askText(c, 'عنوان التسجيل', initial: f.name.replaceAll(RegExp(r'\.[^.]+$'), '').replaceAll('_', ' '), hint: 'مثل: شرح الأربعين النووية - الدرس 3');
  if (title == null || title.trim().length < 3 || !c.mounted) return;
  final prog = ValueNotifier<double>(0);
  final done = Completer<Map<String, dynamic>>();
  showDialog(
    context: c,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (d) => PopScope(
      canPop: false,
      child: AlertDialog(
        title: const Text('يُرفع التسجيل…'),
        content: ValueListenableBuilder<double>(
          valueListenable: prog,
          builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: v, color: toneOf(c), minHeight: 6, borderRadius: BorderRadius.circular(4)),
            const SizedBox(height: 10),
            Text('${(v * 100).round()}% من ${(size / 1048576).toStringAsFixed(1)} ميجا', style: TextStyle(color: mutedOf(c))),
          ]),
        ),
      ),
    ),
  );
  try {
    final tok = await Account.I.token();
    final req = http.StreamedRequest('POST', Uri.parse('$kApi/live/upload'));
    final ext = f.extension?.toLowerCase() ?? 'mp3';
    req.headers.addAll({
      if (tok != null) 'authorization': 'Bearer $tok',
      'content-type': ext == 'mp3' ? 'audio/mpeg' : 'audio/mp4',
      'x-title': Uri.encodeComponent(title.trim()),
      'x-who': Uri.encodeComponent(Account.I.liveAs),
      'x-fmt': ext,
      'x-dur': '$dur',
    });
    req.contentLength = size;
    var sent = 0;
    file.openRead().listen((ch) {
      sent += ch.length;
      prog.value = sent / size;
      req.sink.add(ch);
    }, onDone: () => req.sink.close(), onError: (e) => req.sink.addError(e));
    final res = await http.Response.fromStream(await req.send().timeout(const Duration(minutes: 20)));
    done.complete(Map<String, dynamic>.from(_json(res.body)));
  } catch (_) {
    done.complete({'error': 'تعذّر الرفع. تحقّق من الإنترنت وأعد المحاولة.'});
  }
  final j = await done.future;
  if (!c.mounted) return;
  Navigator.of(c, rootNavigator: true).pop();
  if (j['error'] != null) return toast(c, '${j['error']}', bad: true);
  toast(c, 'رُفع. سمّه ورتّبه ثم انشره.');
  await Navigator.of(c).push(MaterialPageRoute(builder: (_) => LiveEditorPage(id: '${j['id']}')));
}

Map _json(String s) {
  try {
    return Map<String, dynamic>.from(jsonDecode(s) as Map);
  } catch (_) {
    return {'error': 'تعذّر الرفع.'};
  }
}

/// The few fields asked before a live or a time: title, series, when, how often, the talk.
class _LiveForm extends StatefulWidget {
  final String title, go, initTitle, initSeries;
  final List<String> series;
  final bool when, chat;
  const _LiveForm({required this.title, required this.go, this.series = const [], this.when = false, this.chat = false, this.initTitle = '', this.initSeries = ''});
  @override
  State<_LiveForm> createState() => _LiveFormState();
}

class _LiveFormState extends State<_LiveForm> {
  late final _t = TextEditingController(text: widget.initTitle);
  late final _s = TextEditingController(text: widget.initSeries);
  DateTime? _at;
  int _weeks = 1;
  String _chat = 'all';

  @override
  void dispose() {
    _t.dispose();
    _s.dispose();
    super.dispose();
  }

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 180)), initialDate: _at ?? now, helpText: 'يوم البث');
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: _at != null ? TimeOfDay.fromDateTime(_at!) : const TimeOfDay(hour: 20, minute: 0), helpText: 'وقت البث');
    if (t == null) return;
    setState(() => _at = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  void _done() {
    final t = _t.text.trim();
    if (t.length < 3) return toast(context, 'اكتب عنوان الدرس.', bad: true);
    if (widget.when) {
      if (_at == null) return toast(context, 'اختر اليوم والوقت.', bad: true);
      if (_at!.isBefore(DateTime.now())) return toast(context, 'اختر وقتًا قادمًا.', bad: true);
    }
    Navigator.of(context).pop({'title': t, 'series': _s.text.trim(), 'chat': _chat, if (_at != null) 'at': '${_at!.millisecondsSinceEpoch}', 'weeks': '$_weeks'});
  }

  InputDecoration _dec(String label, String hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: isDark(context) ? Colors.white.withValues(alpha: .06) : const Color(0xFFF2F2F7),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Sheet(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(widget.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(controller: _t, autofocus: widget.initTitle.isEmpty, decoration: _dec('عنوان الدرس', 'مثل: شرح الأصول الثلاثة - الدرس الأول')),
              const SizedBox(height: 10),
              TextField(controller: _s, decoration: _dec('السلسلة (إن كان من سلسلة)', 'مثل: شرح الأصول الثلاثة'), onChanged: (_) => setState(() {})),
              if (widget.series.isNotEmpty) ...[
                const SizedBox(height: 8),
                Pills<String>(values: widget.series.take(8).toList(), selected: _s.text.trim(), label: (x) => x, onChanged: (x) => setState(() => _s.text = x), scroll: true),
              ],
              if (widget.when) ...[
                const SizedBox(height: 12),
                SoftButton(label: _at == null ? 'اختر اليوم والوقت' : liveWhen(_at!.millisecondsSinceEpoch), icon: CupertinoIcons.calendar, soft: true, height: 48, onTap: _pickWhen),
                const SizedBox(height: 12),
                Text('يتكرر', style: TextStyle(fontWeight: FontWeight.w700, color: toneOf(context))),
                const SizedBox(height: 8),
                Pills<int>(values: const [1, 4, 8, 12], selected: _weeks, label: (w) => w == 1 ? 'مرة واحدة' : 'كل أسبوع · $w', onChanged: (w) => setState(() => _weeks = w)),
              ],
              if (widget.chat) ...[
                const SizedBox(height: 14),
                Text('التعليقات', style: TextStyle(fontWeight: FontWeight.w700, color: toneOf(context))),
                const SizedBox(height: 8),
                Pills<String>(
                    values: const ['all', 'staff', 'off'],
                    selected: _chat,
                    label: (x) => x == 'all' ? 'للجميع' : (x == 'staff' ? 'للمشرفين' : 'مغلقة'),
                    onChanged: (x) => setState(() => _chat = x)),
              ],
              const SizedBox(height: 18),
              SoftButton(label: widget.go, icon: widget.chat ? CupertinoIcons.mic_fill : CupertinoIcons.checkmark_alt, onTap: _done),
            ]),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════ the editor: hear it, cut what is not wanted, name it, publish ═══════════════════

class LiveEditorPage extends StatefulWidget {
  final String id;
  const LiveEditorPage({super.key, required this.id});
  @override
  State<LiveEditorPage> createState() => _LiveEditorPageState();
}

class _LiveEditorPageState extends State<LiveEditorPage> {
  LiveInfo? l;
  String? failed;
  List<int> peaks = [];
  List<List<double>> cuts = [], savedCuts = [];
  int raw = 0, people = 0;
  List<String> series = [];
  final _t = TextEditingController(), _s = TextEditingController(), _n = TextEditingController();
  bool _tg = true, _busy = false, _preview = true, _mine = false;
  double? _markA;
  late final Lesson _lesson;
  bool _lessonMade = false;

  @override
  void initState() {
    super.initState();
    _load();
    Player.I.addListener(_tick);
  }

  @override
  void dispose() {
    Player.I.removeListener(_tick);
    if (_mine && Player.I.playing) Player.I.toggle();
    _t.dispose();
    _s.dispose();
    _n.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final j = await Lives.call('one', {'id': widget.id});
    if (!mounted) return;
    if (j['error'] != null) return setState(() => failed = '${j['error']}');
    final it = LiveInfo(j['item'] as Map);
    final pk = await _peaks();
    if (!mounted) return;
    setState(() {
      l = it;
      raw = ((j['raw'] as num?)?.toInt() ?? 0) > 0 ? (j['raw'] as num).toInt() : (it.raw > 0 ? it.raw : it.dur);
      cuts = [for (final c in (j['cuts'] as List? ?? const [])) [((c as List)[0] as num).toDouble(), (c[1] as num).toDouble()]];
      savedCuts = [for (final c in cuts) [...c]];
      people = (j['people'] as num?)?.toInt() ?? 0;
      series = [for (final m in (j['series'] as List? ?? const [])) '${(m as Map)['series']}'];
      peaks = pk;
      if (raw == 0) raw = pk.length;
      _t.text = it.title;
      _s.text = it.series;
      _n.text = it.note;
      _tg = it.tg == 0;
    });
  }

  Future<List<int>> _peaks() async {
    try {
      final r = await http.get(Uri.parse('$kApi/live/peaks/${widget.id}')).timeout(const Duration(seconds: 20));
      final j = jsonDecode(r.body) as Map;
      return [for (final v in (j['peaks'] as List? ?? const [])) (v as num).toInt()];
    } catch (_) {
      return [];
    }
  }

  // the recording he hears here is the whole one before cutting, so a cut can be moved or taken back
  Lesson _source() {
    if (_lessonMade) return _lesson;
    final x = l!;
    _lesson = Lesson(-(widget.id.hashCode.abs() % 90000000) - 990000000, -8, null, 0, x.title)..url = x.isUpload ? x.audioUrl : x.origUrl;
    _lessonMade = true;
    return _lesson;
  }

  bool get _on => Player.I.current?.src == (_lessonMade ? _lesson.src : null);
  double get _pos => _on ? Player.I.position.inMilliseconds / 1000 : 0;
  double get _len => raw > 0 ? raw.toDouble() : (Player.I.duration.inMilliseconds / 1000);

  void _tick() {
    if (!mounted) return;
    if (_on && _preview && Player.I.playing) {
      final p = _pos;
      for (final c in cuts) {
        if (p >= c[0] && p < c[1] - .2) {
          Player.I.seek(Duration(milliseconds: (c[1] * 1000).round()));
          break;
        }
      }
    }
    setState(() {});
  }

  Future<void> _play({double? at}) async {
    if (!_on) {
      _mine = true;
      await Player.I.open(Series(-8, 'تحرير التسجيل', l!.who, '', 0, 0, 0, 0), [_source()], _source(), resume: false);
      if (at != null) Future.delayed(const Duration(milliseconds: 600), () => Player.I.seek(Duration(milliseconds: (at * 1000).round())));
      return;
    }
    if (at != null) return Player.I.seek(Duration(milliseconds: (at * 1000).round()));
    Player.I.toggle();
  }

  void _addCut(double a, double b) {
    if (b - a < .5) return toast(context, 'المقطع قصير جدًّا.', bad: true);
    setState(() {
      cuts.add([a, b]);
      cuts.sort((x, y) => x[0].compareTo(y[0]));
      final m = <List<double>>[];
      for (final c in cuts) {
        if (m.isNotEmpty && c[0] <= m.last[1]) {
          m.last[1] = c[1] > m.last[1] ? c[1] : m.last[1];
        } else {
          m.add([...c]);
        }
      }
      cuts = m;
      _markA = null;
    });
  }

  bool get _changed => cuts.length != savedCuts.length || [for (var i = 0; i < cuts.length; i++) (cuts[i][0] - savedCuts[i][0]).abs() + (cuts[i][1] - savedCuts[i][1]).abs()].any((d) => d > .05);

  Future<bool> _saveCuts() async {
    if (!_changed) return true;
    final j = await Lives.call(cuts.isEmpty ? 'restore' : 'cut', {
      'id': widget.id,
      'cuts': [for (final c in cuts) c]
    });
    if (!mounted) return false;
    if (j['error'] != null) {
      toast(context, '${j['error']}', bad: true);
      return false;
    }
    savedCuts = [for (final c in cuts) [...c]];
    return true;
  }

  Future<void> _publish() async {
    final x = l!;
    if (_t.text.trim().length < 3) return toast(context, 'اكتب العنوان.', bad: true);
    setState(() => _busy = true);
    final ok = await _saveCuts();
    if (!ok || !mounted) return setState(() => _busy = false);
    final j = await Lives.call('release', {'id': x.id, 'title': _t.text.trim(), 'series': _s.text.trim(), 'note': _n.text.trim(), 'telegram': _tg && x.tg == 0});
    if (!mounted) return;
    setState(() => _busy = false);
    if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
    final tg = j['telegram'] as Map?;
    if (tg != null && tg['error'] != null) {
      toast(context, 'نُشر في التطبيق. أما القناة: ${tg['error']}', bad: true);
    } else {
      toast(context, x.pub ? 'حُفظ التعديل.' : (tg != null ? 'نُشر في التطبيق وأُرسل إلى قناة البثوث.' : 'نُشر في التطبيق.'));
    }
    Lives.I.load(force: true);
    _load();
  }

  Future<void> _more() async {
    final x = l!;
    final v = await showGlassMenuFrom<String>(context, [
      if (x.pub) const MenuItem('hide', 'أخفِه من التطبيق', CupertinoIcons.eye_slash),
      const MenuItem('att', 'من حضر البث', CupertinoIcons.person_2),
      const MenuItem('del', 'احذف التسجيل', CupertinoIcons.trash, kRed),
    ]);
    if (!mounted || v == null) return;
    if (v == 'hide') {
      final j = await Lives.call('unrelease', {'id': x.id});
      if (mounted && j['error'] != null) return toast(context, '${j['error']}', bad: true);
      if (mounted && j['asked'] == true) return toast(context, '${j['msg']}');
      Lives.I.load(force: true);
      _load();
    }
    if (v == 'att') _attSheet();
    if (v == 'del') {
      if (!await confirm(context, 'حذف التسجيل', 'يُحذف «${x.title}» وتسجيله للأبد، من التطبيق ومن هنا.', yes: 'احذف', danger: true)) return;
      final j = await Lives.call('delete', {'id': x.id});
      if (!mounted) return;
      if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
      if (j['asked'] == true) return toast(context, '${j['msg']}');
      Lives.I.load(force: true);
      Navigator.of(context).pop();
    }
  }

  Future<void> _attSheet() async {
    final j = await Lives.call('att', {'id': widget.id});
    if (!mounted) return;
    final list = [for (final m in (j['list'] as List? ?? const [])) m as Map];
    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (c) => SafeArea(
        top: false,
        child: Sheet(
          margin: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('من حضر البث', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('حضره ${fig((j['seen'] as num?)?.toInt() ?? 0)} جهازًا، وأعلى حضور في وقت واحد ${fig((j['peak'] as num?)?.toInt() ?? 0)}. وهؤلاء من دخل منهم بحسابه:',
                style: TextStyle(color: mutedOf(c), fontSize: 13, height: 1.7)),
            const SizedBox(height: 8),
            if (list.isEmpty)
              Padding(padding: const EdgeInsets.all(20), child: Center(child: Text('لم يدخل أحد بحسابه.', style: TextStyle(color: mutedOf(c)))))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 380),
                child: ListView(shrinkWrap: true, children: [
                  for (final m in list)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        NameCircle('${m['name']}', size: 32),
                        const SizedBox(width: 10),
                        Expanded(child: Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                        Text(span((m['secs'] as num).toInt()), style: TextStyle(color: mutedOf(c), fontSize: 13)),
                      ]),
                    ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final x = l;
    return Scaffold(
      appBar: AppBar(
        title: const Text('تحرير التسجيل'),
        actions: [if (x != null) IconButton(icon: const Icon(CupertinoIcons.ellipsis_circle), onPressed: _more)],
      ),
      body: x == null
          ? Waiting(failed: failed != null, onRetry: () {
              setState(() => failed = null);
              _load();
            })
          : ListView(
              padding: EdgeInsets.only(bottom: barRoom(context) + 30),
              children: [
                _state(x),
                _wave(x),
                if (!x.isUpload) _cutTools(),
                GroupCard(title: 'الاسم والترتيب', children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                    child: TextField(controller: _t, decoration: _dec('العنوان', 'مثل: شرح الأربعين النووية - الدرس 3')),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      TextField(controller: _s, decoration: _dec('السلسلة', 'يُضمّ إليها في صفحة الشيخ'), onChanged: (_) => setState(() {})),
                      if (series.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Pills<String>(values: series.take(10).toList(), selected: _s.text.trim(), label: (v) => v, onChanged: (v) => setState(() => _s.text = v), scroll: true),
                      ],
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                    child: TextField(controller: _n, maxLines: 3, minLines: 1, decoration: _dec('وصف قصير (إن شئت)', 'مثل: من باب كذا إلى باب كذا')),
                  ),
                ]),
                GroupCard(title: 'النشر', children: [
                  GroupTile(
                    icon: CupertinoIcons.paperplane_fill,
                    title: x.tg > 0 ? 'أُرسل إلى قناة البثوث' : 'أرسله إلى قناة البثوث',
                    subtitle: x.tg > 0 ? 'في قناة «صدى السلفية | البثوث المسجّلة»' : 'مع اسم الشيخ ووسمه، والسلسلة، والمدة، وعدد من حضر',
                    trailing: x.tg > 0 ? Icon(CupertinoIcons.checkmark_alt, color: kGreen) : CupertinoSwitch(value: _tg, activeTrackColor: kGreen, onChanged: (v) => setState(() => _tg = v)),
                  ),
                  if (people > 0)
                    GroupTile(icon: CupertinoIcons.person_2_fill, title: 'من حضر', subtitle: '${fig(x.seen)} حضروا · ${fig(people)} بحساباتهم', onTap: _attSheet),
                ]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: SoftButton(
                    label: _busy ? 'يُحفظ…' : (x.pub ? 'احفظ التعديل' : 'انشره الآن'),
                    icon: x.pub ? CupertinoIcons.checkmark_alt : CupertinoIcons.arrow_up_circle_fill,
                    onTap: _busy ? null : _publish,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                  child: Text(
                    x.pub ? 'منشور في التطبيق تحت اسم الشيخ وفي «البثوث المسجّلة».' : 'لا يراه الناس حتى تنشره. القص لا يمسّ الأصل: تستطيع إرجاع ما قصصته متى شئت.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: mutedOf(context), fontSize: 12.5, height: 1.7),
                  ),
                ),
              ],
            ),
    );
  }

  InputDecoration _dec(String label, String hint) => InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: isDark(context) ? Colors.white.withValues(alpha: .06) : const Color(0xFFF2F2F7),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      );

  Widget _state(LiveInfo x) {
    final cutSecs = cuts.fold<double>(0, (a, c) => a + (c[1] - c[0]));
    final left = (_len - cutSecs).clamp(0, double.infinity).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(children: [
        _chip(x.pub ? 'منشور' : 'لم يُنشر', x.pub ? kGreen : kRed),
        const SizedBox(width: 8),
        _chip(x.isUpload ? 'من الجوال' : 'بث مباشر', toneOf(context)),
        const Spacer(),
        Text(cuts.isEmpty ? clock(_len.round()) : '${clock(left)} بعد القص', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }

  Widget _chip(String s, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
        child: Text(s, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12.5)),
      );

  // ── the shape of the voice, the cuts in red, the place he is at; a touch moves there ──
  Widget _wave(LiveInfo x) {
    final len = _len;
    return Sheet(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
      child: Column(children: [
        LayoutBuilder(
          builder: (_, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => len > 0 ? _play(at: (1 - d.localPosition.dx / box.maxWidth) * len) : null,
            onHorizontalDragUpdate: (d) => len > 0 && _on ? Player.I.seek(Duration(milliseconds: ((1 - d.localPosition.dx / box.maxWidth).clamp(0, 1) * len * 1000).round())) : null,
            child: SizedBox(
              height: 96,
              width: double.infinity,
              child: CustomPaint(painter: _WavePainter(peaks: peaks, cuts: cuts, len: len, pos: _pos, markA: _markA, tone: toneOf(context), muted: mutedOf(context))),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Text(clock(_pos.round()), style: TextStyle(color: mutedOf(context), fontSize: 12.5, fontFeatures: const [FontFeature.tabularFigures()])),
          const Spacer(),
          Text(clock(len.round()), style: TextStyle(color: mutedOf(context), fontSize: 12.5, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          GlassCircle(CupertinoIcons.gobackward_10, size: 44, onTap: _on ? () => Player.I.jump(-10) : null),
          const SizedBox(width: 18),
          GlassCircle(_on && Player.I.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 60, color: toneOf(context), onTap: () => _play()),
          const SizedBox(width: 18),
          GlassCircle(CupertinoIcons.goforward_10, size: 44, onTap: _on ? () => Player.I.jump(10) : null),
        ]),
        if (cuts.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('استمع كما سيُنشر (يتخطى المقصوص)', style: TextStyle(fontSize: 13, color: mutedOf(context))),
            const SizedBox(width: 8),
            CupertinoSwitch(value: _preview, activeTrackColor: kGreen, onChanged: (v) => setState(() => _preview = v)),
          ]),
        ],
      ]),
    );
  }

  Widget _cutTools() {
    final p = _pos;
    return GroupCard(
      title: 'القص',
      action: cuts.isEmpty ? null : TopPill(icon: CupertinoIcons.arrow_counterclockwise, label: 'أرجع الكل', onTap: () => setState(() => cuts = [])),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              _markA == null
                  ? 'شغّل التسجيل، وقف عند أول ما لا تريده واضغط «من هنا»، ثم عند آخره واضغط «إلى هنا».'
                  : 'بدأت القص من ${clock(_markA!.round())}. اذهب إلى آخر ما لا تريده واضغط «إلى هنا».',
              style: TextStyle(color: mutedOf(context), fontSize: 13, height: 1.7),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: _markA == null
                    ? SoftButton(label: 'من هنا', icon: CupertinoIcons.scissors, height: 46, color: kRed, onTap: _on ? () => setState(() => _markA = p) : null)
                    : SoftButton(
                        label: 'إلى هنا',
                        icon: CupertinoIcons.checkmark_alt,
                        height: 46,
                        color: kRed,
                        onTap: () => _addCut(_markA! < p ? _markA! : p, _markA! < p ? p : _markA!),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _markA == null
                    ? SoftButton(
                        label: 'خيارات',
                        icon: CupertinoIcons.ellipsis,
                        soft: true,
                        height: 46,
                        onTap: () async {
                          final v = await showGlassMenuFrom<String>(context, [
                            const MenuItem('head', 'قصّ من البداية إلى هنا', CupertinoIcons.backward_end),
                            const MenuItem('tail', 'قصّ من هنا إلى النهاية', CupertinoIcons.forward_end),
                          ]);
                          if (v == 'head') _addCut(0, p);
                          if (v == 'tail') _addCut(p, _len);
                        },
                      )
                    : SoftButton(label: 'إلغاء', soft: true, height: 46, onTap: () => setState(() => _markA = null)),
              ),
            ]),
          ]),
        ),
        for (var i = 0; i < cuts.length; i++)
          GroupTile(
            icon: CupertinoIcons.scissors,
            color: kRed,
            title: 'من ${clock(cuts[i][0].round())} إلى ${clock(cuts[i][1].round())}',
            subtitle: '${span((cuts[i][1] - cuts[i][0]).round())} · اضغط لتسمع ما قبله',
            onTap: () => _play(at: (cuts[i][0] - 4).clamp(0, double.infinity)),
            trailing: IconButton(icon: Icon(CupertinoIcons.xmark_circle_fill, color: mutedOf(context)), onPressed: () => setState(() => cuts.removeAt(i))),
          ),
      ],
    );
  }
}

class _WavePainter extends CustomPainter {
  final List<int> peaks;
  final List<List<double>> cuts;
  final double len, pos;
  final double? markA;
  final Color tone, muted;
  _WavePainter({required this.peaks, required this.cuts, required this.len, required this.pos, required this.markA, required this.tone, required this.muted});

  // right to left, like the page: the start is on the right
  double _x(double sec, Size s) => len <= 0 ? s.width : s.width * (1 - sec / len);

  @override
  void paint(Canvas c, Size s) {
    final mid = s.height / 2;
    const n = 90;
    var top = 1;
    for (final v in peaks) {
      if (v > top) top = v;
    }
    final bar = Paint()..strokeCap = StrokeCap.round;
    final w = s.width / n;
    for (var i = 0; i < n; i++) {
      double v;
      if (peaks.isEmpty) {
        v = .25;
      } else {
        final a = (i * peaks.length / n).floor(), b = ((i + 1) * peaks.length / n).ceil().clamp(a + 1, peaks.length);
        var m = 0;
        for (var k = a; k < b; k++) {
          if (peaks[k] > m) m = peaks[k];
        }
        v = (m / top).clamp(.06, 1.0);
      }
      final sec = (i + .5) / n * len;
      final cut = cuts.any((c) => sec >= c[0] && sec <= c[1]);
      final played = sec <= pos;
      bar
        ..strokeWidth = w * .55
        ..color = cut ? kRed.withValues(alpha: .35) : (played ? tone : muted.withValues(alpha: .45));
      final x = s.width - (i + .5) * w;
      c.drawLine(Offset(x, mid - v * mid * .92), Offset(x, mid + v * mid * .92), bar);
    }
    for (final k in cuts) {
      final a = _x(k[1], s), b = _x(k[0], s);
      c.drawRRect(RRect.fromLTRBR(a, 0, b, s.height, const Radius.circular(8)), Paint()..color = kRed.withValues(alpha: .10));
    }
    if (markA != null) {
      final x = _x(markA!, s);
      c.drawLine(Offset(x, 0), Offset(x, s.height), Paint()
        ..color = kRed
        ..strokeWidth = 2);
    }
    final px = _x(pos, s);
    c.drawLine(Offset(px, -2), Offset(px, s.height + 2), Paint()
      ..color = tone
      ..strokeWidth = 2.4);
    c.drawCircle(Offset(px, -2), 4, Paint()..color = tone);
  }

  @override
  bool shouldRepaint(covariant _WavePainter o) => true;
}

// ═══════════════════ one sheikh's recordings, for everyone ═══════════════════

class HostLivesPage extends StatelessWidget {
  final String who;
  const HostLivesPage({super.key, required this.who});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: ListenableBuilder(
          listenable: Lives.I,
          builder: (context, _) {
            final list = Lives.I.pastOf(who);
            return ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20), children: [
              Center(child: NameCircle(who, size: 80)),
              const SizedBox(height: 12),
              Text(who, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text('من داخل التطبيق', textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context))),
              const SizedBox(height: 10),
              if (list.isEmpty) const Padding(padding: EdgeInsets.only(top: 40), child: Nothing(CupertinoIcons.mic, 'لا تسجيلات منشورة بعد.')) else ...liveGroups(context, list),
            ]);
          },
        ),
      );
}

/// Published recordings of one sheikh, gathered by series, each row playable.
List<Widget> liveGroups(BuildContext context, List<LiveInfo> list) {
  final g = <String, List<LiveInfo>>{};
  for (final l in list) {
    g.putIfAbsent(l.series.isEmpty ? 'دروس مفردة' : l.series, () => []).add(l);
  }
  return [
    for (final e in g.entries) ...[
      SectionHead(e.key),
      RowsCard(indent: 70, children: [for (final l in e.value) LivePastTile(l, all: e.value, showWho: false)]),
    ],
  ];
}

// ═══════════════════ the developer's and general supervisor's figures ═══════════════════

class LiveStatsPage extends StatefulWidget {
  const LiveStatsPage({super.key});
  @override
  State<LiveStatsPage> createState() => _LiveStatsPageState();
}

class _LiveStatsPageState extends State<LiveStatsPage> {
  Map<String, dynamic>? d;
  String? failed;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await Lives.call('stats', {});
    if (!mounted) return;
    setState(() => j['error'] != null ? failed = '${j['error']}' : d = j);
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    return Scaffold(
      appBar: AppBar(title: const Text('أرقام البث')),
      body: x == null
          ? Waiting(failed: failed != null, onRetry: _load)
          : RefreshIndicator(
              color: toneOf(context),
              onRefresh: _load,
              child: ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20), children: _body(x)),
            ),
    );
  }

  List<Widget> _body(Map<String, dynamic> x) {
    final t = (x['total'] as Map?) ?? {};
    final hosts = [for (final h in (x['hosts'] as List? ?? const [])) h as Map];
    final people = [for (final p in (x['people'] as List? ?? const [])) p as Map];
    final allSecs = (t['secs'] as num?)?.toInt() ?? 0;
    Widget fig3(List<(String, String)> items) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Row(children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(22)),
                  child: Column(children: [
                    Text(items[i].$1, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: toneOf(context))),
                    const SizedBox(height: 3),
                    Text(items[i].$2, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: mutedOf(context))),
                  ]),
                ),
              ),
            ],
          ]),
        );
    return [
      const SizedBox(height: 6),
      fig3([(fig((t['lives'] as num?)?.toInt() ?? 0), 'بثًّا'), (_hours(allSecs), 'من البث'), (fig(hosts.length), 'شيخًا')]),
      fig3([(fig((t['seen'] as num?)?.toInt() ?? 0), 'حضورًا'), (fig((t['people'] as num?)?.toInt() ?? 0), 'بحساباتهم'), (fig((t['plays'] as num?)?.toInt() ?? 0), 'استماعًا')]),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
        child: LensTabs(items: const ['المشايخ', 'المستمعون'], selected: _tab, onChanged: (i) => setState(() => _tab = i)),
      ),
      if (_tab == 0)
        GroupCard(children: [
          if (hosts.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('لم يبثّ أحد بعد.')),
          for (final h in hosts)
            _HostRow(h, allSecs: allSecs, onTap: () => push(context, LiveStudioPage(uid: '${h['uid']}', who: '${h['who'] ?? ''}'))),
        ])
      else
        GroupCard(children: [
          if (people.isEmpty) const Padding(padding: EdgeInsets.all(20), child: Text('لم يحضر أحد بحسابه بعد.')),
          for (final p in people)
            InkWell(
              onTap: () => push(context, _PersonPage(uid: '${p['uid']}', name: '${p['name'] ?? ''}')),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  NameCircle('${p['name'] ?? ''}', size: 34),
                  const SizedBox(width: 12),
                  Expanded(child: Text('${p['name'] ?? ''}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600))),
                  Text('${span((p['secs'] as num?)?.toInt() ?? 0)} · ${fig((p['lives'] as num?)?.toInt() ?? 0)} بث', style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
                ]),
              ),
            ),
        ]),
    ];
  }
}

class _HostRow extends StatelessWidget {
  final Map h;
  final int allSecs;
  final VoidCallback onTap;
  const _HostRow(this.h, {required this.allSecs, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final st = (h['stats'] as Map?) ?? {};
    final secs = (st['secs'] as num?)?.toInt() ?? 0;
    final share = allSecs == 0 ? 0.0 : secs / allSecs;
    final name = '${(h['who'] ?? '').toString().isEmpty ? h['name'] : h['who']}';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          NameCircle(name, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text('${fig((st['lives'] as num?)?.toInt() ?? 0)} بث · ${_hours(secs)} · حضره ${fig((st['seen'] as num?)?.toInt() ?? 0)} · ${fig((st['plays'] as num?)?.toInt() ?? 0)} استماعًا',
                  style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: share, minHeight: 5, color: toneOf(context), backgroundColor: toneOf(context).withValues(alpha: .12)),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Text('${(share * 100).round()}%', style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}

class _PersonPage extends StatefulWidget {
  final String uid, name;
  const _PersonPage({required this.uid, required this.name});
  @override
  State<_PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<_PersonPage> {
  List<Map>? list;
  @override
  void initState() {
    super.initState();
    Lives.call('person', {'uid': widget.uid}).then((j) {
      if (mounted) setState(() => list = [for (final m in (j['list'] as List? ?? const [])) m as Map]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = (list ?? const []).fold<int>(0, (a, m) => a + ((m['secs'] as num?)?.toInt() ?? 0));
    return Scaffold(
      appBar: AppBar(),
      body: list == null
          ? const Waiting()
          : ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20), children: [
              Center(child: NameCircle(widget.name, size: 76)),
              const SizedBox(height: 10),
              Text(widget.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text('حضر ${fig(list!.length)} بثًّا · ${span(total)}', textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context))),
              const SizedBox(height: 10),
              GroupCard(children: [
                for (final m in list!)
                  GroupTile(
                    icon: CupertinoIcons.dot_radiowaves_left_right,
                    title: '${m['title']}',
                    subtitle: '${m['who'] ?? ''}\nبقي ${span((m['secs'] as num?)?.toInt() ?? 0)} من ${span((m['dur'] as num?)?.toInt() ?? 0)}',
                  ),
              ]),
            ]),
    );
  }
}



/// Those the sheikh set over his comments.
class _ModsPage extends StatefulWidget {
  final String? host;
  const _ModsPage({this.host});
  @override
  State<_ModsPage> createState() => _ModsPageState();
}

class _ModsPageState extends State<_ModsPage> {
  List<Map>? list;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([Map<String, dynamic> extra = const {}]) async {
    final j = await Lives.call('mods', {if (widget.host != null) 'host': widget.host, ...extra});
    if (mounted) setState(() => list = [for (final m in (j['list'] as List? ?? const [])) m as Map]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('مشرفوك')),
        body: list == null
            ? const Waiting()
            : ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20), children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                  child: Text('في البث: اضغط مطوّلًا على تعليق من تريده، ثم «اجعله مشرفًا على التعليقات». فيحذف التعليقات المخالفة، ويفتحها ويغلقها. وأسئلة الناس إليك لا يراها أحد غيرك، إلا من فتحت له «يقرأ الأسئلة» هنا.',
                      style: TextStyle(color: mutedOf(context), fontSize: 13, height: 1.7)),
                ),
                if (list!.isEmpty)
                  const Padding(padding: EdgeInsets.only(top: 40), child: Nothing(CupertinoIcons.person_2, 'لا مشرفين بعد.'))
                else
                  GroupCard(children: [
                    for (final m in list!)
                      GroupTile(
                        icon: CupertinoIcons.person_fill,
                        title: '${m['name']}',
                        subtitle: m['qa'] == 1 ? 'يدير التعليقات، ويقرأ أسئلة الناس ويجيب' : 'يدير التعليقات فقط',
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (widget.host == null)
                            Column(mainAxisSize: MainAxisSize.min, children: [
                              CupertinoSwitch(
                                value: m['qa'] == 1,
                                activeTrackColor: kGreen,
                                onChanged: (v) async {
                                  if (v && !await confirm(context, 'يقرأ أسئلة الناس؟', 'يرى «${m['name']}» ما كتبه الناس إليك من أسئلة، ويجيب عنها باسمه. وتستطيع إيقافه متى شئت.', yes: 'أذن له')) return;
                                  _load({'uid': m['uid'], 'qa': v});
                                },
                              ),
                              Text('يقرأ الأسئلة', style: TextStyle(fontSize: 10.5, color: mutedOf(context))),
                            ]),
                          IconButton(
                            icon: const Icon(CupertinoIcons.xmark_circle_fill, color: kRed),
                            onPressed: () async {
                              if (await confirm(context, 'إزالة المشرف', 'لا يبقى «${m['name']}» مشرفًا عندك.', yes: 'أزله', danger: true)) _load({'uid': m['uid'], 'on': false});
                            },
                          ),
                        ]),
                      ),
                  ]),
              ]),
      );
}
