import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/notice.dart';
import 'kit.dart';
import '../services/more.dart';
import 'parts.dart';
import 'sign_in.dart';

void staffLog(String action, String detail) {
  final a = Account.I;
  if (!a.signedIn) return;
  a.db.collection('staff_log').add({'uid': a.uid, 'n': a.name, 'a': action, 'd': detail.length > 300 ? detail.substring(0, 300) : detail, 'at': FieldValue.serverTimestamp()}).then((_) {},
      onError: (_) {});
}

/// «طلب الإشراف»: he writes the code the administration gave him. The general supervisors' code lets
/// him in at once; the supervisors' code sends his request to the developer.
Future<void> joinStaff(BuildContext context) async {
  if (!await ensureAccount(context, why: 'سجّل الدخول أولًا، ثم اكتب رمز الإشراف.')) return;
  if (!context.mounted) return;
  final a = Account.I;
  if (a.isStaff) {
    toast(context, 'أنت من المشرفين.');
    return;
  }
  final raw = await askText(context, 'رمز الإشراف', hint: 'الصق رابط الدعوة أو اكتب الرمز');
  if (raw == null || raw.trim().isEmpty || !context.mounted) return;
  final inv = RegExp(r'(?:join/|^)([A-Za-z0-9]{16,40})\s*$').firstMatch(raw.trim());
  if (inv != null) return acceptInvite(context, inv.group(1)!);
  final code = raw.trim();
  try {
    await a.db.collection('staff').doc(a.uid).set({'role': 'gen', 'name': a.name, 'email': a.email, 'code': code, 'at': FieldValue.serverTimestamp()});
    if (context.mounted) toast(context, 'صرت مشرفًا عامًّا');
    return;
  } catch (_) {}
  try {
    await a.db.collection('staff_req').doc(a.uid).set({'name': a.name, 'email': a.email, 'code': code, 'at': FieldValue.serverTimestamp()});
    if (context.mounted) toast(context, 'وصل طلبك إلى المطوّر، وتصير مشرفًا حين يقبله.');
  } catch (_) {
    if (context.mounted) toast(context, 'الرمز غير صحيح.', bad: true);
  }
}

/// A supervisor's invitation: the link the developer sent makes him a supervisor at once, once only.
Future<void> acceptInvite(BuildContext context, String key, {bool asked = false}) async {
  final a = Account.I;
  if (a.isStaff) return toast(context, 'أنت من المشرفين.');
  final ref = a.db.collection('invites').doc(key);
  Map<String, dynamic>? d;
  try {
    d = (await ref.get()).data();
  } catch (_) {}
  if (!context.mounted) return;
  if (d == null) return toast(context, 'الرابط غير صحيح.', bad: true);
  if (d['used'] == true) return toast(context, 'هذا الرابط استُعمل من قبل. اطلب رابطًا جديدًا.', bad: true);
  final exp = d['exp'];
  if (exp is Timestamp && exp.toDate().isBefore(DateTime.now())) return toast(context, 'انتهت مدة هذا الرابط. اطلب رابطًا جديدًا.', bad: true);
  final role = '${d['role']}', live = d['live'] == true, liveAs = '${d['liveAs'] ?? ''}';
  final what = [role == 'gen' ? 'مشرفًا عامًّا' : 'مشرفًا', if (live) 'ولك إذن البث المباشر${liveAs.isEmpty ? '' : ' باسم: $liveAs'}'].join(' ');
  if (!asked && !await confirm(context, 'دعوة للإشراف', 'ستصير في تطبيق صدى السلفية $what.\nتقبل؟', yes: 'أقبل')) return;
  try {
    final b = a.db.batch();
    b.set(a.db.collection('staff').doc(a.uid), {
      'role': role,
      'live': live,
      'liveAs': liveAs,
      'invite': key,
      'name': a.name,
      'email': a.email,
      'at': FieldValue.serverTimestamp(),
    });
    b.update(ref, {'used': true, 'usedBy': a.uid, 'usedName': a.name, 'usedAt': FieldValue.serverTimestamp()});
    await b.commit();
    staffLog('قبول دعوة', '${a.name} · ${role == 'gen' ? 'مشرف عام' : 'مشرف'}${live ? ' · بث' : ''}');
    if (context.mounted) toast(context, 'مرحبًا بك، صرت $what.');
  } catch (_) {
    if (context.mounted) toast(context, 'تعذّر قبول الدعوة. ربما استُعمل الرابط أو انتهى.', bad: true);
  }
}

