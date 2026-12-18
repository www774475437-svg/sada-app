import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account.dart';
import '../services/notice.dart';
import '../services/store.dart';
import 'kit.dart';
import 'parts.dart';
import 'sign_in.dart';

String _when(dynamic ts) {
  if (ts is! Timestamp) return '';
  final d = ts.toDate(), now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final time = '$h:${two(d.minute)} ${d.hour < 12 ? 'ص' : 'م'}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) return time;
  return '${d.day}/${d.month} $time';
}

/// The messages tab: writing to the administration, the forum, and for supervisors the followers' letters.
class MessagesTab extends StatelessWidget {
  final ScrollController controller;
  const MessagesTab({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: Listenable.merge([Account.I, Notice.I]),
      builder: (context, _) {
        final a = Account.I;
        return ListView(
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: EdgeInsets.only(top: top, bottom: barRoom(context)),
          children: [
            const PageHead(title: 'الرسائل'),
            const SizedBox(height: 4),
            _Door(
              icon: CupertinoIcons.envelope_fill,
              tone: const Color(0xFF007AFF),
              title: 'مراسلة الإدارة',
              words: 'اكتب سؤالك أو ملاحظتك، ويردّ عليك المشرفون هنا.',
              preview: a.complete ? a.db.collection('threads').doc(a.uid).snapshots() : null,
              unreadKey: 'uu',
              onTap: () async {
                if (!await ensureAccount(context, why: 'سجّل الدخول لتكتب إلى الإدارة ويصلك ردّها.')) return;
                if (context.mounted) pushOver(context, ChatPage(uid: Account.I.uid, title: 'مراسلة الإدارة', asStaff: false));
              },
            ),
            const SizedBox(height: 12),
            if (Notice.I.forumOpen || a.isStaff)
              _Door(
                icon: CupertinoIcons.chat_bubble_2_fill,
                tone: const Color(0xFF34C759),
                title: 'المنتدى',
                words: Notice.I.forumOpen ? 'مجلس المتابعين: فوائد وأسئلة ونقاش بأدب.' : 'المنتدى مغلق الآن للمتابعين.',
                onTap: () => pushOver(context, const ForumPage()),
              ),
            if (a.isStaff) ...[
              const SizedBox(height: 12),
              _Door(
                icon: CupertinoIcons.tray_full_fill,
                tone: const Color(0xFFFF9500),
                title: 'رسائل المتابعين',
                words: 'ما كتبه المتابعون إلى الإدارة، والردّ عليهم.',
                onTap: () => push(context, const InboxPage()),
              ),
            ],
            if (Notice.I.text.isNotEmpty) ...[
              const SectionHead('إعلان المؤسسة'),
              Sheet(child: Text(Notice.I.text, style: const TextStyle(fontSize: 15, height: 1.8, fontWeight: FontWeight.w500))),
            ],
          ],
        );
      },
    );
  }
}

class _Door extends StatelessWidget {
  final IconData icon;
  final Color tone;
  final String title, words;
  final Stream<DocumentSnapshot<Map<String, dynamic>>>? preview;
  final String unreadKey;
  final VoidCallback onTap;
  const _Door({required this.icon, required this.tone, required this.title, required this.words, required this.onTap, this.preview, this.unreadKey = ''});
  @override
  Widget build(BuildContext context) {
    Widget body(String sub, bool unread) => Sheet(
          onTap: onTap,
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            IconSquare(icon, color: tone, size: 50),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.4)),
                const SizedBox(height: 3),
                Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.2, height: 1.6, color: mutedOf(context), fontWeight: unread ? FontWeight.w700 : FontWeight.w500)),
              ]),
            ),
            if (unread) Container(width: 11, height: 11, margin: const EdgeInsets.symmetric(horizontal: 6), decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
            Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context)),
          ]),
        );
    if (preview == null) return body(words, false);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: preview,
      builder: (_, snap) {
        final m = snap.data?.data();
        final last = '${m?['last'] ?? ''}';
        return body(last.isEmpty ? words : last, m?[unreadKey] == true);
      },
    );
  }
}

/// A letter-by-letter page between one follower and the administration.
class ChatPage extends StatefulWidget {
  final String uid, title;
  final bool asStaff;
  const ChatPage({super.key, required this.uid, required this.title, required this.asStaff});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _text = TextEditingController();
  bool _sending = false;
  DocumentReference<Map<String, dynamic>> get _thread => Account.I.db.collection('threads').doc(widget.uid);

