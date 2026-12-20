import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/api.dart';
import '../services/account.dart';
import '../services/notice.dart';
import '../services/live.dart';
import 'kit.dart';
import 'live_studio.dart';
import 'reports.dart';
import 'messages.dart';
import 'pages.dart';
import 'parts.dart';
import 'staff.dart';

/// «خانة المطوّر»: opened by fifteen touches on the version, by the developer's account alone.
/// The figures of the app and its people, and the keys the supervisors do not hold.
class DevPanel extends StatefulWidget {
  const DevPanel({super.key});
  @override
  State<DevPanel> createState() => _DevPanelState();
}

class _DevPanelState extends State<DevPanel> {
  Map<String, dynamic>? _stats;
  int? _joined, _threads, _posts, _staff, _reqs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<int?> _count(Query<Map<String, dynamic>> q) async {
    try {
      return (await q.count().get()).count;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    final db = Account.I.db;
    final s = await Library.I.stats();
    int? joined;
    try {
      joined = ((await db.collection('meta').doc('counter').get()).data()?['n'] as num?)?.toInt() ?? 0;
    } catch (_) {}
    final r = await Future.wait([_count(db.collection('threads')), _count(db.collection('forum')), _count(db.collection('staff')), _count(db.collection('staff_req'))]);
    if (!mounted) return;
    setState(() {
      _stats = s;
      _joined = joined;
      _threads = r[0];
      _posts = r[1];
      _staff = r[2];
      _reqs = r[3];
    });
  }

  String _n(int? v) => v == null ? '…' : '$v';

  /// Tries each service the app leans on, and says how long it took.
  bool _checking = false;
  List<(String, String, bool?)> _checks = [('قائمة الدروس', 'لم تُفحص', null), ('صوت الدروس', 'لم يُفحص', null), ('المساعد', 'لم يُفحص', null), ('الحسابات والرسائل', 'لم تُفحص', null)];

  Future<(String, bool)> _try(Future<bool> Function() f) async {
    final t = DateTime.now();
    try {
      final ok = await f();
      final ms = DateTime.now().difference(t).inMilliseconds;
      return (ok ? 'تعمل · ${(ms / 1000).toStringAsFixed(1)} ثانية' : 'لا تعمل', ok);
    } catch (_) {
      return ('لا تعمل', false);
    }
  }

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final a = await _try(() async => (await http.get(Uri.parse('$kApi/index?v=0')).timeout(const Duration(seconds: 25))).statusCode == 200);
    if (mounted) setState(() => _checks[0] = ('قائمة الدروس', a.$1, a.$2));
    final b = await _try(() async {
      final top = (_stats?['top'] as List?) ?? const [];
      final m = top.isEmpty ? null : (top.first as Map)['msg'];
      if (m == null) return (await http.get(Uri.parse('$kApi/stats')).timeout(const Duration(seconds: 20))).statusCode == 200;
      final r = await http.get(Uri.parse('$kApi/audio?m=$m'), headers: {'range': 'bytes=0-1023'}).timeout(const Duration(seconds: 30));
      return r.statusCode == 206 || r.statusCode == 200;
    });
    if (mounted) setState(() => _checks[1] = ('صوت الدروس', b.$1, b.$2));
    final c = await _try(() async {
      final r = await http.post(Uri.parse('$kApi/ask'), headers: {'content-type': 'application/json'}, body: '{"q":"السلام عليكم"}').timeout(const Duration(seconds: 60));
      return r.statusCode == 200 && r.body.contains('reply');
    });
    if (mounted) setState(() => _checks[2] = ('المساعد', c.$1, c.$2));
    final d = await _try(() async => (await Account.I.db.collection('meta').doc('notice').get()).exists || true);
    if (mounted) {
      setState(() {
        _checks[3] = ('الحسابات والرسائل', d.$1, d.$2);
        _checking = false;
      });
    }
  }

