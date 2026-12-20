import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/forum.dart';
import '../services/store.dart';
import 'kit.dart';
import 'parts.dart';
import 'profile.dart';
import 'sign_in.dart';
import 'voice.dart';

const kForumRules14 = [
  'الكلام بأدب واحترام، فلا سبّ ولا سخرية من أحد.',
  'موضوع المنتدى العلم الشرعي ودروس المشايخ وما ينفع.',
  'لا تنسب قولًا إلى عالم إلا متثبّتًا، واذكر المصدر إن استطعت.',
  'لا يُنشر ما يخالف الشرع، ولا كلام بغير علم في الدين.',
  'من نشر رابطًا خارجيًا أو رقم هاتفه حُظر.',
  'لا إعلانات، ولا يُطلب مال ولا تبرعات.',
  'لا جدال ولا خصومات، ومن اختلف مع أخيه فبالحسنى.',
  'لا تكرّر الرسالة الواحدة.',
  'لا تُنشر معلومات شخصية، لا لك ولا لغيرك.',
  'الكتابة بالعربية، والفصحى أولى.',
  'من نقل كلامًا أو فائدة لغيره فلينسبه إلى صاحبه.',
  'من رأى مخالفة فليضغط «بلاغ» ولا يردّ عليها بنفسه.',
  'قرار المشرف يُحترم، ومن عنده اعتراض فليراسل الإدارة.',
  'من خالف نُبّه، فإن عاد أُوقف، فإن عاد حُظر.',
];

String fAgo(int ms) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
  if (d.inMinutes < 1) return 'الآن';
  if (d.inMinutes < 60) return 'قبل ${d.inMinutes} د';
  if (d.inHours < 24) return 'قبل ${d.inHours} س';
  if (d.inDays == 1) return 'أمس';
  if (d.inDays == 2) return 'قبل يومين';
  return d.inDays <= 10 ? 'قبل ${d.inDays} أيام' : 'قبل ${d.inDays} يومًا';
}

String forumRulesText() {
  final custom = '${Forum.I.state['rules'] ?? ''}'.trim();
  if (custom.isNotEmpty) return custom;
  return [for (var i = 0; i < kForumRules14.length; i++) '${i + 1}. ${kForumRules14[i]}'].join('\n');
}

Future<void> showForumRules(BuildContext c) => confirm(c, 'قواعد المنتدى', forumRulesText(), yes: 'حسنًا');

/// A person's round picture: his photo once a supervisor accepted it, else the letter circle.
class FAvatar extends StatelessWidget {
  final String name;
  final int photo;
  final double size;
  const FAvatar(this.name, this.photo, {super.key, this.size = 40});
  @override
  Widget build(BuildContext context) {
    if (photo <= 0) return NameCircle(name, size: size);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: kGold.withValues(alpha: .7), width: 1.5)),
      child: ClipOval(child: Image.network(Forum.img(photo), fit: BoxFit.cover, errorBuilder: (_, __, ___) => NameCircle(name, size: size))),
    );
  }
}

// ═══════════ the forum ═══════════

class ForumPage extends StatefulWidget {
  const ForumPage({super.key});
  @override
  State<ForumPage> createState() => _ForumPageState();
}

