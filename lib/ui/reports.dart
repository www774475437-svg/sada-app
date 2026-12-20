import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/more.dart';
import '../services/vault.dart';
import 'kit.dart';
import 'parts.dart';
import 'sign_in.dart';

const _kinds = [
  ('sheikh', 'الدرس لشيخ آخر', 'اسم الشيخ الصحيح'),
  ('series', 'ليس من هذه السلسلة', 'اسم السلسلة الصحيحة'),
  ('order', 'رقمه أو ترتيبه خطأ', 'رقمه الصحيح، أو قبل أي درس يكون'),
  ('title', 'العنوان خطأ', 'العنوان الصحيح'),
  ('dup', 'مكرر', 'مكرر مع أي درس'),
  ('notlesson', 'ليس درسًا', 'ما هو (إعلان، تلاوة، ...)'),
  ('audio', 'الصوت لا يعمل أو ناقص', 'أين المشكلة'),
  ('other', 'غير ذلك', 'ما الصواب'),
];
String _kindName(String k) => _kinds.firstWhere((x) => x.$1 == k, orElse: () => (k, k, '')).$2;

/// A listener tells the supervisors a lesson is out of its place: whose it is, its series, its order.
/// It reaches «بلاغات الدروس», and the reply comes back to him in «بلاغاتي».
Future<void> reportLesson(BuildContext c, Series s, Lesson l) async {
  if (!await ensureAccount(c, why: 'سجّل الدخول ليصلك الرد على بلاغك.') || !c.mounted) return;
  await showModalBottomSheet(
    context: c,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ReportSheet(s, l),
  );
}

class _ReportSheet extends StatefulWidget {
  final Series s;
  final Lesson l;
  const _ReportSheet(this.s, this.l);
  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  String _kind = 'sheikh';
  final _fix = TextEditingController(), _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _fix.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final mine = Account.I.liveAs.isNotEmpty && More.bare(Account.I.liveAs) == More.bare(widget.s.who);
    final j = await More.I.call('report', {
      'src': widget.l.src,
      'sid': widget.s.sid,
      'title': lessonName(widget.s, widget.l),
      'series': widget.s.name,
      'who': widget.s.who,
      'kind': _kind,
      'fix': _fix.text.trim(),
      'note': [if (mine) '(طلب من الشيخ نفسه)', _note.text.trim()].where((x) => x.isNotEmpty).join(' '),
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
    Navigator.of(context).pop();
    toast(context, 'وصل بلاغك. جزاك الله خيرًا، ويصلك الرد في «بلاغاتي».');
  }

  InputDecoration _dec(String hint) => InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: isDark(context) ? Colors.white.withValues(alpha: .06) : const Color(0xFFF2F2F7),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      );

  @override
  Widget build(BuildContext context) {
    final hint = _kinds.firstWhere((k) => k.$1 == _kind).$3;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Sheet(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                IconSquare(CupertinoIcons.flag_fill, size: 34, color: kRed),
                const SizedBox(width: 10),
                const Expanded(child: Text('إبلاغ عن خطأ في الدرس', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 8),
              Text(lessonName(widget.s, widget.l), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w700, height: 1.5)),
              if (widget.s.who.isNotEmpty) Text(widget.s.who, style: TextStyle(color: mutedOf(context), fontSize: 13)),
              const SizedBox(height: 14),
              Text('ما الخطأ؟', style: TextStyle(fontWeight: FontWeight.w700, color: toneOf(context))),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in _kinds)
                  GestureDetector(
                    onTap: () => setState(() => _kind = k.$1),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                      decoration: BoxDecoration(
                        color: _kind == k.$1 ? toneOf(context) : (isDark(context) ? Colors.white.withValues(alpha: .07) : const Color(0xFFF2F2F7)),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(k.$2, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _kind == k.$1 ? Colors.white : inkOf(context))),
                    ),
                  ),
              ]),
              const SizedBox(height: 12),
              TextField(controller: _fix, decoration: _dec(hint)),
              const SizedBox(height: 10),
              TextField(controller: _note, minLines: 1, maxLines: 4, decoration: _dec('دليلك أو ملاحظتك (إن شئت): رابط الأصل، أو أين سمعت الاسم')),
              const SizedBox(height: 16),
              SoftButton(label: _busy ? 'يُرسل…' : 'أرسل البلاغ', icon: CupertinoIcons.paperplane_fill, onTap: _busy ? null : _send),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The confirmation mark beside a lesson a supervisor checked.
