import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../services/player.dart';
import '../services/store.dart';
import 'kit.dart';
import 'parts.dart';
import 'series_page.dart';

/// What he marked with the star: series and single lessons.
class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});
  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  int _tab = 0;

  Future<void> _playLesson(int src, Map<String, dynamic> m) async {
    final s = Library.I.byId[(m['sid'] as num).toInt()];
    if (s == null) return;
    try {
      final all = await Library.I.lessonsOfSeries(s.sid);
      final l = all.firstWhere((x) => x.src == src, orElse: () => all.first);
      if (!mounted) return;
      if (!l.playable) {
        toast(context, 'هذا الدرس يُضاف إلى التطبيق قريبًا.');
      } else {
        await Player.I.open(s, all, l);
      }
    } catch (_) {
      if (mounted) toast(context, 'تأكد من اتصال الشبكة', bad: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المفضلة')),
        body: ListenableBuilder(
          listenable: Store.I,
          builder: (context, _) {
            final series = Store.I.favSeries.map((id) => Library.I.byId[id]).whereType<Series>().toList();
            final lessons = Store.I.favLessons.entries.toList().reversed.toList();
            return ListView(
              padding: EdgeInsets.only(bottom: barRoom(context)),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                  child: LensTabs(items: const ['السلاسل', 'الدروس'], selected: _tab, onChanged: (i) => setState(() => _tab = i)),
                ),
                if (_tab == 0)
                  series.isEmpty
                      ? const SizedBox(height: 320, child: Nothing(CupertinoIcons.star, 'لم تضع النجمة على سلسلة بعد.\nافتح أي سلسلة واضغط النجمة في أعلاها.'))
                      : RowsCard(children: [for (final s in series) SeriesTile(s)])
                else
                  lessons.isEmpty
                      ? const SizedBox(height: 320, child: Nothing(CupertinoIcons.star, 'لم تضع النجمة على درس بعد.\nاضغط مطوّلًا على أي درس ثم اختر «إضافة إلى المفضلة».'))
                      : RowsCard(indent: 62, children: [
                          for (final e in lessons)
                            InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _playLesson(e.key, e.value);
                              },
                              onLongPress: () {
                                final s = Library.I.byId[(e.value['sid'] as num).toInt()];
                                if (s != null) push(context, SeriesPage(s));
                              },
                              child: Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 6, 12),
                                child: Row(children: [
                                  SizedBox(width: 36, height: 36, child: Icon(CupertinoIcons.play_fill, size: 17, color: mutedOf(context))),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text('${e.value['t'] ?? 'درس'}',
                                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.5)),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(CupertinoIcons.star_fill, size: 20, color: kGold),
                                    onPressed: () => Store.I.toggleLesson(e.key, 0, null, null, ''),
                                  ),
                                ]),
                              ),
                            ),
                        ]),
              ],
            );
          },
        ),
      );
}