class _ForumPageState extends State<ForumPage> with WidgetsBindingObserver {
  final List<FMsg> _msgs = [];
  final _text = TextEditingController();
  final _q = TextEditingController();
  final _scroll = ScrollController();
  Timer? _tick;
  bool _loading = true, _failed = false, _sending = false, _searching = false, _older = true, _readyOpen = false, _recording = false;
  String? _img; // a picture waiting to be sent, made light
  FMsg? _reply;
  List<FMsg>? _found; // results from the whole forum

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    Forum.I.refreshMe();
    _tick = Timer.periodic(const Duration(seconds: 7), (_) => _poll());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _poll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _text.dispose();
    _q.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final j = await Forum.I.get('list');
    if (!mounted) return;
    if (j['error'] != null) {
      setState(() {
        _failed = true;
        _loading = false;
      });
      return;
    }
    Forum.I.state = Map<String, dynamic>.from(j['state'] as Map);
    setState(() {
      _msgs
        ..clear()
        ..addAll([for (final m in j['msgs'] as List) FMsg(m as Map)]);
      _older = _msgs.length >= 60;
      _loading = false;
      _failed = false;
    });
    _seen();
  }

  Future<void> _poll() async {
    if (_loading || !mounted) return;
    final after = _msgs.isEmpty ? 0 : _msgs.last.id;
    final j = await Forum.I.get(after == 0 ? 'list' : 'list?after=$after');
    if (!mounted || j['error'] != null) return;
    Forum.I.state = Map<String, dynamic>.from(j['state'] as Map);
    final gone = {for (final g in (j['gone'] as List? ?? const [])) (g as num).toInt()};
    final add = [for (final m in j['msgs'] as List) FMsg(m as Map)].where((m) => !_msgs.any((x) => x.id == m.id)).toList();
    if (add.isEmpty && gone.isEmpty) {
      setState(() {});
      return;
    }
    setState(() {
      _msgs.removeWhere((m) => gone.contains(m.id));
      _msgs.addAll(add);
    });
    _seen();
  }

  void _seen() {
    if (_msgs.isNotEmpty) Forum.I.markSeen(_msgs.last.id);
  }

  Future<void> _more() async {
    if (_msgs.isEmpty) return;
    final j = await Forum.I.get('list?before=${_msgs.first.id}');
    if (!mounted || j['error'] != null) return;
    final old = [for (final m in j['msgs'] as List) FMsg(m as Map)];
    setState(() {
      _msgs.insertAll(0, old.where((m) => !_msgs.any((x) => x.id == m.id)));
      _older = old.length >= 60;
    });
    if (old.isEmpty) toast(context, 'لا أقدم من ذلك: تُحفظ رسائل ثلاثين يومًا.');
  }

  Iterable<FMsg> get _shown {
    final q = _q.text.trim();
    Iterable<FMsg> l = _found ?? _msgs;
    l = l.where((m) => !Store.I.blocked.contains(m.uid));
    if (q.isNotEmpty && _found == null) l = l.where((m) => m.text.contains(q) || m.name.contains(q));
    return l;
  }

  String? get _why {
    if (kIsWeb && const bool.fromEnvironment('SHOTS')) return null;
    if (!Account.I.signedIn) return 'ادخل بحسابك لتكتب. اضغط هنا';
    return Forum.I.me['why'] as String?;
  }

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final b = r?.files.single.bytes;
    if (b == null) return;
    final s = await Forum.shrink(b);
    if (!mounted) return;
    if (s == null) return toast(context, 'تعذّر فتح الصورة.', bad: true);
    setState(() => _img = s);
  }

  Future<void> _send([String? ready]) async {
    final t = (ready ?? _text.text).trim();
    if ((t.isEmpty && _img == null) || _sending) return;
    if (!await ensureAccount(context, why: 'سجّل الدخول لتكتب في المنتدى باسمك.')) return;
    if (!mounted) return;
    if (!Store.I.forumOk) {
      if (!await confirm(context, 'قواعد المنتدى', '${forumRulesText()}\n\nبالكتابة توافق على هذه القواعد.', yes: 'أوافق')) return;
      Store.I.agreeForum();
      if (!mounted) return;
    }
    setState(() => _sending = true);
    final j = await Forum.I.call('send', {'text': t, if (_reply != null) 'rid': _reply!.id, if (_img != null) 'img': _img});
    if (!mounted) return;
    setState(() => _sending = false);
    if (j['error'] != null) {
      toast(context, '${j['error']}', bad: true);
      Forum.I.refreshMe();
      return;
    }
    HapticFeedback.lightImpact();
    if (ready == null) _text.clear();
    setState(() {
      _img = null;
      _reply = null;
    });
    if (j['pending'] == true) toast(context, 'وصلت رسالتك، وتظهر بعد موافقة المشرف.');
    Forum.I.me = {...Forum.I.me, 'left': j['left']};
    await _poll();
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  Future<void> _voice() async {
    if (!await ensureAccount(context, why: 'سجّل الدخول لترسل رسالة صوتية.') || !mounted) return;
    if (!Store.I.forumOk) {
      if (!await confirm(context, 'قواعد المنتدى', '${forumRulesText()}\n\nبالكتابة توافق على هذه القواعد.', yes: 'أوافق')) return;
      Store.I.agreeForum();
      if (!mounted) return;
    }
    setState(() => _recording = true);
  }

  Future<void> _sendVoice(String b64, int secs) async {
    final j = await Forum.I.call('send', {'voice': b64, 'dur': secs, if (_reply != null) 'rid': _reply!.id});
    if (!mounted) return;
    setState(() => _recording = false);
    if (j['error'] != null) {
      toast(context, '${j['error']}', bad: true);
      return;
    }
    setState(() => _reply = null);
    if (j['pending'] == true) toast(context, 'وصلت رسالتك، وتظهر بعد موافقة المشرف.');
    Forum.I.me = {...Forum.I.me, 'left': j['left']};
    await _poll();
  }

  Future<void> _menu(BuildContext bctx, FMsg m) async {
    final a = Account.I;
    final mine = a.signedIn && m.uid == a.uid;
    final saved = Forum.I.saved.containsKey(m.id);
    final v = await showGlassMenuFrom<String>(bctx, [
      const MenuItem('reply', 'ردّ', CupertinoIcons.reply),
      if (m.text.isNotEmpty) const MenuItem('copy', 'نسخ', CupertinoIcons.doc_on_doc),
      MenuItem('save', saved ? 'إزالة من المحفوظات' : 'احفظها عندي', saved ? CupertinoIcons.bookmark_fill : CupertinoIcons.bookmark),
      const MenuItem('who', 'صفحة صاحبها', CupertinoIcons.person_crop_circle),
      if (!mine) const MenuItem('report', 'بلاغ', CupertinoIcons.flag),
      if (!mine && !a.isStaff) const MenuItem('block', 'احجب صاحبها', CupertinoIcons.eye_slash),
      if (a.isStaff && !mine) const MenuItem('mod', 'إجراء على صاحبها', CupertinoIcons.shield_lefthalf_fill),
      if (a.isStaff) const MenuItem('pin', 'ثبّتها في الأعلى', CupertinoIcons.pin),
      if (mine || a.isStaff) const MenuItem('del', 'حذف', CupertinoIcons.trash, kRed),
    ]);
    if (!mounted || v == null) return;
    switch (v) {
      case 'reply':
        setState(() => _reply = m);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: m.text));
        if (mounted) toast(context, 'نُسخ النص');
      case 'save':
        final on = await Forum.I.toggleSave(m);
        if (mounted) toast(context, on ? 'حُفظت في «المحفوظات» من قائمة المنتدى' : 'أُزيلت من المحفوظات');
      case 'who':
        personSheet(context, m.uid, m.name, m.ph);
      case 'report':
        if (!await ensureAccount(context, why: 'سجّل الدخول ليصل بلاغك.') || !mounted) return;
        final why = await showGlassMenuFrom<String>(bctx, const [
          MenuItem('إساءة أو سبّ', 'إساءة أو سبّ'),
          MenuItem('كلام بغير علم في الدين', 'كلام بغير علم في الدين'),
          MenuItem('إعلان أو طلب مال', 'إعلان أو طلب مال'),
          MenuItem('رابط أو رقم هاتف', 'رابط أو رقم هاتف'),
          MenuItem('خارج موضوع المنتدى', 'خارج موضوع المنتدى'),
        ]);
        if (why == null || !mounted) return;
        await Forum.I.call('report', {'id': m.id, 'why': why});
        if (mounted) toast(context, 'وصل بلاغك إلى المشرفين. جزاك الله خيرًا.');
      case 'block':
        if (!await confirm(context, 'حجب ${m.name}', 'لا ترى رسائله في المنتدى. ترفع الحجب من زر «من حجبتهم» في أعلى المنتدى.', yes: 'احجبه')) return;
        Store.I.block(m.uid, true);
        Forum.I.blockName(m.uid, m.name);
        if (mounted) setState(() {});
      case 'mod':
        await modUser(context, m.uid, m.name);
      case 'pin':
        final j = await Forum.I.call('mod/cfg', {
          'set': {'pin': '${m.name}: ${m.text}'}
        });
        if (mounted) toast(context, j['error'] != null ? '${j['error']}' : 'ثُبّتت في أعلى المنتدى');
        _poll();
      case 'del':
        if (!await confirm(context, 'حذف الرسالة', 'تُحذف من المنتدى عند الجميع.', yes: 'احذف', danger: true)) return;
        final j = await Forum.I.call('del', {'id': m.id});
        if (!mounted) return;
        if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
        setState(() => _msgs.removeWhere((x) => x.id == m.id));
    }
  }

  Future<void> _searchAll() async {
    final q = _q.text.trim();
    if (q.length < 2) return;
    final j = await Forum.I.get('search?q=${Uri.encodeQueryComponent(q)}');
    if (!mounted) return;
    setState(() => _found = [for (final m in (j['msgs'] as List? ?? const [])) FMsg(m as Map)].reversed.toList());
  }

  Future<void> _topMenu(BuildContext bctx) async {
    final v = await showGlassMenuFrom<String>(bctx, [
      const MenuItem('media', 'الروابط والصور والمحفوظات', CupertinoIcons.photo_on_rectangle),
      const MenuItem('ready', 'ردود جاهزة', CupertinoIcons.text_bubble),
      const MenuItem('rules', 'قواعد المنتدى', CupertinoIcons.doc_text),
      const MenuItem('me', 'صفحتي', CupertinoIcons.person_crop_circle),
      if (Account.I.isStaff) const MenuItem('mod', 'إشراف المنتدى', CupertinoIcons.shield_lefthalf_fill),
    ]);
    if (!mounted || v == null) return;
    if (v == 'media') push(context, ForumMediaPage(msgs: _msgs));
    if (v == 'ready') readySheet(context, onPick: (t) => _send(t));
    if (v == 'rules') showForumRules(context);
    if (v == 'me') push(context, const MyPage());
    if (v == 'mod') Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ForumModPage())).then((_) => _poll());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Forum.I, Account.I, Store.I]),
      builder: (context, _) {
        final st = Forum.I.state;
        final open = st['open'] == true;
        final pin = '${st['pin'] ?? ''}';
        final shown = _shown.toList();
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(mainAxisSize: MainAxisSize.min, children: [
              const Text('المنتدى'),
              IconButton(tooltip: 'قواعد المنتدى', icon: const Icon(CupertinoIcons.info_circle, size: 20), onPressed: () => showForumRules(context)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: (open ? kGreen : mutedOf(context)).withValues(alpha: .15), borderRadius: BorderRadius.circular(20)),
                child: Text(st['maint'] == true ? 'صيانة' : (open ? 'مفتوح' : 'مغلق'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: open ? kGreen : mutedOf(context))),
              ),
            ]),
            actions: [
              IconButton(
                  tooltip: 'بحث',
                  icon: Icon(_searching ? CupertinoIcons.xmark_circle : CupertinoIcons.search),
                  onPressed: () => setState(() {
                        _searching = !_searching;
                        if (!_searching) {
                          _q.clear();
                          _found = null;
                        }
                      })),
              IconButton(
                tooltip: 'إشعار المنتدى',
                icon: Icon(Forum.I.bell ? CupertinoIcons.bell_fill : CupertinoIcons.bell, color: Forum.I.bell ? toneOf(context) : null),
                onPressed: () async {
                  await Forum.I.setBell(!Forum.I.bell);
                  if (context.mounted) toast(context, Forum.I.bell ? 'يصلك إشعار حين يُكتب في المنتدى' : 'أُوقف إشعار المنتدى. يظهر لك عدد الرسائل الجديدة على زر المنتدى.');
                },
              ),
              IconButton(tooltip: 'من حجبتهم', icon: const Icon(CupertinoIcons.person_crop_circle_badge_xmark), onPressed: () => blockedSheet(context).then((_) => setState(() {}))),
              Builder(builder: (b) => IconButton(tooltip: 'المزيد', icon: const Icon(CupertinoIcons.line_horizontal_3), onPressed: () => _topMenu(b))),
              const SizedBox(width: 4),
            ],
          ),
          body: Column(children: [
            if (_searching)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: _q,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() => _found = null),
                    onSubmitted: (_) => _searchAll(),
                    decoration: const InputDecoration(prefixIcon: Icon(CupertinoIcons.search), hintText: 'كلمة من رسالة، أو اسم كاتبها'),
                  ),
                  Row(children: [
                    Expanded(child: Text(_found == null ? 'يبحث في الرسائل الظاهرة. وللمنتدى كله:' : 'نتائج من المنتدى كله (آخر ثلاثين يومًا)', style: TextStyle(color: mutedOf(context), fontSize: 12))),
                    TextButton(onPressed: _searchAll, child: const Text('ابحث في الكل')),
                  ]),
                ]),
              ),
            if (pin.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: BoxDecoration(color: kGold.withValues(alpha: .13), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Icon(CupertinoIcons.pin_fill, size: 16, color: toneOf(context)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(pin, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, height: 1.5, fontWeight: FontWeight.w600))),
                ]),
              ),
            Expanded(
              child: _loading
                  ? const Waiting()
                  : _failed
                      ? Waiting(failed: true, onRetry: _load)
                      : shown.isEmpty
                          ? Nothing(CupertinoIcons.chat_bubble_2, _q.text.isNotEmpty ? 'لا نتائج.' : 'لا رسائل بعد.\nكن أول من يكتب.')
                          : ListView.builder(
                              controller: _scroll,
                              reverse: true,
                              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                              itemCount: shown.length + (_older && _found == null ? 1 : 0),
                              itemBuilder: (_, i) {
                                if (i == shown.length) {
                                  return Center(child: TextButton.icon(onPressed: _more, icon: const Icon(CupertinoIcons.arrow_up_circle), label: const Text('اعرض الأقدم')));
                                }
                                final m = shown[shown.length - 1 - i];
                                return Builder(builder: (b) => FCard(m, onLong: () => _menu(b, m), onReply: () => setState(() => _reply = m), onWho: () => personSheet(context, m.uid, m.name, m.ph)));
                              },
                            ),
            ),
            _composer(open),
          ]),
        );
      },
    );
  }

  Widget _composer(bool open) {
    final why = _why;
    final bottom = MediaQuery.of(context).padding.bottom;
    if (why != null) {
      return InkWell(
        onTap: Account.I.signedIn ? null : () => ensureAccount(context, why: 'ادخل بحسابك لتكتب في المنتدى.').then((_) => Forum.I.refreshMe()),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(20, 14, 20, bottom + 14),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: mutedOf(context).withValues(alpha: .2)))),
          child: Text(why, textAlign: TextAlign.center, style: TextStyle(color: Account.I.signedIn ? mutedOf(context) : toneOf(context), fontWeight: FontWeight.w700, height: 1.6)),
        ),
      );
    }
    final left = (Forum.I.me['left'] as num?)?.toInt() ?? -1;
    return Container(
      padding: EdgeInsets.fromLTRB(10, 4, 10, bottom + 8),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: mutedOf(context).withValues(alpha: .2)))),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        InkWell(
          onTap: () => setState(() => _readyOpen = !_readyOpen),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(_readyOpen ? CupertinoIcons.chevron_down : CupertinoIcons.chevron_up, size: 14, color: mutedOf(context)),
              const SizedBox(width: 6),
              Text('ردود جاهزة', style: TextStyle(color: mutedOf(context), fontSize: 13)),
            ]),
          ),
        ),
        if (_readyOpen)
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final r in Forum.I.ready)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ActionChip(label: Text(r, style: const TextStyle(fontSize: 13)), onPressed: () => _send(r)),
                ),
              ActionChip(avatar: const Icon(CupertinoIcons.pencil, size: 16), label: const Text('تعديلها'), onPressed: () => readySheet(context)),
            ]),
          ),
        if (_reply != null)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            decoration: BoxDecoration(color: kGold.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Icon(CupertinoIcons.reply, size: 16, color: toneOf(context)),
              const SizedBox(width: 8),
              Expanded(child: Text('ردّ على ${_reply!.name}: ${_reply!.text.isEmpty ? (_reply!.voice > 0 ? 'رسالة صوتية' : 'صورة') : _reply!.text}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
              IconButton(icon: const Icon(CupertinoIcons.xmark, size: 16), onPressed: () => setState(() => _reply = null)),
            ]),
          ),
        if (_img != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(base64Decode(_img!), width: 64, height: 64, fit: BoxFit.cover)),
              const SizedBox(width: 8),
              Text('صورة مع رسالتك', style: TextStyle(color: mutedOf(context))),
              const Spacer(),
              IconButton(icon: const Icon(CupertinoIcons.xmark_circle_fill), onPressed: () => setState(() => _img = null)),
            ]),
          ),
        const SizedBox(height: 4),
        if (_recording)
          VoiceRecorder(onSend: _sendVoice, onCancel: () => setState(() => _recording = false))
        else
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          IconButton(tooltip: 'صورة', icon: Icon(CupertinoIcons.photo_on_rectangle, color: toneOf(context)), onPressed: _pick),
          IconButton(tooltip: 'رسالة صوتية', icon: Icon(CupertinoIcons.mic, color: toneOf(context)), onPressed: _voice),
          Expanded(
            child: TextField(
              controller: _text,
              minLines: 1,
              maxLines: 6,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: 'اكتب رسالتك',
                filled: true,
                fillColor: mutedOf(context).withValues(alpha: .1),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Account.I.isGeneral ? dailyLimit(context) : toast(context, left < 0 ? 'لا حدّ لرسائلك اليوم.' : 'بقي لك اليوم ${fig(left)} رسالة.'),
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: mutedOf(context).withValues(alpha: .35))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(CupertinoIcons.line_horizontal_3, size: 16, color: mutedOf(context)),
                const SizedBox(width: 4),
                Text(left < 0 ? '∞' : fig(left), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 48,
            height: 48,
            child: Material(
              color: toneOf(context),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _sending ? null : () => _send(),
                child: _sending
                    ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(CupertinoIcons.paperplane_fill, color: Colors.white, size: 22),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

/// One message as a card: the writer's picture and name with his rank, the message he answers,
/// the words, a picture, and the time with «ردّ».
class FCard extends StatelessWidget {
  final FMsg m;
  final VoidCallback onLong, onReply, onWho;
  final Widget? trailing;
  const FCard(this.m, {super.key, required this.onLong, required this.onReply, required this.onWho, this.trailing});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final tone = toneOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: dark ? const Color(0xFF1C1C1E) : const Color(0xFFF1ECE3),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onLongPress: () {
            HapticFeedback.mediumImpact();
            onLong();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                GestureDetector(onTap: onWho, child: FAvatar(m.name, m.ph, size: 36)),
                const SizedBox(width: 10),
                Flexible(
                  child: GestureDetector(onTap: onWho, child: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tone, fontWeight: FontWeight.w800, fontSize: 15.5))),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: kGoldDeep.withValues(alpha: .85), borderRadius: BorderRadius.circular(4)),
                  child: Text('${m.rank}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, height: 1.1)),
                ),
                if (m.badge.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: tone.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                    child: Text(m.badge, style: TextStyle(color: tone, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ],
                const Spacer(),
                if (trailing != null) trailing!,
              ]),
              if (m.rid > 0)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  decoration: BoxDecoration(
                    color: (dark ? Colors.white : Colors.black).withValues(alpha: .04),
                    border: BorderDirectional(start: BorderSide(color: tone, width: 3)),
                  ),
                  child: Text('${m.rname}: ${m.rtext}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: mutedOf(context), fontSize: 13.5, height: 1.6)),
                ),
              if (m.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(m.text, style: TextStyle(fontSize: 16.5, height: 1.8, color: inkOf(context))),
                ),
              if (m.voice > 0) VoiceView(m.voice, m.dur),
              if (m.img > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: GestureDetector(
                    onTap: () => showPicture(context, Forum.img(m.img)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 320),
                        child: Image.network(Forum.img(m.img), fit: BoxFit.cover, width: double.infinity, errorBuilder: (_, __, ___) => const SizedBox(height: 60, child: Icon(CupertinoIcons.photo))),
                      ),
                    ),
                  ),
                ),
              Row(children: [
                Text(fAgo(m.at), style: TextStyle(color: mutedOf(context), fontSize: 12)),
                if (m.flagged) ...[const SizedBox(width: 8), const Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 13, color: kRed)],
                const SizedBox(width: 14),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(10, 32), padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: onReply,
                  child: Text('ردّ', style: TextStyle(color: tone, fontWeight: FontWeight.w800)),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A picture over the whole screen; pinch to look closer.
void showPicture(BuildContext c, String url) {
  Navigator.of(c, rootNavigator: true).push(PageRouteBuilder(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (ctx, _, __) => Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Center(child: InteractiveViewer(maxScale: 5, child: Image.network(url))),
        PositionedDirectional(top: MediaQuery.of(ctx).padding.top + 8, start: 12, child: GlassCircle(CupertinoIcons.xmark, color: Colors.white, onTap: () => Navigator.of(ctx).pop())),
      ]),
    ),
  ));
}