class VerifiedMark extends StatelessWidget {
  final double size;
  const VerifiedMark({super.key, this.size = 16});
  @override
  Widget build(BuildContext context) => Icon(CupertinoIcons.checkmark_seal_fill, size: size, color: kGreen);
}

/// A supervisor confirms (or takes back) that a lesson is right: its sheikh, series and order.
Future<bool> verifyLesson(BuildContext c, Series s, Lesson l, bool on) async {
  final j = await More.I.call('verify', {'src': l.src, 'sid': s.sid, 'on': on, 'who': s.who});
  if (!c.mounted) return false;
  if (j['error'] != null) {
    toast(c, '${j['error']}', bad: true);
    return false;
  }
  l.vby = on ? Account.I.name : '';
  HapticFeedback.selectionClick();
  return true;
}

// ═══════════ the supervisors' list of reports ═══════════

class LessonReportsPage extends StatefulWidget {
  const LessonReportsPage({super.key});
  @override
  State<LessonReportsPage> createState() => _LessonReportsPageState();
}

class _LessonReportsPageState extends State<LessonReportsPage> {
  int _tab = 0;
  List<Map>? list;
  int open = 0, closed = 0;
  String? failed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await More.I.call('report/list', {'done': _tab == 1});
    if (!mounted) return;
    setState(() {
      if (j['error'] != null) {
        failed = '${j['error']}';
      } else {
        list = [for (final m in j['list'] as List) m as Map];
        open = (j['open'] as num?)?.toInt() ?? 0;
        closed = (j['closed'] as num?)?.toInt() ?? 0;
        failed = null;
      }
    });
  }

  Future<void> _set(Map r, Map<String, dynamic> what) async {
    final j = await More.I.call('report/set', {'id': r['id'], ...what});
    if (!mounted) return;
    if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
    _load();
  }

  /// All the reports shown, as one file to send: opens in any spreadsheet, and Claude reads it to correct them.
  Future<void> _export() async {
    final rows = list ?? const [];
    if (rows.isEmpty) return toast(context, 'لا بلاغات لتُشارَك.');
    String q(Object? v) => '"${'$v'.replaceAll('"', '""').replaceAll('\n', ' ')}"';
    final b = StringBuffer('\uFEFF');
    b.writeln(['الرقم', 'الدرس', 'السلسلة', 'الشيخ', 'الخطأ', 'الصواب', 'الملاحظة', 'المبلّغ', 'التاريخ', 'رابط الدرس', 'رقم الأصل', 'الرد'].map(q).join(','));
    for (final r in rows) {
      final d = DateTime.fromMillisecondsSinceEpoch((r['at'] as num).toInt());
      b.writeln([
        r['id'],
        r['title'],
        r['series'],
        r['who'],
        _kindName('${r['kind']}'),
        r['fix'],
        r['note'],
        r['name'],
        '${d.year}/${d.month}/${d.day}',
        (r['src'] as num? ?? 0) > 0 ? 'https://t.me/$kSourceChannel/${r['src']}' : '',
        r['src'],
        r['reply'],
      ].map(q).join(','));
    }
    final dir = await getTemporaryDirectory();
    final now = DateTime.now();
    final f = File('${dir.path}/بلاغات الدروس ${now.year}-${now.month}-${now.day}.csv');
    await f.writeAsString(b.toString());
    await Share.shareXFiles([XFile(f.path, mimeType: 'text/csv')], text: 'بلاغات دروس صدى السلفية (${rows.length})');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('بلاغات الدروس'),
        actions: [IconButton(tooltip: 'شاركها كملف', icon: const Icon(CupertinoIcons.square_arrow_up), onPressed: _export)],
      ),
      body: RefreshIndicator(
        color: toneOf(context),
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: LensTabs(
                items: ['جديدة ($open)', 'منتهية ($closed)'],
                selected: _tab,
                onChanged: (i) {
                  setState(() {
                    _tab = i;
                    list = null;
                  });
                  _load();
                }),
          ),
          if (list == null)
            SizedBox(height: 300, child: Waiting(failed: failed != null, onRetry: _load))
          else if (list!.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 60), child: Nothing(CupertinoIcons.flag, 'لا بلاغات هنا.'))
          else
            for (final r in list!) _card(r),
        ]),
      ),
    );
  }

  Widget _card(Map r) {
    final d = DateTime.fromMillisecondsSinceEpoch((r['at'] as num).toInt());
    final src = (r['src'] as num?)?.toInt() ?? 0;
    return Sheet(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: kRed.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
            child: Text(_kindName('${r['kind']}'), style: const TextStyle(color: kRed, fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
          const Spacer(),
          Text('${d.year}/${d.month}/${d.day}', style: TextStyle(color: mutedOf(context), fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        Text('${r['title']}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.5)),
        Text([r['series'], r['who']].where((x) => '$x'.isNotEmpty).join(' · '), style: TextStyle(color: toneOf(context), fontSize: 13, fontWeight: FontWeight.w600)),
        if ('${r['fix']}'.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('الصواب: ${r['fix']}', style: const TextStyle(fontSize: 14.5, height: 1.6, fontWeight: FontWeight.w600)),
        ],
        if ('${r['note']}'.isNotEmpty) Text('${r['note']}', style: TextStyle(fontSize: 13.5, height: 1.6, color: mutedOf(context))),
        const SizedBox(height: 6),
        Text('المبلّغ: ${r['name']}', style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
        if ('${r['reply']}'.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: kGreen.withValues(alpha: .10), borderRadius: BorderRadius.circular(14)),
            child: Text('الرد (${r['rby']}): ${r['reply']}', style: const TextStyle(fontSize: 13.5, height: 1.6)),
          ),
        ],
        const SizedBox(height: 10),
        Row(children: [
          if (src > 0)
            GlassCircle(CupertinoIcons.link, size: 40, tip: 'انسخ رابط الأصل', onTap: () {
              Clipboard.setData(ClipboardData(text: 'https://t.me/$kSourceChannel/$src'));
              toast(context, 'نُسخ رابط الدرس في قناة المؤسسة');
            }),
          const SizedBox(width: 8),
          Expanded(
            child: SoftButton(
              label: 'ردّ عليه',
              icon: CupertinoIcons.reply,
              soft: true,
              height: 42,
              onTap: () async {
                final t = await askText(context, 'الرد على البلاغ', initial: '${r['reply'] ?? ''}', hint: 'مثل: جزاك الله خيرًا، صُحّح');
                if (t != null && t.trim().isNotEmpty) _set(r, {'reply': t.trim()});
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SoftButton(
              label: r['done'] == 1 ? 'أعده جديدًا' : 'تم',
              icon: r['done'] == 1 ? CupertinoIcons.arrow_counterclockwise : CupertinoIcons.checkmark_alt,
              height: 42,
              color: r['done'] == 1 ? null : kGreen,
              onTap: () => _set(r, {'done': r['done'] != 1}),
            ),
          ),
          if (Account.I.isGeneral) ...[
            const SizedBox(width: 8),
            GlassCircle(CupertinoIcons.trash, size: 40, color: kRed, tip: 'احذف', onTap: () async {
              if (await confirm(context, 'حذف البلاغ', 'يُحذف هذا البلاغ.', yes: 'احذف', danger: true)) _set(r, {'del': true});
            }),
          ],
        ]),
      ]),
    );
  }
}

// ═══════════ the listener's own: his reports and his questions, with their replies ═══════════

class MyRepliesPage extends StatefulWidget {
  const MyRepliesPage({super.key});
  @override
  State<MyRepliesPage> createState() => _MyRepliesPageState();
}

class _MyRepliesPageState extends State<MyRepliesPage> {
  int _tab = 0;
  List<Map>? reports, asks;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final a = await More.I.call('report/mine', {'seen': true});
    final b = await More.I.call('qa/mine', {'seen': true});
    final opened = <Map>[];
    for (final m in (b['list'] as List? ?? const [])) {
      final x = Map.of(m as Map);
      if (x['enc'] == 1) {
        x['text'] = await Vault.I.open('${x['tme']}') ?? '(سؤال مشفّر لجهاز آخر)';
        x['reply'] = '${x['reply']}'.isEmpty ? '' : (await Vault.I.open('${x['reply']}') ?? '(جواب مشفّر لجهاز آخر)');
      }
      opened.add(x);
    }
    if (!mounted) return;
    setState(() {
      reports = [for (final m in (a['list'] as List? ?? const [])) m as Map];
      asks = opened;
    });
    More.I.replies = 0;
    More.I.answers = 0;
    More.I.checkInbox();
  }

  @override
  Widget build(BuildContext context) {
    final list = _tab == 0 ? reports : asks;
    return Scaffold(
      appBar: AppBar(title: const Text('بلاغاتي وأسئلتي')),
      body: ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: LensTabs(items: const ['بلاغاتي', 'أسئلتي للمشايخ'], selected: _tab, onChanged: (i) => setState(() => _tab = i)),
        ),
        if (list == null)
          const SizedBox(height: 300, child: Waiting())
        else if (list.isEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Nothing(_tab == 0 ? CupertinoIcons.flag : CupertinoIcons.question_circle,
                  _tab == 0 ? 'لم تُبلغ عن شيء بعد. تجد «إبلاغ عن خطأ» تحت كل درس.' : 'لم تسأل شيخًا بعد. تجد «اسأل الشيخ» في صفحته.'))
        else
          for (final r in list)
            Sheet(
              margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (_tab == 0) ...[
                  Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.5)),
                  Text('${_kindName('${r['kind']}')}${'${r['fix']}'.isEmpty ? '' : ': ${r['fix']}'}', style: TextStyle(color: mutedOf(context), fontSize: 13.5)),
                ] else ...[
                  Text('إلى ${r['who']}', style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text('${r['text']}', style: const TextStyle(fontSize: 15, height: 1.6)),
                ],
                const SizedBox(height: 8),
                if ('${r['reply']}'.isEmpty)
                  Text(_tab == 0 && r['done'] == 1 ? 'نُظر فيه' : 'لم يُرد عليه بعد', style: TextStyle(color: mutedOf(context), fontSize: 13))
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: kGreen.withValues(alpha: .10), borderRadius: BorderRadius.circular(16)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_tab == 0 ? 'رد المشرف' : 'الجواب', style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800, fontSize: 12.5)),
                      const SizedBox(height: 3),
                      Text('${r['reply']}', style: const TextStyle(fontSize: 14.5, height: 1.7)),
                    ]),
                  ),
              ]),
            ),
      ]),
    );
  }
}