  @override
  void initState() {
    super.initState();
    _seen();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _seen() {
    _thread.update({widget.asStaff ? 'su' : 'uu': false}).then((_) {}, onError: (_) {});
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    if (t.length > 2000) {
      toast(context, 'الرسالة طويلة. اختصرها.', bad: true);
      return;
    }
    setState(() => _sending = true);
    final a = Account.I;
    try {
      final b = a.db.batch();
      b.set(_thread.collection('msgs').doc(), {'t': t, 'by': widget.asStaff ? 's' : 'u', 'n': a.name, 'uid': a.uid, 'at': FieldValue.serverTimestamp()});
      if (widget.asStaff) {
        b.set(_thread, {'last': t.length > 120 ? t.substring(0, 120) : t, 'at': FieldValue.serverTimestamp(), 'uu': true, 'su': false}, SetOptions(merge: true));
      } else {
        b.set(_thread, {'name': a.name, 'last': t.length > 120 ? t.substring(0, 120) : t, 'at': FieldValue.serverTimestamp(), 'su': true, 'uu': false},
            SetOptions(merge: true));
      }
      await b.commit();
      _text.clear();
    } catch (_) {
      if (mounted) toast(context, 'تعذّر الإرسال. تأكد من اتصال الشبكة.', bad: true);
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _thread.collection('msgs').orderBy('at', descending: true).limit(200).snapshots(),
              builder: (context, snap) {
                if (snap.hasError) return const Waiting(failed: true);
                if (!snap.hasData) return const Waiting();
                final docs = snap.data!.docs;
                if (docs.isNotEmpty) _seen();
                if (docs.isEmpty) {
                  return Nothing(CupertinoIcons.envelope_open, widget.asStaff ? 'لا رسائل بعد.' : 'اكتب رسالتك في الأسفل.\nيصلك الردّ هنا حين يكتبه المشرف.');
                }
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final m = docs[i].data();
                    final staff = m['by'] == 's';
                    final mine = widget.asStaff ? staff : !staff;
                    return Bubble(
                      text: '${m['t'] ?? ''}',
                      mine: mine,
                      name: mine ? '' : (staff ? 'الإدارة' : '${m['n'] ?? ''}'),
                      when: _when(m['at']),
                    );
                  },
                );
              },
            ),
          ),
          Composer(controller: _text, sending: _sending, onSend: _send, hint: widget.asStaff ? 'اكتب الردّ' : 'اكتب رسالتك'),
        ]),
      );
}

class Bubble extends StatelessWidget {
  final String text, name, when;
  final bool mine;
  final String badge;
  final VoidCallback? onLongPress;
  const Bubble({super.key, required this.text, required this.mine, this.name = '', this.when = '', this.badge = '', this.onLongPress});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final bg = mine ? (dark ? const Color(0xFF6B4A1E) : const Color(0xFF8A5E24)) : (dark ? const Color(0xFF1C1C1E) : Colors.white);
    final ink = mine ? Colors.white : inkOf(context);
    return Align(
      alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(20),
              topEnd: const Radius.circular(20),
              bottomStart: Radius.circular(mine ? 6 : 20),
              bottomEnd: Radius.circular(mine ? 20 : 6),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            if (name.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: mine ? Colors.white70 : toneOf(context)))),
                  if (badge.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: toneOf(context).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                      child: Text(badge, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: toneOf(context))),
                    ),
                  ],
                ]),
              ),
            SelectableText(text, style: TextStyle(fontSize: 15.2, height: 1.65, color: ink, fontWeight: FontWeight.w500)),
            if (when.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(when, style: TextStyle(fontSize: 10.8, color: mine ? Colors.white60 : mutedOf(context))),
              ),
          ]),
        ),
      ),
    );
  }
}

/// The writing bar at the bottom of a conversation.
class Composer extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;
  final String hint;
  const Composer({super.key, required this.controller, required this.sending, required this.onSend, required this.hint});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      padding: EdgeInsets.fromLTRB(12, 8, 12, MediaQuery.of(context).padding.bottom + 10),
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(color: dark ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(24)),
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(fontSize: 15.5, height: 1.5),
              decoration: InputDecoration(
                hintText: hint,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Pulse(
          low: 0.9,
          child: GestureDetector(
            onTap: sending
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    onSend();
                  },
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(shape: BoxShape.circle, color: dark ? const Color(0xFFF2F2F2) : const Color(0xFF1F1B14)),
              child: sending
                  ? Padding(padding: const EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2.2, color: dark ? Colors.black : Colors.white))
                  : Icon(CupertinoIcons.arrow_up, color: dark ? Colors.black : Colors.white, size: 22),
            ),
          ),
        ),
      ]),
    );
  }
}