  Future<void> _codes() async {
    final db = Account.I.db;
    Map<String, dynamic> m = {};
    try {
      m = (await db.collection('secret').doc('codes').get()).data() ?? {};
    } catch (_) {}
    if (!mounted) return;
    final adm = TextEditingController(text: '${m['adm'] ?? ''}'), gen = TextEditingController(text: '${m['gen'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رموز الإشراف', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: adm, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رمز طلب الإشراف', hintText: 'يصلك الطلب لتقبله')),
          const SizedBox(height: 12),
          TextField(controller: gen, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رمز المشرف العام', hintText: 'يدخل به مباشرة')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ', style: TextStyle(fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (adm.text.trim().length < 4 || gen.text.trim().length < 6 || adm.text.trim() == gen.text.trim()) {
      toast(context, 'اجعل الرمزين مختلفين: الأول 4 أرقام فأكثر، والثاني 6 فأكثر.', bad: true);
      return;
    }
    try {
      await db.collection('secret').doc('codes').set({'adm': adm.text.trim(), 'gen': gen.text.trim()});
      if (mounted) toast(context, 'حُفظ الرمزان');
    } catch (_) {
      if (mounted) toast(context, 'تعذّر الحفظ.', bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return Scaffold(
      appBar: AppBar(title: const Text('خانة المطوّر')),
      body: RefreshIndicator(
        color: toneOf(context),
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 40), children: [
          StatGrid(title: 'الناس', items: [
            ('المسجّلون', _n(_joined), CupertinoIcons.checkmark_shield_fill),
            ('من راسل الإدارة', _n(_threads), CupertinoIcons.envelope_fill),
            ('مشاركات المنتدى', _n(_posts), CupertinoIcons.chat_bubble_2_fill),
            ('المشرفون', _n(_staff), CupertinoIcons.shield_fill),
          ]),
          StatGrid(title: 'اليوم', items: [
            ('فتح التطبيق', '${s?['opensToday'] ?? '…'}', CupertinoIcons.device_phone_portrait),
            ('تشغيل الدروس', '${s?['playsToday'] ?? '…'}', CupertinoIcons.play_fill),
            ('عمليات البحث', '${s?['searchToday'] ?? '…'}', CupertinoIcons.search),
            ('أسئلة المساعد', '${s?['aiToday'] ?? '…'}', CupertinoIcons.lightbulb_fill),
          ]),
          StatGrid(title: 'منذ البداية', items: [
            ('فتح التطبيق', '${s?['opens'] ?? '…'}', CupertinoIcons.device_phone_portrait),
            ('تشغيل الدروس', '${s?['plays'] ?? '…'}', CupertinoIcons.chart_bar_alt_fill),
            ('في التطبيق من الدروس', '${s?['pub'] ?? '…'}', CupertinoIcons.checkmark_circle_fill),
            ('كل الدروس', '${s?['lessons'] ?? '…'}', CupertinoIcons.waveform),
          ]),
          GroupCard(title: 'فحص الخدمات', action: TopPill(icon: CupertinoIcons.arrow_clockwise, label: _checking ? 'يفحص…' : 'افحص الآن', onTap: _check), children: [
            for (final c in _checks)
              GroupTile(
                icon: c.$3 == null ? CupertinoIcons.circle : (c.$3! ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.xmark_circle_fill),
                color: c.$3 == false ? kRed : null,
                title: c.$1,
                subtitle: c.$2,
              ),
          ]),
          GroupCard(title: 'الإدارة', children: [
            GroupTile(
              icon: CupertinoIcons.checkmark_shield_fill,
              title: 'المشرفون وطلبات الإشراف',
              subtitle: (_reqs ?? 0) > 0 ? 'طلبات تنتظر: $_reqs' : null,
              onTap: () => push(context, const StaffPage()),
            ),
            GroupTile(icon: CupertinoIcons.link, title: 'روابط دعوة المشرفين', subtitle: 'رابط لشخص واحد يصير به مشرفًا', onTap: () => push(context, const InvitesPage())),
            GroupTile(icon: CupertinoIcons.mic_circle_fill, color: kRed, title: 'أضف شيخًا', subtitle: 'تختار اسمه، فيُصنع له رابط خاص: يضغطه فينزّل التطبيق وتصير له صفحته ودروسه والبث', onTap: () => makeInvite(context, kind0: 'sheikh')),
            GroupTile(icon: CupertinoIcons.number, title: 'رموز الإشراف', subtitle: 'رمز الطلب ورمز المشرف العام', onTap: _codes),
            GroupTile(icon: CupertinoIcons.tray_full_fill, title: 'رسائل المتابعين', onTap: () => push(context, const InboxPage())),
            GroupTile(icon: CupertinoIcons.flag_fill, title: 'بلاغات المنتدى', onTap: () => push(context, const ReportsPage())),
            GroupTile(icon: CupertinoIcons.bell_fill, title: 'إعلان للجميع', subtitle: 'يظهر أعلى الصفحة الأولى', onTap: () => editNotice(context)),
            GroupTile(icon: CupertinoIcons.bell_circle_fill, title: 'إشعار يصل إلى الجوالات', subtitle: 'يصل ولو كان التطبيق مغلقًا', onTap: () => sendPush(context)),
            ListenableBuilder(
              listenable: Notice.I,
              builder: (context, _) => GroupTile(
                icon: CupertinoIcons.chat_bubble_2_fill,
                title: 'المنتدى مفتوح للمتابعين',
                trailing: Switch(
                  value: Notice.I.forumOpen,
                  onChanged: (v) async {
                    try {
                      await Account.I.db.collection('meta').doc('notice').set({'forum': v}, SetOptions(merge: true));
                      staffLog('المنتدى', v ? 'فُتح' : 'أُغلق');
                    } catch (_) {
                      if (context.mounted) toast(context, 'تعذّر الحفظ.', bad: true);
                    }
                  },
                ),
              ),
            ),
          ]),
          ListenableBuilder(
            listenable: Notice.I,
            builder: (context, _) => GroupCard(title: 'نسخة أندرويد خارج المتجر', children: [
              GroupTile(
                icon: CupertinoIcons.stop_circle_fill,
                color: kRed,
                title: 'إيقاف نسخة الملف APK',
                subtitle: Notice.I.apkStop ? 'موقوفة الآن: لا يفتح فيها إلا صفحة الانتقال' : 'تعمل الآن',
                trailing: Switch(
                  value: Notice.I.apkStop,
                  onChanged: (v) async {
                    if (v && !await confirm(context, 'إيقاف نسخة APK', 'كل من ثبّت التطبيق من الملف لن يفتح عنده إلا صفحة تطلب منه حذفه وتنزيله من المتجر. نسخة الآيفون ونسخة المتجر لا تتأثران.', yes: 'أوقفها', danger: true)) return;
                    try {
                      await Account.I.db.collection('meta').doc('notice').set({'apkStop': v}, SetOptions(merge: true));
                      staffLog('نسخة APK', v ? 'أُوقفت' : 'أُعيد تشغيلها');
                    } catch (_) {
                      if (context.mounted) toast(context, 'تعذّر الحفظ.', bad: true);
                    }
                  },
                ),
              ),
              GroupTile(
                icon: CupertinoIcons.link,
                title: 'رابط التطبيق في جوجل بلاي',
                subtitle: Notice.I.apkPlay.isEmpty ? 'لم يوضع بعد' : Notice.I.apkPlay,
                onTap: () async {
                  final v = await askText(context, 'رابط جوجل بلاي', initial: Notice.I.apkPlay, hint: 'https://play.google.com/store/apps/details?id=...');
                  if (v == null) return;
                  if (v.isNotEmpty && !v.startsWith('https://play.google.com/')) {
                    if (context.mounted) toast(context, 'الرابط يجب أن يبدأ بـ https://play.google.com/', bad: true);
                    return;
                  }
                  try {
                    await Account.I.db.collection('meta').doc('notice').set({'apkPlay': v}, SetOptions(merge: true));
                    if (context.mounted) toast(context, 'حُفظ الرابط');
                  } catch (_) {
                    if (context.mounted) toast(context, 'تعذّر الحفظ.', bad: true);
                  }
                },
              ),
            ]),
          ),
          GroupCard(title: 'المتابعة', children: [
            GroupTile(icon: CupertinoIcons.chart_bar_alt_fill, title: 'إحصائيات المكتبة والاستماع', onTap: () => push(context, const StatsPage())),
            GroupTile(icon: CupertinoIcons.exclamationmark_bubble_fill, title: 'بلاغات الدروس', subtitle: 'الرد عليها، وتصديرها ملفًا', onTap: () => push(context, const LessonReportsPage())),
            GroupTile(icon: CupertinoIcons.checkmark_seal_fill, color: kGreen, title: 'سجلّ التوثيق', subtitle: 'من وثّق أي درس، وكم', onTap: () => push(context, const VerifyLogPage())),
            GroupTile(icon: CupertinoIcons.dot_radiowaves_left_right, title: 'أرقام البث', subtitle: 'كل شيخ: ساعاته ومن حضره ونصيبه، ومن استمع', onTap: () => push(context, const LiveStatsPage())),
            GroupTile(
              icon: CupertinoIcons.paperplane_fill,
              title: 'قناة البثوث في تيليجرام',
              subtitle: 'تُرسل إليها التسجيلات حين تُنشر',
              onTap: () async {
                final cur = await Lives.call('cfg', {});
                if (!context.mounted) return;
                final v = await askText(context, 'قناة البثوث', initial: '${cur['channel'] ?? ''}', hint: 'معرّف القناة، أو رقمها مثل -100…');
                if (v == null || !context.mounted) return;
                final j = await Lives.call('cfg', {'channel': v.trim()});
                if (context.mounted) toast(context, j['error'] != null ? '${j['error']}' : 'حُفظت: ${j['channel']}', bad: j['error'] != null);
              },
            ),
            GroupTile(icon: CupertinoIcons.list_bullet, title: 'سجل المشرفين', subtitle: 'ما فعله كل مشرف ومتى', onTap: () => push(context, const _LogPage())),
            GroupTile(icon: CupertinoIcons.list_number, title: 'آخر المسجّلين', onTap: () => push(context, const _UsersPage())),
          ]),
        ]),
      ),
    );
  }
}

String _date(dynamic ts) {
  if (ts is! Timestamp) return '';
  final d = ts.toDate();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

class _LogPage extends StatelessWidget {
  const _LogPage();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('سجل المشرفين')),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: Account.I.db.collection('staff_log').orderBy('at', descending: true).limit(200).snapshots(),
          builder: (context, snap) {
            if (snap.hasError) return const Waiting(failed: true, words: 'تعذّر فتح السجل.');
            if (!snap.hasData) return const Waiting();
            final docs = snap.data!.docs;
            if (docs.isEmpty) return const Nothing(CupertinoIcons.list_bullet, 'لا شيء في السجل بعد.');
            return ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
              RowsCard(indent: 16, children: [
                for (final d in docs)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('${d.data()['n'] ?? ''} · ${d.data()['a'] ?? ''}', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800))),
                        Text(_date(d.data()['at']), style: TextStyle(fontSize: 11.5, color: mutedOf(context))),
                      ]),
                      if ('${d.data()['d'] ?? ''}'.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text('${d.data()['d']}', style: TextStyle(fontSize: 13.2, height: 1.6, color: mutedOf(context))),
                      ],
                    ]),
                  ),
              ]),
            ]);
          },
        ),
      );
}

class _UsersPage extends StatelessWidget {
  const _UsersPage();
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('آخر المسجّلين')),
        body: FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
          future: Account.I.db.collection('users').orderBy('at', descending: true).limit(100).get(),
          builder: (context, snap) {
            if (snap.hasError) return const Waiting(failed: true, words: 'تعذّر فتح القائمة.');
            if (!snap.hasData) return const Waiting();
            final docs = snap.data!.docs;
            if (docs.isEmpty) return const Nothing(CupertinoIcons.list_bullet, 'لم يسجّل أحد بعد.');
            return ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
              RowsCard(children: [
                for (final d in docs)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(children: [
                      NameCircle('${d.data()['name'] ?? ''}', size: 44),
                      const SizedBox(width: 13),
                      Expanded(child: Text('${d.data()['name'] ?? ''}', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                      Text('${d.data()['via'] == 'ios' ? 'آيفون' : (d.data()['via'] == 'android' ? 'أندرويد' : 'موقع')} · ${_date(d.data()['at'])}',
                          style: TextStyle(fontSize: 11.5, color: mutedOf(context))),
                    ]),
                  ),
              ]),
            ]);
          },
        ),
      );
}