/// When the app opens with an invitation link in the clipboard (the invitation page puts it there),
/// it asks him once, without his looking for any button.
Future<void> inviteFromClipboard(BuildContext context) async {
  // the invitation is for the Android copy; on the iPhone reading the clipboard shows a notice each time
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  String text;
  try {
    text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
  } catch (_) {
    return;
  }
  final m = RegExp(r'/app/join/([A-Za-z0-9]{16,40})').firstMatch(text);
  if (m == null || !context.mounted) return;
  final key = m.group(1)!;
  final p = await SharedPreferences.getInstance();
  final seen = p.getStringList('inv_seen') ?? [];
  if (seen.contains(key)) return;
  await p.setStringList('inv_seen', [...seen, key].take(20).toList());
  if (!context.mounted || Account.I.isStaff) return;
  if (!await confirm(context, 'دعوة للإشراف', 'عندك دعوة لتكون مشرفًا في تطبيق صدى السلفية. تقبلها؟', yes: 'أقبل')) return;
  if (!context.mounted) return;
  if (!await ensureAccount(context, why: 'سجّل الدخول لتصير مشرفًا.') || !context.mounted) return;
  await acceptInvite(context, key, asked: true);
  try {
    await Clipboard.setData(const ClipboardData(text: ''));
  } catch (_) {}
}

/// The developer makes a link for one person and sends it to him.
Future<void> makeInvite(BuildContext context, {String? kind0}) async {
  final dev = Account.I.isDev;
  final kind = kind0 ??
      await showGlassMenuFrom<String>(context, [
        if (dev) const MenuItem('all', 'كل شيء: مشرف عام وإذن البث', CupertinoIcons.checkmark_seal_fill),
        const MenuItem('sheikh', 'شيخ يبث: له صفحته في البث', CupertinoIcons.mic_circle_fill),
        if (dev) const MenuItem('gen', 'مشرف عام', CupertinoIcons.checkmark_shield_fill),
        if (dev) const MenuItem('adm', 'مشرف', CupertinoIcons.shield),
      ]);
  if (kind == null || !context.mounted) return;
  var liveAs = '';
  if (kind == 'all' || kind == 'sheikh') {
    final s = await pickSheikhName(context, optional: kind == 'all');
    if (s == null || !context.mounted) return;
    liveAs = s.trim();
    // a sheikh not yet among «صدى»'s: his page is made now, with what the supervisor writes about him
    if (liveAs.length > 2 && Library.I.byName[liveAs] == null && !Library.I.sheikhs.any((x) => plain(x.name) == plain(liveAs))) {
      final bio = await askText(context, 'معلومات عن $liveAs', hint: 'نبذة تظهر في صفحته (يمكن تركها الآن)', lines: 5);
      if (!context.mounted) return;
      final j = await More.I.call('sheikh/set', {'name': liveAs, 'bio': bio?.trim() ?? ''});
      if (!context.mounted) return;
      if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
    }
  }
  final rnd = Random.secure();
  const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  final key = List.generate(22, (_) => abc[rnd.nextInt(abc.length)]).join();
  final a = Account.I;
  try {
    await a.db.collection('invites').doc(key).set({
      'role': kind == 'adm' || kind == 'sheikh' ? 'adm' : 'gen',
      'live': kind == 'all' || kind == 'sheikh',
      'liveAs': liveAs,
      'used': false,
      'by': a.uid,
      'at': FieldValue.serverTimestamp(),
      'exp': Timestamp.fromDate(DateTime.now().add(const Duration(days: 2))),
    });
  } catch (_) {
    if (context.mounted) toast(context, 'تعذّر إنشاء الرابط.', bad: true);
    return;
  }
  staffLog('رابط دعوة', kind == 'all' ? 'كل شيء' : (kind == 'sheikh' ? 'شيخ يبث: $liveAs' : (kind == 'gen' ? 'مشرف عام' : 'مشرف')));
  final link = '$kApi/join/$key';
  await Clipboard.setData(ClipboardData(text: link));
  if (!context.mounted) return;
  toast(context, 'نُسخ الرابط. يصلح لشخص واحد ويومين فقط.');
  Share.share(kind == 'sheikh'
      ? 'دعوة لفضيلة $liveAs ليبث دروسه في تطبيق صدى السلفية\nافتح الرابط واتبع الخطوات:\n$link'
      : 'دعوة للإشراف في تطبيق صدى السلفية\nافتح الرابط واتبع الخطوات:\n$link');
}