/// Ready words he sends with one press: add, change and remove them.
Future<void> readySheet(BuildContext c, {void Function(String)? onPick}) async {
  await showModalBottomSheet(
    context: c,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final l = Forum.I.ready;
      return SafeArea(
        top: false,
        child: Sheet(
          margin: const EdgeInsets.all(10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('ردود جاهزة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (var i = 0; i < l.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l[i]),
                onTap: onPick == null
                    ? null
                    : () {
                        Navigator.of(ctx).pop();
                        onPick(l[i]);
                      },
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(CupertinoIcons.pencil),
                    onPressed: () async {
                      final t = await askText(ctx, 'تعديل الرد', initial: l[i], lines: 3);
                      if (t == null || t.trim().isEmpty) return;
                      final n = [...l];
                      n[i] = t.trim();
                      await Forum.I.setReady(n);
                      set(() {});
                    },
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.trash),
                    onPressed: () async {
                      final n = [...l]..removeAt(i);
                      await Forum.I.setReady(n);
                      set(() {});
                    },
                  ),
                ]),
              ),
            TextButton.icon(
              onPressed: () async {
                final t = await askText(ctx, 'ردّ جديد', lines: 3);
                if (t == null || t.trim().isEmpty) return;
                await Forum.I.setReady([...l, t.trim()]);
                set(() {});
              },
              icon: const Icon(CupertinoIcons.add),
              label: const Text('أضف ردًّا'),
            ),
          ]),
        ),
      );
    }),
  );
}

