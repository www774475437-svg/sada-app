import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/api.dart';
import 'kit.dart';
import 'parts.dart';

/// All the sheikhs, with a box to find one by name.
class SheikhsTab extends StatefulWidget {
  final ScrollController controller;
  const SheikhsTab({super.key, required this.controller});
  @override
  State<SheikhsTab> createState() => _SheikhsTabState();
}

class _SheikhsTabState extends State<SheikhsTab> {
  final _q = TextEditingController();
  int _order = 0;

  /// Sheikhs the supervisors added who have no lessons in the channel yet: they show too, with their pages.
  List<Sheikh> _extra = [];

  @override
  void initState() {
    super.initState();
    _loadExtra();
  }

  Future<void> _loadExtra() async {
    try {
      final r = await http.get(Uri.parse('$kApi/sheikhs/extra')).timeout(const Duration(seconds: 20));
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final have = {for (final s in Library.I.sheikhs) plain(s.name)};
      final out = [for (final m in (j['list'] as List? ?? const [])) Sheikh('${(m as Map)['name']}')].where((s) => s.name.length > 2 && !have.contains(plain(s.name))).toList();
      if (mounted) setState(() => _extra = out);
    } catch (_) {}
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Library.I,
        builder: (context, _) {
          final lib = Library.I;
          final top = MediaQuery.of(context).padding.top;
          final words = plain(_q.text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
          final have = {for (final s in lib.sheikhs) s.key};
          final list = [...lib.sheikhs, ..._extra.where((x) => !have.contains(x.key))].where((s) => words.every(s.key.contains)).toList();
          if (_order == 1) list.sort((a, b) => a.short.compareTo(b.short));
          if (_order == 2) list.sort((a, b) => b.newest.compareTo(a.newest));
          return ListView(
            controller: widget.controller,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: EdgeInsets.only(top: top, bottom: barRoom(context)),
            children: [
              const PageHead(title: 'المشايخ'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                child: SearchPill(controller: _q, hint: 'ابحث باسم الشيخ', autofocus: false, onChanged: (_) => setState(() {})),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: LensTabs(items: const ['الأكثر دروسًا', 'بالاسم', 'الأحدث'], selected: _order, onChanged: (i) => setState(() => _order = i)),
              ),
              if (!lib.ready)
                SizedBox(height: 320, child: Waiting(failed: lib.failed, onRetry: lib.refresh))
              else if (list.isEmpty)
                const SizedBox(height: 300, child: Nothing(CupertinoIcons.search, 'لا يوجد شيخ بهذا الاسم.'))
              else
                RowsCard(children: [for (final s in list) SheikhTile(s)]),
            ],
          );
        },
      );
}
