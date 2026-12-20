import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/downloads.dart';
import '../services/forum.dart';
import '../services/more.dart';
import '../services/store.dart';
import 'favorites.dart';
import 'forum.dart';
import 'kit.dart';
import 'library_tab.dart';
import 'messages.dart';
import 'parts.dart';
import 'reports.dart';
import 'sign_in.dart';

/// The person's own number, the same on every phone he signs in on.
String myNumber(String uid) {
  var h = 7;
  for (final c in uid.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return '${1000000 + h % 9000000}';
}

/// «صفحتي»: who he is, what he heard, what he wrote, what he kept — all of it at a glance.
class MyPage extends StatefulWidget {
  const MyPage({super.key});
  @override
  State<MyPage> createState() => _MyPageState();
}

class _MyPageState extends State<MyPage> {
  int _tab = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Forum.I.refreshMe();
  }

  Future<void> _photo() async {
    if (!await ensureAccount(context, why: 'سجّل الدخول لتضع صورتك.') || !mounted) return;
    final has = ((Forum.I.me['photo'] as num?) ?? 0) > 0 || ((Forum.I.me['photoNew'] as num?) ?? 0) > 0;
    if (has) {
      final v = await showGlassMenuFrom<String>(context, const [
        MenuItem('new', 'صورة أخرى', CupertinoIcons.photo),
        MenuItem('del', 'إزالة الصورة', CupertinoIcons.trash, kRed),
      ]);
      if (v == null || !mounted) return;
      if (v == 'del') {
        await Forum.I.call('photo', {'del': true});
        return Forum.I.refreshMe();
      }
    }
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final b = r?.files.single.bytes;
    if (b == null || !mounted) return;
    setState(() => _busy = true);
    final s = await Forum.shrink(b, side: 480, q: 80);
    if (s == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    final j = await Forum.I.call('photo', {'img': s});
    if (!mounted) return;
    setState(() => _busy = false);
    toast(context, j['error'] != null ? '${j['error']}' : (j['review'] == true ? 'وصلت صورتك، وتظهر للناس بعد مراجعة المشرفين.' : 'وُضعت صورتك.'), bad: j['error'] != null);
    Forum.I.refreshMe();
  }

  Future<void> _name() async {
    final a = Account.I;
    final v = await askText(context, 'اسمك', initial: a.name, hint: 'الاسم الذي يظهر في المنتدى ورسائلك');
    if (v == null || v.trim() == a.name) return;
    final e = await a.saveName(v.trim());
    if (!mounted) return;
    toast(context, e ?? 'حُفظ الاسم', bad: e != null);
    if (e == null) Forum.I.refreshMe();
  }

  Future<void> _bio() async {
    final v = await askText(context, 'نبذة عنك', initial: '${Forum.I.me['bio'] ?? ''}', hint: 'سطر يراه من يفتح صفحتك في المنتدى', lines: 3);
    if (v == null) return;
    await Forum.I.call('bio', {'bio': v.trim()});
    Forum.I.refreshMe();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Account.I, Forum.I, Store.I, More.I, Downloads.I]),
      builder: (context, _) {
        final a = Account.I, st = Store.I, me = Forum.I.me;
        final dark = isDark(context);
        final tone = toneOf(context);
        final photo = ((me['photoNew'] as num?) ?? 0) > 0 ? (me['photoNew'] as num).toInt() : ((me['photo'] as num?)?.toInt() ?? 0);
        final pending = ((me['photoNew'] as num?) ?? 0) > 0 && !a.isStaff;
        final heardDays = st.days.values.where((v) => v >= 60).length;
        final since = (me['since'] as num?)?.toInt() ?? 0;
        return Scaffold(
          appBar: AppBar(title: const Text('صفحتي')),
          body: ListView(padding: EdgeInsets.only(bottom: barRoom(context) + 30), children: [
            // the banner, the picture over it, the name in Ruqaa
            SizedBox(
              height: 218,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  height: 150,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: dark ? const [Color(0xFF3B2716), Color(0xFF1E140B)] : const [Color(0xFFF3ECDF), Color(0xFFE2D3B8)],
                    ),
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 30),
                      child: Text('صدى', style: TextStyle(fontFamily: 'Ruqaa', fontSize: 64, color: tone.withValues(alpha: .13))),
                    ),
                  ),
                ),
                Positioned(
                  top: 80,
                  child: GestureDetector(
                    onTap: _photo,
                    child: Stack(clipBehavior: Clip.none, children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).scaffoldBackgroundColor, border: Border.all(color: kGoldDeep, width: 3)),
                        child: _busy ? const SizedBox(width: 120, height: 120, child: Center(child: CircularProgressIndicator())) : FAvatar(a.complete ? a.name : 'ضيف', photo, size: 120),
                      ),
                      PositionedDirectional(
                        bottom: 4,
                        end: 4,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: kGoldDeep, border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2)),
                          child: const Icon(CupertinoIcons.camera_fill, color: Colors.white, size: 18),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(child: Text(a.complete ? a.name : 'ضيف', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Ruqaa', fontSize: 34, height: 1.4, color: inkOf(context)))),
              if (a.isStaff) ...[const SizedBox(width: 8), Icon(CupertinoIcons.checkmark_seal_fill, color: kGoldDeep, size: 24)],
            ]),
            if (pending) Text('صورتك بانتظار المراجعة، ولا يراها غيرك الآن', textAlign: TextAlign.center, style: TextStyle(color: tone, fontWeight: FontWeight.w700, fontSize: 13)),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  if (a.roleName.isNotEmpty) a.roleName,
                  if (a.signedIn) '#${myNumber(a.uid)}',
                  if (since > 0) 'في المنتدى منذ ${DateTime.fromMillisecondsSinceEpoch(since).year}/${DateTime.fromMillisecondsSinceEpoch(since).month}' else 'معنا منذ ${DateTime.fromMillisecondsSinceEpoch(st.firstOpen).year}/${DateTime.fromMillisecondsSinceEpoch(st.firstOpen).month}',
                ].join(' · '),
                textAlign: TextAlign.center,
                style: TextStyle(color: mutedOf(context), fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
            ),
            if ('${me['bio'] ?? ''}'.isNotEmpty)
              Padding(padding: const EdgeInsets.fromLTRB(30, 8, 30, 0), child: Text('${me['bio']}', textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), height: 1.6))),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: a.complete
                  ? Row(children: [
                      Expanded(child: SoftButton(label: 'حرّر اسمك', icon: CupertinoIcons.pencil, height: 50, onTap: _name)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: SoftButton(
                              label: 'راسل الإدارة',
                              icon: CupertinoIcons.envelope,
                              soft: true,
                              height: 50,
                              onTap: () => pushOver(context, ChatPage(uid: a.uid, title: 'مراسلة الإدارة', asStaff: false)))),
                    ])
                  : SoftButton(label: 'ادخل بحسابك', icon: CupertinoIcons.square_arrow_left, onTap: () => ensureAccount(context, why: 'ادخل بحسابك لتكون لك صفحة باسمك، وتكتب في المنتدى.').then((_) => Forum.I.refreshMe())),
            ),
            const SizedBox(height: 16),
            _figures(context, [
              (span(st.listenSecs).isEmpty ? '0' : _short(st.listenSecs), 'استماع'),
              (fig(st.heard.length), 'درس أتممته'),
              (fig(heardDays), 'يوم استماع'),
              (fig(st.streak), 'أيام متتالية'),
            ]),
            const SizedBox(height: 10),
            _figures(context, [
              (fig((me['live'] as num?)?.toInt() ?? 0), 'رسالة في المنتدى'),
              (fig(More.I.follows.length), 'شيخًا أتابعه'),
              (fig(st.notes.length), 'ملاحظة'),
              (fig(st.favSeries.length + st.favLessons.length), 'في المفضلة'),
            ], soft: true),
            const SizedBox(height: 14),
            _week(context),
            const SizedBox(height: 14),
            SizedBox(
              height: 52,
              child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
                if (a.signedIn)
                  _chip(context, CupertinoIcons.doc_on_doc, 'رقمي ${myNumber(a.uid)}', () {
                    Clipboard.setData(ClipboardData(text: myNumber(a.uid)));
                    toast(context, 'نُسخ رقمك');
                  }),
                _chip(context, CupertinoIcons.heart_fill, 'المفضلة ${fig(st.favSeries.length + st.favLessons.length)}', () => push(context, const FavoritesPage())),
                _chip(context, CupertinoIcons.pencil_outline, 'ملاحظاتي ${fig(st.notes.length)}', () => push(context, const NotesPage())),
                _chip(context, CupertinoIcons.arrow_down_circle, 'التنزيلات ${fig(Downloads.I.items.length)}', () => push(context, const DownloadsPage())),
                if (a.signedIn) _chip(context, CupertinoIcons.tray_arrow_down, 'بلاغاتي وأسئلتي', () => push(context, const MyRepliesPage())),
                if (a.signedIn) _chip(context, CupertinoIcons.text_quote, 'نبذة عني', _bio),
              ]),
            ),
            if (a.signedIn)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Row(children: [
                  Icon(CupertinoIcons.checkmark_circle, size: 18, color: mutedOf(context)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(a.email, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr, textAlign: TextAlign.right, style: TextStyle(color: mutedOf(context)))),
                  TextButton(
                    onPressed: () async {
                      if (await confirm(context, 'تسجيل الخروج', 'تخرج من حسابك في هذا الجهاز، وتبقى مفضلتك وملاحظاتك فيه.', yes: 'خروج')) await a.signOut();
                    },
                    child: Text('خروج', style: TextStyle(color: mutedOf(context))),
                  ),
                ]),
              ),
            const SizedBox(height: 8),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: LensTabs(items: const ['المفضلة', 'ملاحظاتي', 'محفوظات المنتدى'], selected: _tab, onChanged: (i) => setState(() => _tab = i))),
            const SizedBox(height: 8),
            ..._tabBody(context),
          ]),
        );
      },
    );
  }

  String _short(int sec) {
    final h = sec ~/ 3600, m = (sec % 3600) ~/ 60;
    return h > 0 ? '$h س $m د' : '$m د';
  }

  List<Widget> _tabBody(BuildContext context) {
    final st = Store.I;
    if (_tab == 0) {
      final l = st.favLessons.entries.toList();
      if (l.isEmpty) return [const Padding(padding: EdgeInsets.only(top: 30), child: Nothing(CupertinoIcons.heart, 'لم تضف درسًا إلى المفضلة بعد.'))];
      return [
        for (final e in l.take(60))
          ListTile(
            leading: Icon(CupertinoIcons.heart_fill, color: toneOf(context)),
            title: Text('${e.value['t'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => playKept(context, e.key, e.value),
          ),
      ];
    }
    if (_tab == 1) {
      if (st.notes.isEmpty) return [const Padding(padding: EdgeInsets.only(top: 30), child: Nothing(CupertinoIcons.pencil_outline, 'اكتب فائدة عند دقيقتها وأنت تسمع، فتظهر هنا.'))];
      return [
        for (final n in st.notes.take(60))
          ListTile(
            leading: Icon(CupertinoIcons.pencil_outline, color: toneOf(context)),
            title: Text('${n['text'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis),
            subtitle: Text('${n['t'] ?? ''} · ${clock((n['pos'] as num? ?? 0).toInt())}', maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => playKept(context, (n['src'] as num).toInt(), n, at: (n['pos'] as num? ?? 0).toInt()),
          ),
      ];
    }
    final saved = [for (final v in Forum.I.saved.values) FMsg(v)]..sort((a, b) => b.id.compareTo(a.id));
    if (saved.isEmpty) return [const Padding(padding: EdgeInsets.only(top: 30), child: Nothing(CupertinoIcons.bookmark, 'اضغط مطوّلًا على رسالة في المنتدى ثم «احفظها عندي».'))];
    return [
      for (final m in saved)
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: FCard(m, onLong: () => Forum.I.toggleSave(m), onReply: () {}, onWho: () => personSheet(context, m.uid, m.name, m.ph))),
    ];
  }

  Widget _figures(BuildContext c, List<(String, String)> items, {bool soft = false}) {
    final dark = isDark(c);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: soft ? (dark ? Colors.white.withValues(alpha: .05) : const Color(0xFFF1ECE3)) : null,
        borderRadius: BorderRadius.circular(26),
        border: soft ? null : Border.all(color: mutedOf(c).withValues(alpha: .25)),
      ),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) Container(width: 1, height: 34, color: mutedOf(c).withValues(alpha: .2)),
          Expanded(
            child: Column(children: [
              FittedBox(child: Text(items[i].$1, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800))),
              const SizedBox(height: 2),
              Text(items[i].$2, textAlign: TextAlign.center, style: TextStyle(color: mutedOf(c), fontSize: 12)),
            ]),
          ),
        ],
      ]),
    );
  }

  /// The last seven days of listening as small bars.
  Widget _week(BuildContext c) {
    const names = ['إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
    final now = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) now.subtract(Duration(days: i))];
    final vals = [for (final d in days) Store.I.days[Store.dayKey(d)] ?? 0];
    final top = vals.fold<int>(1, (a, b) => b > a ? b : a);
    return Sheet(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Text('استماعك هذا الأسبوع', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
          const Spacer(),
          Text(_short(vals.fold(0, (a, b) => a + b)), style: TextStyle(color: toneOf(c), fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 96,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    height: 6 + 66 * vals[i] / top,
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(color: i == 6 ? kGoldDeep : kGold.withValues(alpha: vals[i] > 0 ? .75 : .2), borderRadius: BorderRadius.circular(8)),
                  ),
                  const SizedBox(height: 6),
                  Text(names[days[i].weekday - 1], style: TextStyle(fontSize: 10.5, color: mutedOf(c))),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _chip(BuildContext c, IconData i, String t, VoidCallback onTap) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: isDark(c) ? Colors.white.withValues(alpha: .07) : const Color(0xFFEDE5D6),
          borderRadius: BorderRadius.circular(26),
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(i, size: 19, color: toneOf(c)),
                const SizedBox(width: 8),
                Text(t, style: TextStyle(color: toneOf(c), fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );
}