/// Those he chose not to see; lifting the block brings their messages back.
Future<void> blockedSheet(BuildContext c) async {
  await showModalBottomSheet(
    context: c,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final l = Store.I.blocked.toList();
      return SafeArea(
        top: false,
        child: Sheet(
          margin: const EdgeInsets.all(10),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('من حجبتهم', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('لا ترى رسائل من حجبته. ارفع الحجب لتعود رسائله.', style: TextStyle(color: mutedOf(ctx), fontSize: 13.5)),
            const SizedBox(height: 10),
            if (l.isEmpty)
              Padding(padding: const EdgeInsets.all(24), child: Text('لم تحجب أحدًا.', textAlign: TextAlign.center, style: TextStyle(color: mutedOf(ctx))))
            else
              for (final u in l)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: NameCircle(Forum.I.nameOf(u), size: 34),
                  title: Text(Forum.I.nameOf(u)),
                  trailing: TextButton(
                    onPressed: () {
                      Store.I.block(u, false);
                      set(() {});
                    },
                    child: const Text('ارفع الحجب'),
                  ),
                ),
          ]),
        ),
      );
    }),
  );
}

/// A supervisor sets how many messages each member writes a day.
Future<void> dailyLimit(BuildContext c, {String? uid, String? name}) async {
  var n = uid == null ? ((Forum.I.state['daily'] as num?)?.toInt() ?? 50) : 10;
  final v = await showDialog<int>(
    context: c,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(uid == null ? 'كم رسالة يرسل كل عضو في اليوم؟' : 'حدّ ${name ?? ''} اليومي'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton.outlined(onPressed: () => set(() => n++), icon: const Icon(CupertinoIcons.add)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Text(fig(n), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800))),
            IconButton.outlined(onPressed: () => set(() => n = n > 0 ? n - 1 : 0), icon: const Icon(CupertinoIcons.minus)),
          ]),
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: [for (final k in [3, 5, 10, 20, 50]) OutlinedButton(onPressed: () => set(() => n = k), child: Text(fig(k)))]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(uid == null ? 0 : -1), child: Text(uid == null ? 'بلا حدّ' : 'كالجميع')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(n), child: const Text('حفظ')),
        ],
      ),
    ),
  );
  if (v == null) return;
  final j = uid == null
      ? await Forum.I.call('mod/cfg', {
          'set': {'daily': '$v'}
        })
      : await Forum.I.call('mod/user', {'uid': uid, 'do': 'dlim', 'n': v});
  if (c.mounted) toast(c, j['error'] != null ? '${j['error']}' : 'حُفظ', bad: j['error'] != null);
  Forum.I.refreshMe();
}

