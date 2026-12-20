import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/api.dart';
import '../services/player.dart';
import 'kit.dart';
import 'parts.dart';

const kPrivacy = <(String, String)>[
  ('ما هذا التطبيق', 'تطبيق مؤسسة صدى السلفية يعرض دروس المشايخ الصوتية مرتبة، وهي الدروس المنشورة في قناة المؤسسة على تيليجرام. الاستماع والبحث لا يحتاجان حسابًا.'),
  ('ما نحفظه في جهازك', 'المفضلة، وقوائمك، وملاحظاتك، والدروس التي نزّلتها، وسجل ما استمعت إليه وموضع توقفك، والمظهر الذي اخترته، ومن حجبتهم في المنتدى. هذه تبقى في جهازك ولا تُرسل إلينا.'),
  ('الحساب', 'إن سجّلت الدخول بحساب أبل أو جوجل لتكتب في الرسائل أو المنتدى، نحفظ اسمك الذي كتبته وبريد حسابك ومعرّف الحساب. لا نأخذ كلمة مرورك، ولا نطّلع عليها.'),
  ('الرسائل والمنتدى', 'ما تكتبه إلى الإدارة يراه مشرفو المؤسسة ليردّوا عليك. وما تكتبه في المنتدى يظهر باسمك لكل من يفتح المنتدى. يحق للمشرفين حذف ما يخالف الأدب.'),
  ('أرقام الاستعمال', 'نعدّ عدد مرات فتح التطبيق وتشغيل الدروس عدًّا مجمّعًا بلا اسم ولا معرّف، لنعرف الدروس الأكثر استماعًا.'),
  ('المساعد', 'ما تكتبه للمساعد يُرسل إلى خادم المؤسسة ليجيبك، ولا يُحفظ معه اسمك ولا حسابك.'),
  ('ما لا نفعله', 'لا إعلانات في التطبيق، ولا نبيع بياناتك، ولا نشاركها مع أحد، ولا نتتبّعك خارج التطبيق.'),
  ('حذف حسابك', 'من صفحة «المزيد» ثم «حذف الحساب»: يُحذف اسمك وبريدك ورسائلك إلى الإدارة نهائيًا.'),
  ('التواصل', 'لأي سؤال عن الخصوصية راسل المطوّر من «تواصل مع المطوّر» في صفحة «المزيد».'),
];

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('سياسة الخصوصية')),
        body: ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
          for (final p in kPrivacy)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Sheet(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.$1, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: toneOf(context))),
                  const SizedBox(height: 6),
                  Text(p.$2, style: const TextStyle(fontSize: 14.8, height: 1.85, fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
        ]),
      );
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('عن التطبيق')),
        body: ListView(padding: const EdgeInsets.only(top: 14, bottom: 40), children: [
          Center(
            child: Container(
              width: 118,
              height: 118,
              decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 26, offset: const Offset(0, 10))]),
              clipBehavior: Clip.antiAlias,
              child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 18),
          const Center(child: Text('مؤسسة صدى السلفية', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800))),
          const SizedBox(height: 4),
          Center(child: Text('لإنتاج الدروس العلمية', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: mutedOf(context)))),
          const SizedBox(height: 20),
          const Sheet(
            child: Text(
                'يجمع التطبيق دروس المشايخ التي تنشرها مؤسسة صدى السلفية، مرتبة شيخًا شيخًا وسلسلة سلسلة، بعنوان كل درس ورقمه ومدته.\n\n'
                'تستمع والشاشة مطفأة، وتتابع من حيث وقفت، وتضع النجمة على ما تحب، وتبحث باسم الشيخ أو الكتاب أو عنوان الدرس.',
                style: TextStyle(fontSize: 15, height: 1.9, fontWeight: FontWeight.w500)),
          ),
          GroupCard(title: 'المصدر', children: [
            GroupTile(icon: CupertinoIcons.paperplane_fill, title: 'قناة المؤسسة', subtitle: 't.me/$kSourceChannel', onTap: () => openLink(context, 'https://t.me/$kSourceChannel')),
            GroupTile(icon: CupertinoIcons.square_list_fill, title: 'القناة المرتبة', subtitle: 't.me/$kSortedChannel', onTap: () => openLink(context, 'https://t.me/$kSortedChannel')),
          ]),
          GroupCard(title: 'المطوّر', children: [
            GroupTile(icon: CupertinoIcons.chat_bubble_text_fill, title: 'أبو عبد الرحمن الأثري', subtitle: 'تواصل مع المطوّر', onTap: () => openLink(context, 'https://t.me/alhsaar4')),
          ]),
        ]),
      );
}