/// The sheikh's name as it is written on his lessons, chosen from the sheikhs of «صدى» so his recordings
/// join his own page; or written by hand for a sheikh not yet among them.
Future<String?> pickSheikhName(BuildContext context, {bool optional = false, String initial = ''}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SheikhPicker(optional: optional, initial: initial),
  );
}

class _SheikhPicker extends StatefulWidget {
  final bool optional;
  final String initial;
  const _SheikhPicker({required this.optional, required this.initial});
  @override
  State<_SheikhPicker> createState() => _SheikhPickerState();
}

class _SheikhPickerState extends State<_SheikhPicker> {
  late final _q = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = plain(_q.text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final list = Library.I.sheikhs.where((s) => words.every(s.key.contains)).take(30).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Container(
          height: MediaQuery.sizeOf(context).height * .72,
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(26)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('اسم الشيخ', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('اختره من مشايخ صدى لتنضم بثوثه إلى دروسه، أو اكتبه إن لم يكن بينهم.', style: TextStyle(color: mutedOf(context), fontSize: 13, height: 1.6)),
            const SizedBox(height: 10),
            SearchPill(controller: _q, hint: 'ابحث أو اكتب الاسم', autofocus: false, onChanged: (_) => setState(() {})),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(children: [
                for (final s in list)
                  ListTile(
                    leading: NameCircle(s.short, size: 34),
                    title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${s.lessons} درسًا'),
                    onTap: () => Navigator.of(context).pop(s.name),
                  ),
              ]),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: SoftButton(
                  label: _q.text.trim().length < 3 ? 'اكتب الاسم' : 'استعمل: ${_q.text.trim()}',
                  height: 46,
                  onTap: _q.text.trim().length < 3 ? null : () => Navigator.of(context).pop(_q.text.trim()),
                ),
              ),
              if (widget.optional) ...[
                const SizedBox(width: 8),
                SizedBox(width: 110, child: SoftButton(label: 'بلا اسم', soft: true, height: 46, onTap: () => Navigator.of(context).pop(''))),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

/// The invitations the developer made: who took each one, and cancelling one not yet used.
class InvitesPage extends StatelessWidget {
  const InvitesPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = Account.I;
    return Scaffold(
      appBar: AppBar(title: const Text('روابط الدعوة'), actions: [
        IconButton(icon: const Icon(CupertinoIcons.add), tooltip: 'رابط جديد', onPressed: () => makeInvite(context)),
      ]),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: a.db.collection('invites').orderBy('at', descending: true).limit(60).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return const Waiting(failed: true, words: 'تعذّر فتح الروابط.');
          if (!snap.hasData) return const Waiting();
          final docs = snap.data!.docs;
          return ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SoftButton(label: 'رابط دعوة جديد', icon: CupertinoIcons.link, onTap: () => makeInvite(context)),
            ),
            if (docs.isEmpty) const Nothing(CupertinoIcons.link, 'لم تنشئ رابطًا بعد.'),
            if (docs.isNotEmpty)
              RowsCard(indent: 16, children: [
                for (final d in docs) _InviteRow(d),
              ]),
          ]);
        },
      ),
    );
  }
}