/// What a supervisor does about a member: warn, stop for a while, ban, mark, watch, his daily limit.
Future<void> modUser(BuildContext c, String uid, String name) async {
  final v = await showModalBottomSheet<String>(
    context: c,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      top: false,
      child: Sheet(
        margin: const EdgeInsets.all(10),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          for (final (k, t, i) in [
            ('warn', 'نبّهه', CupertinoIcons.exclamationmark_bubble),
            ('freeze24', 'أوقفه عن الكتابة يومًا', CupertinoIcons.timer),
            ('freeze168', 'أوقفه أسبوعًا', CupertinoIcons.calendar),
            ('unfreeze', 'ارفع الإيقاف', CupertinoIcons.play_circle),
            ('ban', 'احظره من الكتابة', CupertinoIcons.nosign),
            ('unban', 'ارفع الحظر', CupertinoIcons.checkmark_circle),
            ('tag', 'علّمه «مخالف»', CupertinoIcons.tag),
            ('untag', 'أزل علامة «مخالف»', CupertinoIcons.tag_circle),
            ('watch', 'تحت المراقبة: رسائله بانتظار موافقتك', CupertinoIcons.eye),
            ('unwatch', 'ارفع المراقبة', CupertinoIcons.eye_slash),
            ('dlim', 'حدّه اليومي', CupertinoIcons.number),
            if (Account.I.isGeneral) ('wipe', 'احذف كل رسائله', CupertinoIcons.trash),
          ])
            ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: Icon(i, color: k == 'ban' || k == 'wipe' ? kRed : null), title: Text(t), onTap: () => Navigator.of(ctx).pop(k)),
        ]),
      ),
    ),
  );
  if (v == null || !c.mounted) return;
  if (v == 'dlim') return dailyLimit(c, uid: uid, name: name);
  String why = '';
  if (['warn', 'freeze24', 'freeze168', 'ban', 'tag', 'wipe'].contains(v)) {
    final w = await askText(c, 'السبب (يُحفظ في السجلّ)', hint: 'مثل: سبّ، رابط خارجي');
    if (w == null || !c.mounted) return;
    why = w;
  }
  final j = await Forum.I.call('mod/user', {'uid': uid, 'do': v.startsWith('freeze') ? 'freeze' : v, if (v.startsWith('freeze')) 'hours': int.parse(v.substring(6)), 'why': why});
  if (c.mounted) toast(c, j['error'] != null ? '${j['error']}' : 'تمّ', bad: j['error'] != null);
}