/// A listener writes a question to a sheikh who joined the app. It reaches the sheikh and those he set over his comments.
Future<void> askSheikh(BuildContext c, String who, {String key = ''}) async {
  if (!await ensureAccount(c, why: 'سجّل الدخول ليصلك الجواب.') || !c.mounted) return;
  if (key.isEmpty) key = '${(await More.I.sheikh(who))['key'] ?? ''}';
  if (!c.mounted) return;
  if (key.isEmpty) return toast(c, 'لم يفتح الشيخ رسائله الخاصة في التطبيق بعد.', bad: true);
  if (!await vaultReady(c) || !c.mounted) return;
  final t = await askText(c, 'سؤالك إلى $who', hint: 'مشفّر: لا يقرؤه إلا الشيخ وأنت', lines: 5);
  if (t == null || t.trim().length < 5 || !c.mounted) return;
  // locked twice: once for the sheikh, once for the asker himself; the server keeps only the locked words
  final j = await More.I.call('qa/ask', {'who': who, 'text': await Vault.seal(t.trim(), key), 'tme': await Vault.seal(t.trim(), Vault.I.pub)});
  if (!c.mounted) return;
  toast(c, j['error'] != null ? '${j['error']}' : 'وصل سؤالك. يصلك الجواب في «بلاغاتي وأسئلتي».', bad: j['error'] != null);
}