class _InviteRow extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> d;
  const _InviteRow(this.d);
  @override
  Widget build(BuildContext context) {
    final m = d.data();
    final used = m['used'] == true;
    final exp = (m['exp'] as Timestamp?)?.toDate();
    final over = !used && exp != null && exp.isBefore(DateTime.now());
    final what = m['live'] == true ? 'كل شيء${'${m['liveAs'] ?? ''}'.isEmpty ? '' : ' · ${m['liveAs']}'}' : (m['role'] == 'gen' ? 'مشرف عام' : 'مشرف');
    final state = used ? 'قبله: ${m['usedName'] ?? ''}' : (over ? 'انتهت مدته' : 'ينتظر من يقبله');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Icon(used ? CupertinoIcons.checkmark_seal_fill : (over ? CupertinoIcons.clock : CupertinoIcons.link),
            color: used ? kGreen : (over ? mutedOf(context) : toneOf(context))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(what, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            Text(state, style: TextStyle(fontSize: 12.5, color: used ? kGreen : mutedOf(context))),
          ]),
        ),
        if (!used && !over)
          IconButton(
            icon: const Icon(CupertinoIcons.doc_on_doc),
            tooltip: 'انسخ الرابط',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: '$kApi/join/${d.id}'));
              toast(context, 'نُسخ الرابط');
            },
          ),
        if (!used)
          IconButton(
            icon: const Icon(CupertinoIcons.trash, color: kRed),
            tooltip: 'ألغه',
            onPressed: () async {
              if (!over && !await confirm(context, 'إلغاء الرابط', 'لن يعمل هذا الرابط بعد الآن.', yes: 'ألغه', danger: true)) return;
              try {
                await d.reference.delete();
              } catch (_) {
                if (context.mounted) toast(context, 'تعذّر الإلغاء.', bad: true);
              }
            },
          ),
      ]),
    );
  }
}

/// A notification to every phone that kept «إعلانات المؤسسة» on, even with the app closed.
Future<void> sendPush(BuildContext context) async {
  final title = await askText(context, 'عنوان الإشعار', hint: 'مثل: درس جديد');
  if (title == null || title.trim().isEmpty || !context.mounted) return;
  final body = await askText(context, 'نص الإشعار', hint: 'سطر أو سطران');
  if (body == null || body.trim().isEmpty || !context.mounted) return;
  if (!await confirm(context, 'إرسال الإشعار', '«${title.trim()}»\n${body.trim()}\n\nيصل إلى كل المتابعين.', yes: 'أرسل')) return;
  final tok = await Account.I.token();
  try {
    final r = await http
        .post(Uri.parse('$kApi/push'),
            headers: {'content-type': 'application/json', if (tok != null) 'authorization': 'Bearer $tok'},
            body: jsonEncode({'title': title.trim(), 'body': body.trim()}))
        .timeout(const Duration(seconds: 30));
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (!context.mounted) return;
    if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
    staffLog('إشعار للجميع', title.trim());
    toast(context, 'أُرسل الإشعار');
  } catch (_) {
    if (context.mounted) toast(context, 'تعذّر الإرسال.', bad: true);
  }
}

/// The word shown to everyone at the top of the first page.
Future<void> editNotice(BuildContext context) async {
  final ctl = TextEditingController(text: Notice.I.text);
  final v = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('إعلان للجميع', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      content: TextField(controller: ctl, maxLines: 5, minLines: 3, maxLength: 400, decoration: const InputDecoration(hintText: 'اتركه فارغًا لإزالة الإعلان')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('نشر', style: TextStyle(fontWeight: FontWeight.w700))),
      ],
    ),
  );
  if (v == null || !context.mounted) return;
  if (v.isNotEmpty && !await confirm(context, 'تأكيد النشر', 'يظهر هذا الإعلان لكل من يفتح التطبيق:\n\n$v', yes: 'انشر')) return;
  try {
    await Account.I.db.collection('meta').doc('notice').set({'text': v, 'stamp': DateTime.now().millisecondsSinceEpoch, 'by': Account.I.name}, SetOptions(merge: true));
    staffLog('إعلان', v.isEmpty ? 'أزال الإعلان' : v);
    if (context.mounted) toast(context, v.isEmpty ? 'أُزيل الإعلان' : 'نُشر الإعلان');
  } catch (_) {
    if (context.mounted) toast(context, 'تعذّر النشر.', bad: true);
  }
}