/// The supervisors' box: the followers who wrote, newest first.
class InboxPage extends StatelessWidget {
  const InboxPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('رسائل المتابعين')),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: Account.I.db.collection('threads').orderBy('at', descending: true).limit(150).snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return const Waiting(failed: true, words: 'تعذّر فتح الرسائل.');
            if (!snap.hasData) return const Waiting();
            final docs = snap.data!.docs;
            if (docs.isEmpty) return const Nothing(CupertinoIcons.tray, 'لم يكتب أحد إلى الإدارة بعد.');
            return ListView(padding: const EdgeInsets.only(top: 8, bottom: 30), children: [
              RowsCard(children: [
                for (final d in docs)
                  InkWell(
                    onTap: () => pushOver(context, ChatPage(uid: d.id, title: '${d.data()['name'] ?? 'متابع'}', asStaff: true)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(children: [
                        NameCircle('${d.data()['name'] ?? ''}', size: 48),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text('${d.data()['name'] ?? 'متابع'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                              Text(_when(d.data()['at']), style: TextStyle(fontSize: 11.5, color: mutedOf(context))),
                            ]),
                            const SizedBox(height: 3),
                            Text('${d.data()['last'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: mutedOf(context), fontWeight: d.data()['su'] == true ? FontWeight.w800 : FontWeight.w500)),
                          ]),
                        ),
                        if (d.data()['su'] == true) Container(width: 11, height: 11, margin: const EdgeInsetsDirectional.only(start: 8), decoration: const BoxDecoration(color: kRed, shape: BoxShape.circle)),
                      ]),
                    ),
                  ),
              ]),
            ]);
          },
        ),
      );
}

const kForumRules = 'المنتدى مجلس علم وأدب. بمشاركتك توافق على:\n'
    '• ألا تكتب سبًّا ولا تجريحًا ولا كلامًا فاحشًا ولا ما يسيء إلى أحد.\n'
    '• ألا تنشر روابط ولا إعلانات ولا أرقام هواتف.\n'
    '• أن ما يخالف ذلك يحذفه المشرفون، ويُمنع صاحبه من الكتابة.\n'
    'ومن رأى مشاركة مخالفة فليضغط عليها مطوّلًا ثم «إبلاغ»، وله أن يحجب كاتبها. يراجع المشرفون البلاغات خلال 24 ساعة.';

/// The forum: one page where the followers write, each with his name. A supervisor may remove a post;
/// anyone may report one.
class ForumPage extends StatefulWidget {
  const ForumPage({super.key});
  @override
  State<ForumPage> createState() => _ForumPageState();
}