/// The sheikh's questions from the people: answer, or put aside.
class SheikhQuestionsPage extends StatefulWidget {
  final String? host;
  const SheikhQuestionsPage({super.key, this.host});
  @override
  State<SheikhQuestionsPage> createState() => _SheikhQuestionsPageState();
}

class _SheikhQuestionsPageState extends State<SheikhQuestionsPage> {
  List<Map>? list;
  String? failed;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!await vaultReady(context)) {
      if (mounted) setState(() => failed = 'افتح رسائلك أولًا');
      return;
    }
    final j = await More.I.call('qa/list', {if (widget.host != null) 'host': widget.host});
    if (j['error'] != null) {
      if (mounted) setState(() => failed = '${j['error']}');
      return;
    }
    final out = <Map>[];
    for (final m in j['list'] as List) {
      final x = Map.of(m as Map);
      if (x['enc'] == 1) {
        x['text'] = await Vault.I.open('${x['text']}') ?? '(مشفّر لجهازك القديم)';
        x['reply'] = '${x['rme']}'.isEmpty ? '' : (await Vault.I.open('${x['rme']}') ?? '(مشفّر لجهازك القديم)');
      }
      out.add(x);
    }
    if (mounted) setState(() => list = out);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('أسئلة الناس'), actions: [
          IconButton(tooltip: 'حماية الرسائل', icon: const Icon(CupertinoIcons.lock_shield), onPressed: () => vaultSheet(context)),
        ]),
        body: list == null
            ? Waiting(failed: failed != null, onRetry: _load)
            : list!.isEmpty
                ? const Nothing(CupertinoIcons.question_circle, 'لا أسئلة بعد.')
                : RefreshIndicator(
                    color: toneOf(context),
                    onRefresh: _load,
                    child: ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20, top: 6), children: [
                      for (final r in list!)
                        Sheet(
                          margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Row(children: [
                              NameCircle('${r['name']}', size: 28),
                              const SizedBox(width: 8),
                              Expanded(child: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700))),
                              Text(liveAgo((r['at'] as num).toInt()), style: TextStyle(color: mutedOf(context), fontSize: 12)),
                            ]),
                            const SizedBox(height: 8),
                            Text('${r['text']}', style: const TextStyle(fontSize: 15, height: 1.7)),
                            if ('${r['reply']}'.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(color: kGreen.withValues(alpha: .10), borderRadius: BorderRadius.circular(14)),
                                child: Text('${r['reply']}', style: const TextStyle(fontSize: 14, height: 1.6)),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(
                                child: SoftButton(
                                  label: '${r['reply']}'.isEmpty ? 'أجب' : 'عدّل الجواب',
                                  icon: CupertinoIcons.reply,
                                  height: 42,
                                  onTap: () async {
                                    final t = await askText(context, 'الجواب', initial: '${r['reply'] ?? ''}', lines: 6);
                                    if (t == null || t.trim().isEmpty) return;
                                    final theirs = await Vault.pubOf('${r['uid']}');
                                    if (theirs.isEmpty) {
                                      if (context.mounted) toast(context, 'تعذّر الوصول إلى مفتاح السائل.', bad: true);
                                      return;
                                    }
                                    final j = await More.I.call('qa/reply', {'id': r['id'], 'reply': await Vault.seal(t.trim(), theirs), 'rme': await Vault.seal(t.trim(), Vault.I.pub)});
                                    if (context.mounted && j['error'] != null) toast(context, '${j['error']}', bad: true);
                                    _load();
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 100,
                                child: SoftButton(
                                  label: 'أخفِه',
                                  soft: true,
                                  height: 42,
                                  onTap: () async {
                                    await More.I.call('qa/reply', {'id': r['id'], 'hide': true, if (widget.host != null) 'host': widget.host});
                                    _load();
                                  },
                                ),
                              ),
                            ]),
                          ]),
                        ),
                    ]),
                  ),
      );
}

