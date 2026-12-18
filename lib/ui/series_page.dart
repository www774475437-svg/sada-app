import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../services/player.dart';
import '../services/store.dart';
import 'kit.dart';
import 'parts.dart';
import 'sheikh_page.dart';

/// One series: its name and sheikh, then its lessons in their order.
class SeriesPage extends StatefulWidget {
  final Series s;
  const SeriesPage(this.s, {super.key});
  @override
  State<SeriesPage> createState() => _SeriesPageState();
}

class _SeriesPageState extends State<SeriesPage> {
  List<Lesson>? _all;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final l = await Library.I.lessonsOfSeries(widget.s.sid);
      if (mounted) setState(() => _all = l);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _play(Lesson l) {
    if (!l.playable) {
      openLink(context, l.telegram);
      return;
    }
    final p = Player.I;
    if (p.current?.src == l.src) {
      p.toggle();
      return;
    }
    p.open(widget.s, _all!, l);
  }

  void _playAll() {
    final all = _all;
    if (all == null) return;
    final can = all.where((l) => l.playable).toList();
    if (can.isEmpty) {
      toast(context, 'دروس هذه السلسلة تُفتح في تيليجرام.', bad: true);
      return;
    }
    // where he stopped in this series, or its first lesson he has not finished
    final r = Store.I.recent.where((x) => x['sid'] == widget.s.sid).toList();
    Lesson first = can.firstWhere((l) => !Store.I.heard.contains(l.src), orElse: () => can.first);
    if (r.isNotEmpty) {
      final src = (r.first['src'] as num).toInt();
      first = can.firstWhere((l) => l.src == src, orElse: () => first);
    }
    Player.I.open(widget.s, all, first);
  }

  void _menu(Lesson l, Offset at) async {
    final fav = Store.I.favLessons.containsKey(l.src);
    final v = await showGlassMenu<int>(context, at, [
      MenuItem(1, fav ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة', fav ? CupertinoIcons.star_slash : CupertinoIcons.star),
      const MenuItem(2, 'مشاركة الدرس', CupertinoIcons.share),
      const MenuItem(3, 'فتح في تيليجرام', CupertinoIcons.paperplane),
    ]);
    if (!mounted || v == null) return;
    if (v == 1) {
      final on = Store.I.toggleLesson(l.src, l.sid, l.number, l.msg, l.number != null ? '${widget.s.name} - الدرس ${l.number}' : l.title);
      toast(context, on ? 'أُضيف إلى المفضلة' : 'أُزيل من المفضلة');
    } else if (v == 2) {
      Share.share('${l.number != null ? '${widget.s.name} - الدرس ${l.number}' : l.title}\n${widget.s.who}\n${l.telegram}');
    } else {
      openLink(context, l.telegram);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final tone = toneOf(context);
    final all = _all;
    return Scaffold(
      appBar: AppBar(
        actions: [
          ListenableBuilder(
            listenable: Store.I,
            builder: (_, __) {
              final on = Store.I.favSeries.contains(s.sid);
              return IconButton(
                tooltip: 'المفضلة',
                icon: Icon(on ? CupertinoIcons.star_fill : CupertinoIcons.star, color: on ? kGold : inkOf(context)),
                onPressed: () {
                  HapticFeedback.selectionClick();
                  final now = Store.I.toggleSeries(s.sid);
                  toast(context, now ? 'أُضيفت السلسلة إلى المفضلة' : 'أُزيلت من المفضلة');
                },
              );
            },
          ),
          IconButton(
            tooltip: 'مشاركة',
            icon: const Icon(CupertinoIcons.share),
            onPressed: () => Share.share('${s.name}\n${s.who}\n${lessonsOf(s.n)}\nمؤسسة صدى السلفية\nhttps://t.me/$kSortedChannel'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([Player.I, Store.I]),
        builder: (context, _) {
          final cur = Player.I.current;
          return ListView(
            padding: EdgeInsets.only(bottom: barRoom(context)),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SeriesMark(s, size: 84),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.5)),
                      if (s.who.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: Library.I.byName[s.who] == null ? null : () => push(context, SheikhPage(Library.I.byName[s.who]!)),
                          child: Text(s.who, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: tone, height: 1.5)),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text([lessonsOf(s.n), if (s.length > 0) span(s.length)].join(' · '), style: TextStyle(fontSize: 13, color: mutedOf(context))),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
                child: SoftButton(
                  label: Store.I.recent.any((r) => r['sid'] == s.sid) ? 'تابع الاستماع' : 'استمع من البداية',
                  icon: CupertinoIcons.play_fill,
                  onTap: all == null ? null : _playAll,
                ),
              ),
              if (all == null)
                SizedBox(height: 260, child: Waiting(failed: _failed, onRetry: _load))
              else if (all.isEmpty)
                const SizedBox(height: 260, child: Nothing(CupertinoIcons.waveform, 'لم تُضف دروس هذه السلسلة بعد.'))
              else ...[
                if (all.any((l) => !l.playable))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    child: Text('الدروس التي عليها علامة تيليجرام لم تُرتَّب بعد، وتُفتح من قناة المؤسسة.',
                        style: TextStyle(fontSize: 12.5, height: 1.6, color: mutedOf(context))),
                  ),
                const SizedBox(height: 10),
                RowsCard(indent: 62, children: [
                  for (final l in all) _row(l, cur?.src == l.src),
                ]),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _row(Lesson l, bool on) {
    final tone = toneOf(context);
    final heard = Store.I.heard.contains(l.src);
    final place = Store.I.places[l.src] ?? 0;
    final sub = <String>[if (l.length.isNotEmpty) l.length, if (l.day.isNotEmpty) l.day, if (place > 20 && !heard && !on) 'وقفت عند ${clock(place)}'];
    final name = l.label(widget.s.name);
    return Builder(
      builder: (ctx) => InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          _play(l);
        },
        onLongPress: () {
          final box = ctx.findRenderObject() as RenderBox;
          _menu(l, box.localToGlobal(Offset(box.size.width / 2, box.size.height / 2)));
        },
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 6, 12),
          child: Row(children: [
            SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: on
                    ? Bars(moving: Player.I.playing, color: tone)
                    : !l.playable
                        ? Icon(CupertinoIcons.paperplane, size: 19, color: mutedOf(context))
                        : heard
                            ? const Icon(CupertinoIcons.checkmark_alt, size: 20, color: kGreen)
                            : Icon(CupertinoIcons.play_fill, size: 17, color: mutedOf(context)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600, color: on ? tone : null, height: 1.45)),
                if (sub.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(sub.join(' · '), style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
                ],
              ]),
            ),
            Builder(
              builder: (bctx) => IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(CupertinoIcons.ellipsis, size: 20, color: mutedOf(context)),
                onPressed: () {
                  final box = bctx.findRenderObject() as RenderBox;
                  _menu(l, box.localToGlobal(Offset(box.size.width / 2, box.size.height)));
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