/// The supervisors and those who asked to be one.
class StaffPage extends StatelessWidget {
  const StaffPage({super.key});

  Future<void> _accept(BuildContext c, QueryDocumentSnapshot<Map<String, dynamic>> d, String role) async {
    final a = Account.I;
    try {
      final b = a.db.batch();
      b.set(a.db.collection('staff').doc(d.id), {'role': role, 'name': d.data()['name'] ?? '', 'email': d.data()['email'] ?? '', 'by': a.uid, 'at': FieldValue.serverTimestamp()});
      b.delete(d.reference);
      await b.commit();
      staffLog('قبول مشرف', '${d.data()['name']} (${role == 'gen' ? 'عام' : 'مشرف'})');
      if (c.mounted) toast(c, 'قُبل الطلب');
    } catch (_) {
      if (c.mounted) toast(c, 'تعذّر الحفظ.', bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = Account.I;
    return Scaffold(
      appBar: AppBar(title: const Text('المشرفون')),
      body: ListView(padding: const EdgeInsets.only(bottom: 40), children: [
        const SectionHead('طلبات الإشراف'),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: a.db.collection('staff_req').snapshots(),
          builder: (context, snap) {
            final docs = snap.data?.docs ?? const [];
            if (snap.hasError) return const Sheet(child: Text('تعذّر فتح الطلبات.'));
            if (docs.isEmpty) return Sheet(child: Text('لا طلبات الآن.', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)));
            return RowsCard(indent: 16, children: [
              for (final d in docs)
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${d.data()['name'] ?? ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    Text('${d.data()['email'] ?? ''}', style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(child: SoftButton(label: 'قبول مشرفًا', height: 44, color: kGreen, onTap: () => _accept(context, d, 'adm'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: SoftButton(
                              label: 'رفض',
                              height: 44,
                              color: kRed,
                              onTap: () async {
                                await d.reference.delete();
                                staffLog('رفض طلب', '${d.data()['name']}');
                              })),
                    ]),
                  ]),
                ),
            ]);
          },
        ),
        const SectionHead('المشرفون'),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: a.db.collection('staff').snapshots(),
          builder: (context, snap) {
            final docs = snap.data?.docs ?? const [];
            if (snap.hasError) return const Sheet(child: Text('تعذّر فتح القائمة.'));
            if (docs.isEmpty) return Sheet(child: Text('لا مشرفين بعد.', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w600)));
            return RowsCard(children: [
              for (final d in docs)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(children: [
                    NameCircle('${d.data()['name'] ?? ''}', size: 46),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${d.data()['name'] ?? ''}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                        Text('${d.data()['role'] == 'gen' ? 'مشرف عام' : 'مشرف'} · ${d.data()['email'] ?? ''}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
                        if (d.data()['live'] == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Row(children: [
                              const Icon(CupertinoIcons.dot_radiowaves_left_right, size: 13, color: kRed),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text('يبث${'${d.data()['liveAs'] ?? ''}'.isEmpty ? '' : ' باسم: ${d.data()['liveAs']}'}',
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: kRed, fontWeight: FontWeight.w700)),
                              ),
                            ]),
                          ),
                      ]),
                    ),
                    if (a.isDev || (a.isGeneral && d.data()['role'] != 'gen'))
                      IconButton(
                        icon: Icon(d.data()['live'] == true ? CupertinoIcons.mic_fill : CupertinoIcons.mic_slash, color: d.data()['live'] == true ? kRed : mutedOf(context)),
                        tooltip: 'إذن البث',
                        onPressed: () async {
                          final on = d.data()['live'] == true;
                          if (on) {
                            if (!await confirm(context, 'إيقاف إذن البث', 'لن يستطيع «${d.data()['name']}» بدء بث بعد الآن.', yes: 'أوقف', danger: true)) return;
                            await d.reference.update({'live': false});
                            staffLog('إيقاف إذن البث', '${d.data()['name']}');
                            return;
                          }
                          final as = await pickSheikhName(context, initial: '${d.data()['liveAs'] ?? ''}');
                          if (as == null || as.trim().length < 3 || !context.mounted) return;
                          try {
                            await d.reference.update({'live': true, 'liveAs': as.trim()});
                            staffLog('إذن البث', '${d.data()['name']} · ${as.trim()}');
                            if (context.mounted) toast(context, 'صار يستطيع البث من خانة «البث».');
                          } catch (_) {
                            if (context.mounted) toast(context, 'تعذّر الحفظ.', bad: true);
                          }
                        },
                      ),
                    if (a.isDev || d.data()['role'] != 'gen')
                      IconButton(
                        icon: const Icon(CupertinoIcons.minus_circle, color: kRed),
                        tooltip: 'إزالة',
                        onPressed: () async {
                          if (!await confirm(context, 'إزالة المشرف', 'يعود «${d.data()['name']}» متابعًا عاديًّا.', yes: 'إزالة', danger: true)) return;
                          try {
                            await d.reference.delete();
                            staffLog('إزالة مشرف', '${d.data()['name']}');
                          } catch (_) {
                            if (context.mounted) toast(context, 'تعذّرت الإزالة.', bad: true);
                          }
                        },
                      ),
                  ]),
                ),
            ]);
          },
        ),
      ]),
    );
  }
}