/// Figures of the library and of the app's use, for the supervisors.
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  Map<String, dynamic>? _m;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    final m = await Library.I.stats();
    if (!mounted) return;
    setState(() {
      _m = m;
      _failed = m == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = _m;
    return Scaffold(
      appBar: AppBar(title: const Text('الإحصائيات')),
      body: m == null
          ? Waiting(failed: _failed, onRetry: _load)
          : RefreshIndicator(
              color: toneOf(context),
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.only(top: 8, bottom: 40), children: [
                StatGrid(title: 'اليوم', items: [
                  ('فتح التطبيق', '${m['opensToday'] ?? 0}', CupertinoIcons.device_phone_portrait),
                  ('تشغيل الدروس', '${m['playsToday'] ?? 0}', CupertinoIcons.play_fill),
                  ('عمليات البحث', '${m['searchToday'] ?? 0}', CupertinoIcons.search),
                ]),
                StatGrid(title: 'منذ البداية', items: [
                  ('فتح التطبيق', '${m['opens'] ?? 0}', CupertinoIcons.device_phone_portrait),
                  ('تشغيل الدروس', '${m['plays'] ?? 0}', CupertinoIcons.play_fill),
                ]),
                if (m['week'] is List) _Week(m['week'] as List),
                StatGrid(title: 'البث المباشر', items: [
                  ('بثًّا مسجّلًا', fig((m['lives'] as num?)?.toInt() ?? 0), CupertinoIcons.dot_radiowaves_left_right),
                  ('ساعات البث', '${(((m['liveSecs'] as num?) ?? 0) / 3600).toStringAsFixed(1)}', CupertinoIcons.time),
                  ('حضورًا', fig((m['liveSeen'] as num?)?.toInt() ?? 0), CupertinoIcons.person_3_fill),
                  ('مشايخ البث', fig((m['hosts'] as num?)?.toInt() ?? 0), CupertinoIcons.mic_fill),
                ]),
                StatGrid(title: 'التفاعل', items: [
                  ('متابعات المشايخ', fig((m['follows'] as num?)?.toInt() ?? 0), CupertinoIcons.bell_fill),
                  ('أسئلة للمشايخ', '${fig((m['answered'] as num?)?.toInt() ?? 0)} / ${fig((m['questions'] as num?)?.toInt() ?? 0)}', CupertinoIcons.lock_fill),
                  ('بلاغات تنتظر', fig((m['reportsOpen'] as num?)?.toInt() ?? 0), CupertinoIcons.flag_fill),
                  ('دروس موثّقة', fig((m['verified'] as num?)?.toInt() ?? 0), CupertinoIcons.checkmark_seal_fill),
                ]),
                if ((m['topFollowed'] as List?)?.isNotEmpty ?? false) ...[
                  const SectionHead('الأكثر متابعة'),
                  RowsCard(children: [
                    for (final t in (m['topFollowed'] as List))
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(children: [
                          NameCircle('${t[0]}', size: 32),
                          const SizedBox(width: 12),
                          Expanded(child: Text('${t[0]}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                          Text('${fig((t[1] as num).toInt())} متابعًا', style: TextStyle(color: toneOf(context), fontWeight: FontWeight.w700, fontSize: 13)),
                        ]),
                      ),
                  ]),
                ],
                StatGrid(title: 'المكتبة', items: [
                  ('الدروس', '${m['lessons'] ?? 0}', CupertinoIcons.waveform),
                  ('المرتّب منها', '${m['pub'] ?? 0}', CupertinoIcons.checkmark_alt),
                  ('السلاسل', '${m['series'] ?? 0}', CupertinoIcons.square_stack_3d_up),
                  ('المشايخ', '${m['sheikhs'] ?? 0}', CupertinoIcons.mic),
                ]),
                if ((m['top'] as List?)?.isNotEmpty ?? false) ...[
                  const SectionHead('الأكثر استماعًا'),
                  RowsCard(indent: 62, children: [
                    for (final t in (m['top'] as List))
                      InkWell(
                        onTap: () async {
                          final s = Library.I.byId[(t[3] as num).toInt()];
                          if (s == null) return;
                          final all = await Library.I.lessonsOfSeries(s.sid);
                          final l = all.where((x) => x.msg == (t[0] as num).toInt());
                          if (l.isNotEmpty) Player.I.open(s, all, l.first);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          child: Row(children: [
                            SizedBox(width: 36, child: Text('${t[1]}', textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: toneOf(context)))),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(Lesson(0, 0, null, null, '${t[2]}').title.isEmpty ? 'درس' : Lesson(0, 0, null, null, '${t[2]}').title,
                                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.5)),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ],
              ]),
            ),
    );
  }
}

/// White cells of figures under one heading.
class StatGrid extends StatelessWidget {
  final String title;
  final List<(String, String, IconData)> items;
  const StatGrid({super.key, required this.title, required this.items});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionHead(title),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(builder: (context, c) {
            final w = (c.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final it in items)
                Container(
                  width: w,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(22)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(it.$3, size: 20, color: mutedOf(context)),
                    const SizedBox(height: 8),
                    Text(it.$2, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: toneOf(context), height: 1.2)),
                    const SizedBox(height: 2),
                    Text(it.$1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: mutedOf(context))),
                  ]),
                ),
            ]);
          }),
        ),
      ]);
}


/// The last seven days: lessons played and the app opened, in bars.
class _Week extends StatelessWidget {
  final List week;
  const _Week(this.week);
  @override
  Widget build(BuildContext context) {
    var top = 1;
    for (final d in week) {
      top = [top, (d[1] as num).toInt(), (d[2] as num).toInt()].reduce((a, b) => a > b ? a : b);
    }
    const days = ['إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
    final tone = toneOf(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionHead('الأيام السبعة'),
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          SizedBox(
            height: 130,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final d in week)
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Text(fig((d[1] as num).toInt()), style: TextStyle(fontSize: 10.5, color: mutedOf(context), fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Container(width: 9, height: 4 + 96 * (d[1] as num) / top, decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(4))),
                      const SizedBox(width: 3),
                      Container(width: 9, height: 4 + 96 * (d[2] as num) / top, decoration: BoxDecoration(color: tone.withValues(alpha: .3), borderRadius: BorderRadius.circular(4))),
                    ]),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 6),
          Row(children: [
            for (final d in week)
              Expanded(
                child: Text(days[DateTime.parse('${d[0]}').weekday - 1], textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: mutedOf(context))),
              ),
          ]),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 5),
            Text('تشغيل الدروس', style: TextStyle(fontSize: 12, color: mutedOf(context))),
            const SizedBox(width: 16),
            Container(width: 10, height: 10, decoration: BoxDecoration(color: tone.withValues(alpha: .3), borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 5),
            Text('فتح التطبيق', style: TextStyle(fontSize: 12, color: mutedOf(context))),
          ]),
        ]),
      ),
    ]);
  }
}
