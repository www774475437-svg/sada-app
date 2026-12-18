import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../services/player.dart';
import 'assistant.dart';
import 'kit.dart';
import 'parts.dart';
import 'series_page.dart';

/// One box that finds sheikhs, series and single lessons.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _q = TextEditingController();
  Timer? _wait;
  List<Lesson> _lessons = [];
  bool _asking = false;
  String _asked = '';

  @override
  void dispose() {
    _wait?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _changed(String v) {
    setState(() {});
    _wait?.cancel();
    final q = v.trim();
    if (q.length < 3) {
      setState(() {
        _lessons = [];
        _asking = false;
      });
      return;
    }
    setState(() => _asking = true);
    _wait = Timer(const Duration(milliseconds: 550), () async {
      _asked = q;
      List<Lesson> got = const [];
      try {
        got = await Library.I.findLessons(q);
      } catch (_) {}
      if (!mounted || _asked != q) return;
      setState(() {
        _lessons = got;
        _asking = false;
      });
    });
  }

  Future<void> _open(Lesson l) async {
    final s = Library.I.byId[l.sid];
    if (s == null) return;
    if (!l.playable) {
      toast(context, 'هذا الدرس يُضاف إلى التطبيق قريبًا.');
      return;
    }
    try {
      final all = await Library.I.lessonsOfSeries(s.sid);
      await Player.I.open(s, all, all.firstWhere((x) => x.src == l.src, orElse: () => l));
    } catch (_) {
      if (mounted) toast(context, 'تأكد من اتصال الشبكة', bad: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim();
    final sheikhs = Library.I.findSheikhs(q);
    final series = Library.I.findSeries(q);
    final empty = q.length >= 2 && sheikhs.isEmpty && series.isEmpty && _lessons.isEmpty && !_asking;
    return Scaffold(
      appBar: AppBar(title: const Text('البحث')),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(bottom: barRoom(context)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: SearchPill(controller: _q, hint: 'شيخ، سلسلة، أو عنوان درس', onChanged: _changed),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Sheet(
              margin: EdgeInsets.zero,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              onTap: () => pushOver(context, AssistantPage(first: q.length >= 3 ? q : '')),
              child: Row(children: [
                const IconSquare(CupertinoIcons.lightbulb_fill, color: Color(0xFFFFB300), size: 38),
                const SizedBox(width: 12),
                Expanded(child: Text(q.length >= 3 ? 'اسأل المساعد عن «$q»' : 'اسأل المساعد بكلامك', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context)),
              ]),
            ),
          ),
          if (q.length < 2)
            const SizedBox(height: 320, child: Nothing(CupertinoIcons.search, 'اكتب اسم شيخ أو كتاب أو موضوع.'))
          else if (empty)
            const SizedBox(height: 320, child: Nothing(CupertinoIcons.search, 'لم نجد ما يطابق بحثك.\nجرّب كلمة أخرى أو أقصر.'))
          else ...[
            if (sheikhs.isNotEmpty) ...[
              const SectionHead('المشايخ'),
              RowsCard(children: [for (final s in sheikhs.take(6)) SheikhTile(s)]),
            ],
            if (series.isNotEmpty) ...[
              const SectionHead('السلاسل'),
              RowsCard(children: [for (final s in series.take(30)) SeriesTile(s)]),
            ],
            if (_asking)
              const Padding(padding: EdgeInsets.all(30), child: Waiting())
            else if (_lessons.isNotEmpty) ...[
              const SectionHead('الدروس'),
              RowsCard(indent: 62, children: [
                for (final l in _lessons)
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _open(l);
                    },
                    onLongPress: () {
                      final s = Library.I.byId[l.sid];
                      if (s != null) push(context, SeriesPage(s));
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(children: [
                        SizedBox(width: 36, height: 36, child: Icon(l.playable ? CupertinoIcons.play_fill : CupertinoIcons.clock, size: 17, color: mutedOf(context))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l.title.isEmpty ? 'درس' : l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.5)),
                            const SizedBox(height: 2),
                            Text([Library.I.byId[l.sid]?.who ?? '', if (l.length.isNotEmpty) l.length].where((x) => x.isNotEmpty).join(' · '),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
                          ]),
                        ),
                      ]),
                    ),
                  ),
              ]),
            ],
          ],
        ],
      ),
    );
  }
}