/// What the followers reported in the forum.
class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final a = Account.I;
    return Scaffold(
      appBar: AppBar(title: const Text('بلاغات المنتدى')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: a.db.collection('forum_reports').orderBy('at', descending: true).limit(100).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return const Waiting(failed: true, words: 'تعذّر فتح البلاغات.');
          if (!snap.hasData) return const Waiting();
          final docs = snap.data!.docs;
          if (docs.isEmpty) return const Nothing(CupertinoIcons.flag, 'لا بلاغات.');
          return ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
            for (final d in docs)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Sheet(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('كتبها: ${d.data()['n'] ?? ''}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: toneOf(context))),
                    const SizedBox(height: 4),
                    Text('${d.data()['t'] ?? ''}', style: const TextStyle(fontSize: 14.8, height: 1.7)),
                    const SizedBox(height: 4),
                    Text('أبلغ عنها: ${d.data()['byn'] ?? ''}', style: TextStyle(fontSize: 12, color: mutedOf(context))),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                          child: SoftButton(
                              label: 'حذف المشاركة',
                              height: 44,
                              color: kRed,
                              onTap: () async {
                                try {
                                  await a.db.collection('forum').doc('${d.data()['mid']}').delete();
                                  await d.reference.delete();
                                  staffLog('حذف مشاركة', '${d.data()['t']}');
                                } catch (_) {
                                  if (context.mounted) toast(context, 'تعذّر الحذف.', bad: true);
                                }
                              })),
                      const SizedBox(width: 8),
                      Expanded(child: SoftButton(label: 'تجاهل البلاغ', height: 44, soft: true, onTap: () => d.reference.delete())),
                    ]),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// A supervisor adds a recording from his phone; it is published in the foundation's own channel,
/// and from there it is arranged like the rest.
class UploadPage extends StatefulWidget {
  const UploadPage({super.key});
  @override
  State<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends State<UploadPage> {
  final _title = TextEditingController(), _sheikh = TextEditingController(), _note = TextEditingController();
  PlatformFile? _file;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _sheikh.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: const ['mp3', 'm4a', 'ogg', 'opus', 'wav', 'aac'], withData: true);
      if (r != null && r.files.isNotEmpty) setState(() => _file = r.files.first);
    } catch (_) {
      if (mounted) toast(context, 'تعذّر فتح الملفات.', bad: true);
    }
  }

  Future<void> _send() async {
    final f = _file;
    final title = _title.text.trim(), sheikh = _sheikh.text.trim();
    if (f == null || f.bytes == null) {
      toast(context, 'اختر الملف الصوتي.', bad: true);
      return;
    }
    if (title.length < 3 || sheikh.length < 3) {
      toast(context, 'اكتب عنوان الدرس واسم الشيخ.', bad: true);
      return;
    }
    if (f.size > 20 * 1024 * 1024) {
      toast(context, 'الملف أكبر من 20 ميجا. أرسله من تيليجرام.', bad: true);
      return;
    }
    if (!await confirm(context, 'تأكيد النشر', 'يُنشر هذا الدرس في قناة المؤسسة الأصل على تيليجرام، ويراه كل المشتركين:\n\n$title\n$sheikh', yes: 'انشر')) return;
    setState(() => _busy = true);
    try {
      final tok = await Account.I.token();
      final req = http.MultipartRequest('POST', Uri.parse('$kApi/upload'))
        ..headers['authorization'] = 'Bearer $tok'
        ..fields['title'] = title
        ..fields['sheikh'] = sheikh
        ..fields['note'] = _note.text.trim()
        ..files.add(http.MultipartFile.fromBytes('audio', f.bytes!, filename: f.name));
      final res = await http.Response.fromStream(await req.send().timeout(const Duration(minutes: 5)));
      final m = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (!mounted) return;
      if (res.statusCode == 200 && m['ok'] == true) {
        staffLog('رفع صوتية', '$title - $sheikh');
        toast(context, 'نُشر الدرس في القناة');
        setState(() {
          _file = null;
          _title.clear();
          _note.clear();
        });
      } else {
        toast(context, '${m['error'] ?? 'تعذّر النشر.'}', bad: true);
      }
    } catch (_) {
      if (mounted) toast(context, 'تعذّر النشر. تأكد من اتصال الشبكة.', bad: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    final names = Library.I.findSheikhs(_sheikh.text).where((s) => s.name != _sheikh.text.trim()).take(4).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('رفع صوتية')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: toneOf(context).withValues(alpha: isDark(context) ? 0.14 : 0.09), borderRadius: BorderRadius.circular(20)),
          child: const Text('ما ترفعه هنا يُنشر في قناة المؤسسة الأصل على تيليجرام، ويُكتب اسمك في سجل المشرفين، ثم يُرتَّب مع بقية الدروس.',
              style: TextStyle(fontSize: 13.8, height: 1.7, fontWeight: FontWeight.w500)),
        ),
        const SizedBox(height: 8),
        const SizedBox(height: 6),
        Sheet(
          margin: EdgeInsets.zero,
          onTap: _busy ? null : _pick,
          child: Row(children: [
            IconSquare(f == null ? CupertinoIcons.waveform : CupertinoIcons.checkmark_alt, color: f == null ? const Color(0xFF007AFF) : kGreen, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(f == null ? 'اختر الملف الصوتي' : f.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.5)),
                Text(f == null ? 'mp3 أو m4a حتى 20 ميجا' : '${(f.size / 1048576).toStringAsFixed(1)} ميجا', style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        TextField(controller: _title, maxLength: 150, decoration: const InputDecoration(labelText: 'عنوان الدرس', hintText: 'مثل: شرح الأصول الثلاثة - الدرس 5', counterText: '')),
        const SizedBox(height: 12),
        TextField(controller: _sheikh, maxLength: 80, onChanged: (_) => setState(() {}), decoration: const InputDecoration(labelText: 'اسم الشيخ', counterText: '')),
        if (names.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in names)
                TopPill(
                    icon: CupertinoIcons.mic,
                    label: s.name,
                    onTap: () => setState(() {
                          _sheikh.text = s.name;
                        })),
            ]),
          ),
        const SizedBox(height: 12),
        TextField(controller: _note, maxLength: 300, maxLines: 3, minLines: 1, decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', hintText: 'التاريخ، المكان، أو اسم السلسلة', counterText: '')),
        const SizedBox(height: 20),
        SoftButton(label: _busy ? 'يُرفع الآن…' : 'انشر في القناة', icon: CupertinoIcons.cloud_upload, onTap: _busy ? null : _send),
      ]),
    );
  }
}