class _ForumPageState extends State<ForumPage> {
  final _text = TextEditingController();
  bool _sending = false;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    if (!await ensureAccount(context, why: 'سجّل الدخول لتكتب في المنتدى باسمك.')) return;
    if (!mounted) return;
    if (!Store.I.forumOk) {
      if (!await confirm(context, 'آداب المنتدى', kForumRules, yes: 'أوافق')) return;
      Store.I.agreeForum();
      if (!mounted) return;
    }
    if (t.length > 1500) {
      toast(context, 'المشاركة طويلة. اختصرها.', bad: true);
      return;
    }
    if (DateTime.now().difference(_last).inSeconds < 8) {
      toast(context, 'انتظر قليلًا قبل المشاركة التالية.', bad: true);
      return;
    }
    setState(() => _sending = true);
    final a = Account.I;
    try {
      await a.db.collection('forum').add({'t': t, 'uid': a.uid, 'n': a.name, 'r': a.isDev ? 'dev' : a.role, 'at': FieldValue.serverTimestamp()});
      _last = DateTime.now();
      _text.clear();
    } catch (_) {
      if (mounted) toast(context, 'تعذّر الإرسال. تأكد من اتصال الشبكة.', bad: true);
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _menu(QueryDocumentSnapshot<Map<String, dynamic>> d, Offset at) async {
    final a = Account.I;
    final mine = d.data()['uid'] == a.uid && a.signedIn;
    final v = await showGlassMenu<int>(context, at, [
      const MenuItem(1, 'نسخ', CupertinoIcons.doc_on_doc),
      if (!mine) const MenuItem(2, 'إبلاغ عن المشاركة', CupertinoIcons.flag),
      if (!mine && !a.isStaff) const MenuItem(4, 'حجب هذا الكاتب', CupertinoIcons.eye_slash),
      if (mine || a.isStaff) const MenuItem(3, 'حذف', CupertinoIcons.trash, kRed),
    ]);
    if (!mounted || v == null) return;
    if (v == 1) {
      await Clipboard.setData(ClipboardData(text: '${d.data()['t'] ?? ''}'));
      if (mounted) toast(context, 'نُسخ النص');
    } else if (v == 2) {
      if (!await ensureAccount(context, why: 'سجّل الدخول ليصل بلاغك إلى المشرفين.')) return;
      try {
        await a.db.collection('forum_reports').add({'mid': d.id, 't': '${d.data()['t'] ?? ''}', 'n': '${d.data()['n'] ?? ''}', 'by': a.uid, 'byn': a.name, 'at': FieldValue.serverTimestamp()});
        if (mounted) toast(context, 'وصل بلاغك إلى المشرفين');
      } catch (_) {
        if (mounted) toast(context, 'تعذّر الإرسال.', bad: true);
      }
    } else if (v == 4) {
      final uid = '${d.data()['uid'] ?? ''}';
      if (uid.isEmpty) return;
      if (!await confirm(context, 'حجب الكاتب', 'لن ترى مشاركات «${d.data()['n'] ?? ''}» في المنتدى بعد الآن. ترفع الحجب متى شئت من أعلى المنتدى.', yes: 'حجب')) return;
      Store.I.block(uid, true);
      if (mounted) toast(context, 'حُجب الكاتب');
    } else if (v == 3) {
      if (!await confirm(context, 'حذف المشاركة', 'تُحذف هذه المشاركة من المنتدى نهائيًا.', yes: 'حذف', danger: true)) return;
      try {
        await d.reference.delete();
      } catch (_) {
        if (mounted) toast(context, 'تعذّر الحذف.', bad: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Notice.I, Account.I, Store.I]),
      builder: (context, _) {
        final open = Notice.I.forumOpen || Account.I.isStaff;
        return Scaffold(
          appBar: AppBar(title: const Text('المنتدى'), actions: [
            Builder(
              builder: (bctx) => IconButton(
                icon: const Icon(CupertinoIcons.ellipsis_circle),
                onPressed: () async {
                  final box = bctx.findRenderObject() as RenderBox;
                  final n = Store.I.blocked.length;
                  final v = await showGlassMenu<int>(context, box.localToGlobal(Offset(box.size.width / 2, box.size.height)), [
                    const MenuItem(1, 'آداب المنتدى', CupertinoIcons.doc_text),
                    if (n > 0) MenuItem(2, 'رفع الحجب عمّن حجبتهم ($n)', CupertinoIcons.eye),
                  ]);
                  if (!context.mounted || v == null) return;
                  if (v == 1) {
                    await confirm(context, 'آداب المنتدى', kForumRules, yes: 'حسنًا');
                  } else if (await confirm(context, 'رفع الحجب', 'تعود مشاركات من حجبتهم إلى الظهور عندك.', yes: 'رفع الحجب')) {
                    for (final u in Store.I.blocked.toList()) {
                      Store.I.block(u, false);
                    }
                  }
                },
              ),
            ),
            const SizedBox(width: 6),
          ]),
          body: FutureBuilder<void>(
            future: Account.I.init(),
            builder: (context, ready) {
              if (ready.connectionState != ConnectionState.done) return const Waiting();
              if (!Account.I.ready) return const Waiting(failed: true);
              return Column(children: [
                Expanded(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: Account.I.db.collection('forum').orderBy('at', descending: true).limit(200).snapshots(),
                    builder: (context, snap) {
                      if (snap.hasError) return const Waiting(failed: true, words: 'تعذّر فتح المنتدى.');
                      if (!snap.hasData) return const Waiting();
                      final docs = snap.data!.docs.where((d) => !Store.I.blocked.contains('${d.data()['uid'] ?? ''}')).toList();
                      if (docs.isEmpty) return const Nothing(CupertinoIcons.chat_bubble_2, 'لا مشاركات بعد.\nكن أول من يكتب.');
                      return ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        itemCount: docs.length,
                        itemBuilder: (_, i) {
                          final m = docs[i].data();
                          final mine = Account.I.signedIn && m['uid'] == Account.I.uid;
                          final r = '${m['r'] ?? ''}';
                          return Builder(
                            builder: (bctx) => Bubble(
                              text: '${m['t'] ?? ''}',
                              mine: mine,
                              name: mine ? '' : '${m['n'] ?? ''}',
                              badge: r == 'dev' ? 'المطوّر' : (r == 'gen' ? 'مشرف عام' : (r == 'adm' ? 'مشرف' : '')),
                              when: _when(m['at']),
                              onLongPress: () {
                                final box = bctx.findRenderObject() as RenderBox;
                                _menu(docs[i], box.localToGlobal(Offset(box.size.width / 2, box.size.height / 2)));
                              },
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                if (open)
                  Composer(controller: _text, sending: _sending, onSend: _send, hint: 'اكتب مشاركتك')
                else
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 10, 20, MediaQuery.of(context).padding.bottom + 14),
                    child: Text('المنتدى مغلق الآن.', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)),
                  ),
              ]);
            },
          ),
        );
      },
    );
  }
}