/// A member's small card: his picture, name, since when, how much he wrote.
Future<void> personSheet(BuildContext c, String uid, String name, int photo) async {
  final j = await Forum.I.get('who?uid=${Uri.encodeQueryComponent(uid)}');
  if (!c.mounted) return;
  final since = (j['since'] as num?)?.toInt() ?? 0;
  final total = (j['total'] as num?)?.toInt() ?? 0;
  final role = '${j['role'] ?? ''}';
  final bio = '${j['bio'] ?? ''}';
  await showModalBottomSheet(
    context: c,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => SafeArea(
      top: false,
      child: Sheet(
        margin: const EdgeInsets.all(10),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FAvatar(name, (j['photo'] as num?)?.toInt() ?? photo, size: 84),
          const SizedBox(height: 10),
          Text('${j['name'] ?? ''}'.isEmpty ? name : '${j['name']}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          if (role.isNotEmpty) Text(role == 'dev' ? 'المطوّر' : (role == 'gen' ? 'مشرف عام' : 'مشرف'), style: TextStyle(color: toneOf(ctx), fontWeight: FontWeight.w700)),
          if (bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(bio, textAlign: TextAlign.center, style: TextStyle(color: mutedOf(ctx), height: 1.6))),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            _fig(ctx, fig(total), 'رسالة'),
            _fig(ctx, since == 0 ? '—' : '${DateTime.fromMillisecondsSinceEpoch(since).year}/${DateTime.fromMillisecondsSinceEpoch(since).month}', 'عضو منذ'),
            _fig(ctx, '${FMsg({'id': 0, 'lv': total}).rank}', 'الرتبة'),
          ]),
          const SizedBox(height: 14),
          if (Account.I.isStaff && uid != Account.I.uid)
            SoftButton(
                label: 'إجراء على العضو',
                icon: CupertinoIcons.shield_lefthalf_fill,
                soft: true,
                height: 46,
                onTap: () {
                  Navigator.of(ctx).pop();
                  modUser(c, uid, name);
                })
          else if (uid != Account.I.uid)
            SoftButton(
                label: Store.I.blocked.contains(uid) ? 'ارفع الحجب' : 'احجبه',
                icon: CupertinoIcons.eye_slash,
                soft: true,
                height: 46,
                onTap: () {
                  final on = !Store.I.blocked.contains(uid);
                  Store.I.block(uid, on);
                  if (on) Forum.I.blockName(uid, name);
                  Navigator.of(ctx).pop();
                }),
        ]),
      ),
    ),
  );
}

Widget _fig(BuildContext c, String v, String l) => Column(children: [
      Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      Text(l, style: TextStyle(color: mutedOf(c), fontSize: 12.5)),
    ]);

// ═══════════ links, pictures, saved ═══════════

class ForumMediaPage extends StatefulWidget {
  final List<FMsg> msgs;
  const ForumMediaPage({super.key, required this.msgs});
  @override
  State<ForumMediaPage> createState() => _ForumMediaPageState();
}

class _ForumMediaPageState extends State<ForumMediaPage> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    final links = [for (final m in widget.msgs) for (final l in m.links) (m, l)];
    final pics = widget.msgs.where((m) => m.img > 0).toList();
    final saved = [for (final v in Forum.I.saved.values) FMsg(v)]..sort((a, b) => b.id.compareTo(a.id));
    Widget body;
    if (_tab == 0) {
      body = links.isEmpty
          ? const Nothing(CupertinoIcons.link, 'لا روابط في هذه المحادثة.')
          : ListView(padding: const EdgeInsets.all(16), children: [
              for (final (m, l) in links)
                ListTile(leading: const Icon(CupertinoIcons.link), title: Text(l, textDirection: TextDirection.ltr, maxLines: 2), subtitle: Text('${m.name} · ${fAgo(m.at)}'), onTap: () => openLink(context, l.startsWith('http') ? l : 'https://$l')),
            ]);
    } else if (_tab == 1) {
      body = pics.isEmpty
          ? const Nothing(CupertinoIcons.photo, 'لا صور في هذه المحادثة.')
          : GridView.count(crossAxisCount: 3, padding: const EdgeInsets.all(12), mainAxisSpacing: 6, crossAxisSpacing: 6, children: [
              for (final m in pics) GestureDetector(onTap: () => showPicture(context, Forum.img(m.img)), child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(Forum.img(m.img), fit: BoxFit.cover))),
            ]);
    } else {
      body = saved.isEmpty
          ? const Nothing(CupertinoIcons.bookmark, 'لم تحفظ رسالة بعد.\nاضغط مطوّلًا على رسالة ثم «احفظها عندي».')
          : ListView(padding: const EdgeInsets.all(14), children: [
              for (final m in saved)
                FCard(m, onLong: () async {
                  await Forum.I.toggleSave(m);
                  setState(() {});
                }, onReply: () {}, onWho: () => personSheet(context, m.uid, m.name, m.ph)),
            ]);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('المنتدى')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: LensTabs(items: ['الروابط', 'الصور', 'المحفوظات (${saved.length})'], selected: _tab, onChanged: (i) => setState(() => _tab = i))),
        Expanded(child: body),
      ]),
    );
  }
}

// ═══════════ supervision ═══════════

class ForumModPage extends StatefulWidget {
  const ForumModPage({super.key});
  @override
  State<ForumModPage> createState() => _ForumModPageState();
}

