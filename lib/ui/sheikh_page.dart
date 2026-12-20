import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../data/api.dart';
import '../services/live.dart';
import 'live_studio.dart';
import '../services/more.dart';
import '../services/account.dart';
import 'live_room.dart';
import 'reports.dart';
import 'kit.dart';
import 'parts.dart';

/// One sheikh: his name, how much of his is here, and his series.
class SheikhPage extends StatefulWidget {
  final Sheikh s;
  const SheikhPage(this.s, {super.key});
  @override
  State<SheikhPage> createState() => _SheikhPageState();
}

class _SheikhPageState extends State<SheikhPage> {
  final _q = TextEditingController();
  int _order = 0; // 0 most lessons, 1 newest, 2 by name
  Map<String, dynamic> _info = const {};

  @override
  void initState() {
    super.initState();
    // one small request: followers, whether he broadcasts now, whether he can be asked
    More.I.sheikh(widget.s.name).then((j) {
      if (mounted) setState(() => _info = j);
    });
  }

  Widget _people() {
    final s = widget.s;
    final followers = (_info['followers'] as num?)?.toInt() ?? 0;
    final live = _info['live'] as Map?;
    final canAsk = '${_info['host'] ?? ''}'.isNotEmpty;
    return ListenableBuilder(
      listenable: More.I,
      builder: (context, _) {
        final on = More.I.following(s.name);
        return Column(children: [
          const SizedBox(height: 6),
          Text(followers == 0 ? 'كن أول متابعيه' : '${fig(followers)} متابعًا', style: TextStyle(color: mutedOf(context), fontSize: 13.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(
                child: SoftButton(
                  label: on ? 'تتابعه' : 'تابِع',
                  icon: on ? CupertinoIcons.bell_fill : CupertinoIcons.bell,
                  soft: on,
                  height: 46,
                  onTap: () async {
                    final n = await More.I.follow(s.name, !on);
                    if (!mounted) return;
                    if (n != null) setState(() => _info = {..._info, 'followers': n});
                    toast(context, !on ? 'تتابعه الآن: يصلك إشعار حين يبث' : 'ألغيت المتابعة');
                  },
                ),
              ),
              if (canAsk) ...[
                const SizedBox(width: 10),
                Expanded(child: SoftButton(label: 'اسأل الشيخ', icon: CupertinoIcons.question_circle_fill, soft: true, height: 46, onTap: () => askSheikh(context, s.name, key: '${_info['key'] ?? ''}'))),
              ],
            ]),
          ),
          if ('${_info['bio'] ?? ''}'.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text('${_info['bio']}', textAlign: TextAlign.center, style: TextStyle(color: mutedOf(context), fontSize: 14, height: 1.8)),
            ),
          if (Account.I.isStaff)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(children: [
                Expanded(
                  child: SoftButton(
                    label: 'معلومات الشيخ',
                    icon: CupertinoIcons.pencil,
                    soft: true,
                    height: 42,
                    onTap: () async {
                      final t = await askText(context, 'معلومات عن ${s.name}', initial: '${_info['bio'] ?? ''}', hint: 'نبذة يراها الناس في صفحته', lines: 6);
                      if (t == null || !mounted) return;
                      final j = await More.I.call('sheikh/set', {'name': s.name, 'bio': t.trim()});
                      if (!mounted) return;
                      if (j['error'] != null) return toast(context, '${j['error']}', bad: true);
                      setState(() => _info = {..._info, 'bio': t.trim()});
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: SoftButton(label: 'ملاحظتي الخاصة', icon: CupertinoIcons.lock_fill, soft: true, height: 42, onTap: () => privateNote(context, s.name))),
              ]),
            ),
          if (live != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SoftButton(
                label: 'يبث الآن: ${live['title']}',
                icon: CupertinoIcons.dot_radiowaves_left_right,
                color: kRed,
                height: 48,
                onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => LiveRoomPage(id: '${live['id']}'))),
              ),
            ),
        ]);
      },
    );
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final words = plain(_q.text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final list = s.series.where((x) => words.every(x.key.contains)).toList();
    if (_order == 1) list.sort((a, b) => b.newest.compareTo(a.newest));
    if (_order == 2) list.sort((a, b) => a.name.compareTo(b.name));
    final total = s.series.fold<int>(0, (a, x) => a + x.length);
    return Scaffold(
      appBar: AppBar(),
      body: ListView(
        padding: EdgeInsets.only(bottom: barRoom(context)),
        children: [
          const SizedBox(height: 4),
          Center(child: NameCircle(s.short, size: 92)),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Text(s.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.5)),
          ),
          _people(),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              _Figure(fig(s.series.length), 'سلسلة'),
              const SizedBox(width: 10),
              _Figure(fig(s.lessons), 'درس'),
              const SizedBox(width: 10),
              _Figure(total >= 3600 ? fig(total ~/ 3600) : '${total ~/ 60}', total >= 3600 ? 'ساعة' : 'دقيقة'),
            ]),
          ),
          if (s.series.length > 6) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: SearchPill(controller: _q, hint: 'ابحث في سلاسل الشيخ', autofocus: false, onChanged: (_) => setState(() {})),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: LensTabs(items: const ['الأكثر دروسًا', 'الأحدث', 'بالاسم'], selected: _order, onChanged: (i) => setState(() => _order = i)),
            ),
          ],
          // what he recorded or put up from inside the app, kept apart from the channel's lessons and marked
          ListenableBuilder(
            listenable: Lives.I,
            builder: (context, _) {
              final mine = Lives.I.pastOf(s.name);
              if (mine.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 10, 16, 0),
                    child: Row(children: [
                      Icon(CupertinoIcons.dot_radiowaves_left_right, size: 18, color: toneOf(context)),
                      const SizedBox(width: 6),
                      Text('من داخل التطبيق', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: toneOf(context))),
                      const Spacer(),
                      Text('${mine.length}', style: TextStyle(color: mutedOf(context), fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  ...liveGroups(context, mine),
                ]),
              );
            },
          ),
          const SizedBox(height: 16),
          if (list.isEmpty)
            const SizedBox(height: 200, child: Nothing(CupertinoIcons.search, 'لا توجد سلسلة بهذا الاسم.'))
          else
            RowsCard(children: [for (final x in list) SeriesTile(x, showSheikh: false)]),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String n, label;
  const _Figure(this.n, this.label);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(22)),
          child: Column(children: [
            Text(n, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: toneOf(context), height: 1.2)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
          ]),
        ),
      );
}