String liveAgo(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 60) return 'قبل ${d.inMinutes} د';
  if (d.inHours < 24) return 'قبل ${d.inHours} س';
  return 'قبل ${d.inDays} يوم';
}

// ═══════════ who confirmed what ═══════════

class VerifyLogPage extends StatefulWidget {
  const VerifyLogPage({super.key});
  @override
  State<VerifyLogPage> createState() => _VerifyLogPageState();
}

class _VerifyLogPageState extends State<VerifyLogPage> {
  Map<String, dynamic>? d;
  @override
  void initState() {
    super.initState();
    More.I.call('verify/log').then((j) {
      if (mounted) setState(() => d = j);
    });
  }

  @override
  Widget build(BuildContext context) {
    final x = d;
    final list = [for (final m in (x?['list'] as List? ?? const [])) m as Map];
    final by = [for (final m in (x?['by'] as List? ?? const [])) m as Map];
    return Scaffold(
      appBar: AppBar(title: const Text('سجلّ التوثيق')),
      body: x == null
          ? const Waiting()
          : x['error'] != null
              ? Nothing(CupertinoIcons.lock, '${x['error']}')
              : ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 20), children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      const VerifiedMark(size: 26),
                      const SizedBox(width: 8),
                      Text('${fig((x['total'] as num?)?.toInt() ?? 0)} درسًا موثّقًا', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  if (by.isNotEmpty)
                    GroupCard(title: 'من وثّق', children: [
                      for (final b in by) GroupTile(icon: CupertinoIcons.person_fill, title: '${b['name']}', trailing: Text(fig((b['n'] as num).toInt()), style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w800))),
                    ]),
                  GroupCard(title: 'آخر ما وُثّق', children: [
                    for (final r in list)
                      GroupTile(
                        icon: r['onoff'] == 1 ? CupertinoIcons.checkmark_seal_fill : CupertinoIcons.xmark_seal,
                        color: r['onoff'] == 1 ? kGreen : kRed,
                        title: '${r['cap'] ?? ''}'.isEmpty ? 'درس ${r['src']}' : '${r['cap']}',
                        subtitle: [if (r['series'] != null) '${r['series']}', '${r['name']} · ${liveAgo((r['at'] as num).toInt())}', if (r['onoff'] != 1) 'أُلغي توثيقه'].join('\n'),
                      ),
                  ]),
                ]),
    );
  }
}