class _ForumModPageState extends State<ForumModPage> {
  Map<String, dynamic>? c;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await Forum.I.call('mod/counts');
    if (!mounted) return;
    if (j['state'] != null) Forum.I.state = Map<String, dynamic>.from(j['state'] as Map);
    setState(() => c = j);
  }

  Future<void> _set(Map<String, dynamic> s) async {
    final j = await Forum.I.call('mod/cfg', {'set': s});
    if (!mounted) return;
    if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
    Forum.I.state = Map<String, dynamic>.from(j['state'] as Map);
    _load();
  }

  int _n(String k) => (c?[k] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final st = Forum.I.state;
    final gen = Account.I.isGeneral;
    String sub(int n, String none) => n == 0 ? none : '${fig(n)} الآن';
    return Scaffold(
      appBar: AppBar(title: const Text('إشراف المنتدى')),
      body: c == null
          ? const Waiting()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 24), children: [
                GroupCard(title: 'المراجعة', children: [
                  GroupTile(icon: CupertinoIcons.hourglass, title: 'بانتظار الموافقة', subtitle: sub(_n('pending'), 'رسائل من وُضعوا تحت المراقبة'), onTap: () => _open('pending', 'بانتظار الموافقة')),
                  GroupTile(icon: CupertinoIcons.question_circle, title: 'مشكوك فيها', subtitle: sub(_n('flagged'), 'أُرسلت، وفيها رقم طويل أو رابط أو كلمة من القائمة'), onTap: () => _open('flagged', 'مشكوك فيها')),
                  GroupTile(icon: CupertinoIcons.flag, color: kRed, title: 'البلاغات', subtitle: sub(_n('reports'), 'ما أبلغ عنه الأعضاء'), onTap: () => _open('reports', 'البلاغات')),
                  GroupTile(icon: CupertinoIcons.doc_plaintext, title: 'سجلّ التنبيهات والحظر', subtitle: 'من نُبّه أو أُوقف أو حُظر، ومن فعل ذلك، ولماذا', onTap: () => _open('log', 'سجلّ التنبيهات والحظر')),
                  GroupTile(icon: CupertinoIcons.tag, title: 'المعلَّمون «مخالف» والموقوفون', subtitle: sub(_n('tagged') + _n('banned'), 'لا أحد'), onTap: () => _open('tagged', 'المعلَّمون والموقوفون')),
                  GroupTile(icon: CupertinoIcons.person_crop_square, title: 'صور الأعضاء', subtitle: sub(_n('photos'), 'لا صور تنتظر'), onTap: () => _open('photos', 'صور الأعضاء')),
                  GroupTile(icon: CupertinoIcons.person_3, title: 'الأعضاء', subtitle: 'من كتب في المنتدى، الأكثر كتابة أولًا', onTap: () => _open('members', 'الأعضاء')),
                ]),
                GroupCard(title: 'المحتوى', children: [
                  GroupTile(
                      icon: CupertinoIcons.pin,
                      title: 'الرسالة المثبّتة',
                      subtitle: '${st['pin'] ?? ''}'.isEmpty ? 'لا شيء' : '${st['pin']}',
                      onTap: () async {
                        final t = await askText(context, 'الرسالة المثبّتة', initial: '${st['pin'] ?? ''}', hint: 'اتركها فارغة لإزالتها', lines: 4);
                        if (t != null) _set({'pin': t.trim()});
                      }),
                  GroupTile(
                      icon: CupertinoIcons.doc_text,
                      title: 'قواعد المنتدى',
                      subtitle: '${st['rules'] ?? ''}'.isEmpty ? 'القواعد الأربع عشرة المعتادة' : 'قواعدك المعدّلة',
                      onTap: () async {
                        final t = await askText(context, 'قواعد المنتدى', initial: forumRulesText(), lines: 12);
                        if (t != null) _set({'rules': t.trim()});
                      }),
                  GroupTile(
                      icon: CupertinoIcons.textformat_abc,
                      title: 'كلمات تُعرض في «مشكوك فيها»',
                      subtitle: '${st['words'] ?? ''}'.trim().isEmpty ? 'لا كلمات' : '${st['words']}'.replaceAll('\n', '، '),
                      onTap: () async {
                        final t = await askText(context, 'كلمات المراجعة', initial: '${st['words'] ?? ''}', hint: 'كلمة في كل سطر', lines: 6);
                        if (t != null) _set({'words': t.trim()});
                      }),
                ]),
                GroupCard(title: gen ? 'التحكم' : 'التحكم (للمطوّر والمشرف العام)', children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('من يستطيع الإرسال', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                      for (final (k, t) in [('all', 'الجميع'), ('staff', 'المشرفون فقط'), ('dev', 'المشرفون وحدهم يقرؤون ويكتبون (مغلق للأعضاء)')])
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: k,
                          groupValue: '${st['who'] ?? 'all'}',
                          title: Text(t),
                          onChanged: gen ? (v) => _set({'who': v}) : null,
                        ),
                    ]),
                  ),
                  _sw('يُغلق الإرسال تلقائيًا بعد ٢٤ ساعة', 'إن نسيته مفتوحًا رجع مغلقًا حتى تفتحه', st['auto'] == true, gen ? (v) => _set({'auto': v ? '1' : '0'}) : null),
                  _sw('إخفاء المنتدى عن الجميع', 'لا يراه إلا أنت والمشرفون', st['hide'] == true, gen ? (v) => _set({'hide': v ? '1' : '0'}) : null),
                  _sw('العضو الجديد يقرأ فقط في أيامه الأولى', 'يقلّ به المزعجون: من دخل المنتدى حديثًا يقرأ ولا يكتب حتى تمضي ${fig(((st['newbie'] as num?)?.toInt() ?? 0) == 0 ? 1 : (st['newbie'] as num).toInt())} يوم. اضغط هنا لتغيير العدد.',
                      ((st['newbie'] as num?)?.toInt() ?? 0) > 0, gen ? (v) => _set({'newbie': v ? '1' : '0'}) : null, onTap: gen ? _newbie : null),
                  _sw('ساعات «للقراءة فقط»', '${st['quiet'] ?? ''}'.isEmpty ? 'تُقفل الكتابة كل يوم في ساعات تختارها (بساعة جوال العضو)، ويبقى المنتدى مفتوحًا للقراءة. المشرفون يكتبون دائمًا.' : 'من ${'${st['quiet']}'.split('-').first}:00 إلى ${'${st['quiet']}'.split('-').last}:00. اضغط هنا لتغييرها.',
                      '${st['quiet'] ?? ''}'.isNotEmpty, gen ? (v) => v ? _quiet() : _set({'quiet': ''}) : null, onTap: gen ? _quiet : null),
                  _sw('وضع الصيانة', 'يقفل الكتابة في المنتدى مؤقتًا، ويرى الأعضاء رسالتك بدلها. أطفئه لتعود الكتابة.', st['maint'] == true, gen
                      ? (v) async {
                          if (v) {
                            final t = await askText(context, 'رسالة الصيانة', initial: '${st['maintMsg'] ?? ''}', hint: 'نرتّب بعض الأشياء، ونعود قريبًا إن شاء الله.');
                            if (t == null) return;
                            _set({'maint': '1', 'maintMsg': t.trim()});
                          } else {
                            _set({'maint': '0'});
                          }
                        }
                      : null),
                ]),
                GroupCard(title: 'الفاصل بين رسالتين للعضو', children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Pills<int>(
                      values: const [0, 30, 60, 120, 300, 600],
                      selected: (st['gap'] as num?)?.toInt() ?? 30,
                      label: (v) => v == 0 ? 'بلا فاصل' : (v < 60 ? '$v ثانية' : (v == 60 ? 'دقيقة' : (v == 120 ? 'دقيقتان' : '${v ~/ 60} دقائق'))),
                      onChanged: (v) => gen ? _set({'gap': '$v'}) : toast(context, 'هذا للمطوّر والمشرف العام.'),
                    ),
                  ),
                ]),
                GroupCard(title: 'الحدّ اليومي لكل عضو', children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                    child: Text('ولعضو بعينه: اضغط مطوّلًا على رسالته ثم «إجراء على صاحبها» ← «حدّه اليومي».', style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Pills<int>(
                      values: const [0, 3, 5, 10, 20, 50],
                      selected: (st['daily'] as num?)?.toInt() ?? 50,
                      label: (v) => v == 0 ? 'بلا حدّ' : '${fig(v)} رسالة',
                      onChanged: (v) => gen ? _set({'daily': '$v'}) : toast(context, 'هذا للمطوّر والمشرف العام.'),
                    ),
                  ),
                ]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 4, 28, 0),
                  child: Text('مشرفو المنتدى هم مشرفو التطبيق؛ تضيفهم من «خانة المطوّر» ← «المشرفون».', style: TextStyle(color: mutedOf(context), fontSize: 12.5)),
                ),
              ]),
            ),
    );
  }

  Widget _sw(String t, String s, bool v, ValueChanged<bool>? on, {VoidCallback? onTap}) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(s, style: const TextStyle(height: 1.5)),
        onTap: onTap,
        trailing: CupertinoSwitch(value: v, activeTrackColor: toneOf(context), onChanged: on),
      );

  Future<void> _newbie() async {
    final t = await askText(context, 'كم يومًا يقرأ العضو الجديد فقط؟', initial: '${Forum.I.state['newbie'] ?? 1}', type: TextInputType.number);
    final n = int.tryParse(t?.trim() ?? '');
    if (n != null) _set({'newbie': '$n'});
  }

  Future<void> _quiet() async {
    final t = await askText(context, 'ساعات «للقراءة فقط»', initial: '${Forum.I.state['quiet'] ?? ''}'.isEmpty ? '0-6' : '${Forum.I.state['quiet']}', hint: 'من-إلى بساعة ٢٤، مثل 0-6');
    final m = RegExp(r'^\s*(\d{1,2})\s*-\s*(\d{1,2})\s*$').firstMatch(t ?? '');
    if (m == null) return;
    _set({'quiet': '${int.parse(m.group(1)!) % 24}-${int.parse(m.group(2)!) % 24}'});
  }

  void _open(String kind, String title) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ModList(kind: kind, title: title))).then((_) => _load());
}