// ═══════════ the lock of private messages ═══════════

/// Makes sure this phone can read and write private words. On a new phone with a key kept by a word,
/// it asks for that word once.
Future<bool> vaultReady(BuildContext c) async {
  final st = await Vault.I.ready();
  if (st == 'ready') return true;
  if (st == 'none' || !c.mounted) return false;
  final w = await askText(c, 'افتح رسائلك على هذا الجوال', hint: 'الكلمة التي حفظت بها رسائلك');
  if (w == null || !c.mounted) return false;
  final why = await Vault.I.restore(w);
  if (!c.mounted) return false;
  if (why != null) {
    toast(c, why, bad: true);
    return false;
  }
  toast(c, 'فُتحت رسائلك على هذا الجوال.');
  return true;
}

/// What the lock is, and the word that keeps it for a new phone.
Future<void> vaultSheet(BuildContext c) async {
  await Vault.I.ready();
  if (!c.mounted) return;
  await showModalBottomSheet(
    context: c,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      top: false,
      child: Sheet(
        margin: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconSquare(CupertinoIcons.lock_shield_fill, size: 36, color: kGreen),
            const SizedBox(width: 10),
            const Expanded(child: Text('الرسائل الخاصة مشفّرة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 10),
          Text('أسئلة الناس إليك وأجوبتك تُقفل على جوالك بمفتاح لا يخرج منه. فلا يقرؤها أحد غيرك وغير صاحب السؤال: لا المشرفون، ولا المطوّر، ولا الخادم.',
              style: TextStyle(color: mutedOf(ctx), fontSize: 13.5, height: 1.8)),
          const SizedBox(height: 10),
          Text(Vault.I.backedUp ? 'مفتاحك محفوظ بكلمتك: إن غيّرت جوالك فتحت رسائلك بها.' : 'احفظ مفتاحك بكلمة تختارها، وإلا ضاعت رسائلك القديمة إن غيّرت جوالك أو حذفت التطبيق.',
              style: TextStyle(fontSize: 13.5, height: 1.8, fontWeight: FontWeight.w700, color: Vault.I.backedUp ? kGreen : kRed)),
          const SizedBox(height: 14),
          SoftButton(
            label: Vault.I.backedUp ? 'غيّر كلمة الحفظ' : 'احفظ مفتاحي بكلمة',
            icon: CupertinoIcons.lock_fill,
            onTap: () async {
              final w = await askText(ctx, 'كلمة حفظ الرسائل', hint: 'ست خانات أو أكثر، لا تنسها: لا نستطيع استرجاعها');
              if (w == null || !ctx.mounted) return;
              final why = await Vault.I.backup(w);
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              toast(c, why ?? 'حُفظ مفتاحك. احفظ الكلمة عندك في مكان آمن.', bad: why != null);
            },
          ),
        ]),
      ),
    ),
  );
}

/// A supervisor's own note about a sheikh: locked for him alone.
Future<void> privateNote(BuildContext c, String who) async {
  if (!await ensureAccount(c) || !c.mounted) return;
  if (!await vaultReady(c) || !c.mounted) return;
  final j = await More.I.call('pnote/get', {'who': who});
  final old = '${j['ct'] ?? ''}'.isEmpty ? '' : (await Vault.I.open('${j['ct']}') ?? '');
  if (!c.mounted) return;
  final t = await askText(c, 'ملاحظتي الخاصة عن $who', initial: old, hint: 'لا يراها أحد غيرك', lines: 6);
  if (t == null || !c.mounted) return;
  final r = await More.I.call('pnote/set', {'who': who, 'ct': t.trim().isEmpty ? '' : await Vault.seal(t.trim(), Vault.I.pub)});
  if (c.mounted) toast(c, r['error'] != null ? '${r['error']}' : (t.trim().isEmpty ? 'حُذفت الملاحظة' : 'حُفظت مشفّرة، لا يراها غيرك'), bad: r['error'] != null);
}