class _ModList extends StatefulWidget {
  final String kind, title;
  const _ModList({required this.kind, required this.title});
  @override
  State<_ModList> createState() => _ModListState();
}

class _ModListState extends State<_ModList> {
  List<Map>? list;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final j = await Forum.I.call('mod/list', {'kind': widget.kind});
    if (mounted) setState(() => list = [for (final m in (j['list'] as List? ?? const [])) m as Map]);
  }

  Future<void> _msg(Map m, String d) async {
    await Forum.I.call('mod/msg', {'id': m['id'], 'do': d, if (widget.kind == 'reports') 'rep': true});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: list == null
          ? const Waiting()
          : list!.isEmpty
              ? const Nothing(CupertinoIcons.checkmark_seal, 'لا شيء هنا.')
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: EdgeInsets.fromLTRB(14, 8, 14, barRoom(context) + 20), children: [
                    for (final m in list!) _row(k, m),
                  ]),
                ),
    );
  }

  Widget _row(String k, Map m) {
    if (k == 'pending' || k == 'flagged' || k == 'reports') {
      final f = FMsg(m);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (k == 'reports') Text('بلّغ ${m['rby']}: ${m['rwhy']}', style: const TextStyle(color: kRed, fontWeight: FontWeight.w700, fontSize: 13)),
        FCard(f, onLong: () => modUser(context, f.uid, f.name), onReply: () {}, onWho: () => personSheet(context, f.uid, f.name, f.ph)),
        Row(children: [
          if (k == 'pending') Expanded(child: SoftButton(label: 'اقبلها', icon: CupertinoIcons.checkmark, color: kGreen, height: 42, onTap: () => _msg(m, 'approve'))),
          if (k != 'pending') Expanded(child: SoftButton(label: k == 'reports' ? 'لا مخالفة' : 'سليمة', icon: CupertinoIcons.checkmark, soft: true, height: 42, onTap: () => _msg(m, 'ok'))),
          const SizedBox(width: 8),
          Expanded(child: SoftButton(label: k == 'pending' ? 'ارفضها' : 'احذفها', icon: CupertinoIcons.trash, color: kRed, height: 42, onTap: () => _msg(m, k == 'pending' ? 'reject' : 'del'))),
          const SizedBox(width: 8),
          GlassCircle(CupertinoIcons.shield_lefthalf_fill, size: 42, tip: 'إجراء على صاحبها', onTap: () => modUser(context, f.uid, f.name).then((_) => _load())),
        ]),
        const SizedBox(height: 18),
      ]);
    }
    if (k == 'log') {
      return ListTile(
        leading: const Icon(CupertinoIcons.doc_plaintext),
        title: Text('${m['kind']}: ${m['name']}'),
        subtitle: Text('${'${m['why']}'.isEmpty ? '' : 'السبب: ${m['why']}\n'}فعله ${m['byn']} · ${fAgo((m['at'] as num).toInt())}'),
      );
    }
    if (k == 'photos') {
      final id = (m['photo_new'] as num).toInt();
      return ListTile(
        leading: GestureDetector(onTap: () => showPicture(context, Forum.img(id)), child: ClipOval(child: Image.network(Forum.img(id), width: 54, height: 54, fit: BoxFit.cover))),
        title: Text('${m['name']}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(icon: const Icon(CupertinoIcons.checkmark_circle_fill, color: kGreen), onPressed: () => Forum.I.call('mod/user', {'uid': m['uid'], 'do': 'photo_ok'}).then((_) => _load())),
          IconButton(icon: const Icon(CupertinoIcons.xmark_circle_fill, color: kRed), onPressed: () => Forum.I.call('mod/user', {'uid': m['uid'], 'do': 'photo_no'}).then((_) => _load())),
        ]),
      );
    }
    final marks = [
      if (m['banned'] == 1) 'محظور',
      if (((m['frozen'] as num?) ?? 0) > DateTime.now().millisecondsSinceEpoch) 'موقوف',
      if (m['tag'] == 1) 'مخالف',
      if (m['watch'] == 1) 'تحت المراقبة',
      if (((m['warns'] as num?) ?? 0) > 0) 'نُبّه ${m['warns']}',
    ];
    return ListTile(
      leading: NameCircle('${m['name']}', size: 38),
      title: Text('${m['name']}'),
      subtitle: Text(['${fig((m['total'] as num?)?.toInt() ?? 0)} رسالة', ...marks].join(' · ')),
      onTap: () => modUser(context, '${m['uid']}', '${m['name']}').then((_) => _load()),
    );
  }
}
