import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../services/downloads.dart';
import '../services/store.dart';
import 'favorites.dart';
import 'kit.dart';
import 'parts.dart';
import 'series_page.dart';

/// The listener's own shelf: what he starred, his lists, what he keeps on the phone, and his notes.
class LibraryTab extends StatelessWidget {
  final ScrollController controller;
  const LibraryTab({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: Listenable.merge([Store.I, Downloads.I, Library.I]),
      builder: (context, _) {
        final st = Store.I, dl = Downloads.I;
        final own = st.lists.keys.where((k) => k != Store.kLater).toList();
        final recent = st.recent.where((r) => Library.I.byId[(r['sid'] as num).toInt()] != null).toList();
        return ListView(
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: EdgeInsets.only(top: top, bottom: barRoom(context)),
          children: [
            const PageHead(title: 'مكتبتي'),
            GroupCard(children: [
              GroupTile(
                icon: CupertinoIcons.star_fill,
                title: 'المفضلة',
                subtitle: st.favSeries.isEmpty && st.favLessons.isEmpty
                    ? 'ما تضع عليه النجمة'
                    : [if (st.favSeries.isNotEmpty) seriesOf(st.favSeries.length), if (st.favLessons.isNotEmpty) lessonsOf(st.favLessons.length)].join(' · '),
                onTap: () => push(context, const FavoritesPage()),
              ),
              GroupTile(
                icon: CupertinoIcons.clock_fill,
                title: Store.kLater,
                subtitle: st.lists[Store.kLater]!.isEmpty ? 'دروس تريد سماعها في وقت آخر' : lessonsOf(st.lists[Store.kLater]!.length),
                onTap: () => push(context, const ListPage(Store.kLater)),
              ),
              GroupTile(
                icon: CupertinoIcons.arrow_down_circle_fill,
                title: 'التنزيلات',
                subtitle: dl.items.isEmpty ? 'دروس تسمعها بلا إنترنت' : '${lessonsOf(dl.items.length)} · ${Downloads.size(dl.bytes)}',
                onTap: () => push(context, const DownloadsPage()),
              ),
              GroupTile(
                icon: CupertinoIcons.pencil_circle_fill,
                title: 'ملاحظاتي',
                subtitle: st.notes.isEmpty ? 'ما تكتبه عند دقيقة من الدرس' : countOf(st.notes.length, 'ملاحظة واحدة', 'ملاحظتان', 'ملاحظات', 'ملاحظة'),
                onTap: () => push(context, const NotesPage()),
              ),
            ]),
            GroupCard(
              title: 'قوائمي',
              action: TopPill(
                icon: CupertinoIcons.add,
                label: 'قائمة جديدة',
                onTap: () async {
                  final n = await askText(context, 'اسم القائمة', hint: 'مثل: دروس العقيدة');
                  if (n == null || n.trim().isEmpty || !context.mounted) return;
                  if (!st.addList(n)) toast(context, 'عندك قائمة بهذا الاسم.', bad: true);
                },
              ),
              children: [
                if (own.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text('اجمع الدروس في قوائم بأسمائك: للحفظ، للمراجعة، دروس العقيدة.\nاضغط النقاط الثلاث بجانب أي درس ثم «إضافة إلى قائمة».',
                        style: TextStyle(fontSize: 13.5, height: 1.8, color: mutedOf(context))),
                  ),
                for (final name in own)
                  GroupTile(
                    icon: CupertinoIcons.list_bullet,
                    title: name,
                    subtitle: st.lists[name]!.isEmpty ? 'فارغة' : lessonsOf(st.lists[name]!.length),
                    onTap: () => push(context, ListPage(name)),
                  ),
              ],
            ),
            if (recent.isNotEmpty) ...[
              SectionHead('سجل الاستماع'),
              RowsCard(children: [
                for (final r in recent.take(8)) SeriesTile(Library.I.byId[(r['sid'] as num).toInt()]!),
              ]),
            ],
          ],
        );
      },
    );
  }
}

/// A row for a lesson kept by its few facts (in a list, in the downloads).
class _KeptRow extends StatelessWidget {
  final int src;
  final Map<String, dynamic> m;
  final String? sub;
  final Widget trailing;
  const _KeptRow(this.src, this.m, {this.sub, required this.trailing});
  @override
  Widget build(BuildContext context) {
    final s = Library.I.byId[(m['sid'] as num).toInt()];
    final line = [if (s != null && s.who.isNotEmpty) s.who, if (sub != null) sub!].join(' · ');
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        playKept(context, src, m);
      },
      onLongPress: s == null ? null : () => push(context, SeriesPage(s)),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 6, 11),
        child: Row(children: [
          LessonDot(playable: true, heard: Store.I.heard.contains(src), kept: Downloads.I.has(src)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m['t'] ?? 'درس'}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.5)),
              if (line.isNotEmpty) Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.3, color: mutedOf(context))),
            ]),
          ),
          trailing,
        ]),
      ),
    );
  }
}

/// One of his lists.
class ListPage extends StatelessWidget {
  final String name;
  const ListPage(this.name, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Store.I, Downloads.I]),
        builder: (context, _) {
          final l = Store.I.lists[name] ?? const [];
          final own = name != Store.kLater;
          return Scaffold(
            appBar: AppBar(title: Text(name), actions: [
              if (own || l.isNotEmpty)
                Builder(
                  builder: (bctx) => IconButton(
                    icon: const Icon(CupertinoIcons.ellipsis_circle),
                    onPressed: () async {
                      final box = bctx.findRenderObject() as RenderBox;
                      final v = await showGlassMenu<int>(context, box.localToGlobal(Offset(box.size.width / 2, box.size.height)), [
                        if (own) const MenuItem(1, 'تغيير الاسم', CupertinoIcons.pencil),
                        MenuItem(2, own ? 'حذف القائمة' : 'إفراغ القائمة', CupertinoIcons.trash),
                      ]);
                      if (!context.mounted || v == null) return;
                      if (v == 1) {
                        final n = await askText(context, 'اسم القائمة', initial: name);
                        if (n == null || n.trim().isEmpty || n.trim() == name || !context.mounted) return;
                        if (Store.I.renameList(name, n)) {
                          Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => ListPage(n.trim())));
                        } else {
                          toast(context, 'عندك قائمة بهذا الاسم.', bad: true);
                        }
                      } else if (await confirm(context, own ? 'حذف القائمة' : 'إفراغ القائمة', own ? 'تُحذف القائمة وما فيها. الدروس نفسها تبقى في التطبيق.' : 'تُزال كل الدروس من هذه القائمة.',
                          yes: own ? 'حذف' : 'إفراغ', danger: true)) {
                        Store.I.removeList(name);
                        if (own && context.mounted) Navigator.of(context).pop();
                      }
                    },
                  ),
                ),
              const SizedBox(width: 6),
            ]),
            body: l.isEmpty
                ? Nothing(own ? CupertinoIcons.list_bullet : CupertinoIcons.clock, 'لا دروس هنا بعد.\nاضغط النقاط الثلاث بجانب أي درس ثم «إضافة إلى قائمة».')
                : ListView(padding: EdgeInsets.only(top: 8, bottom: barRoom(context)), children: [
                    RowsCard(indent: 64, children: [
                      for (final m in l)
                        _KeptRow((m['src'] as num).toInt(), m,
                            trailing: IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: 'إزالة من القائمة',
                              icon: Icon(CupertinoIcons.minus_circle, size: 21, color: mutedOf(context)),
                              onPressed: () => Store.I.toggleInList(name, (m['src'] as num).toInt(), 0, null, null, ''),
                            )),
                    ]),
                  ]),
          );
        },
      );
}

/// The lessons kept on the phone, with how much room they take.
class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Downloads.I,
        builder: (context, _) {
          final dl = Downloads.I;
          final list = dl.items.entries.toList()..sort((a, b) => ((b.value['at'] as num?) ?? 0).compareTo((a.value['at'] as num?) ?? 0));
          return Scaffold(
            appBar: AppBar(title: const Text('التنزيلات'), actions: [
              if (list.isNotEmpty)
                TextButton(
                  onPressed: () async {
                    if (await confirm(context, 'حذف كل التنزيلات', 'تُحذف الدروس المنزَّلة من جوالك (${Downloads.size(dl.bytes)}). تبقى في التطبيق وتسمعها بالإنترنت.', yes: 'حذف الكل', danger: true)) {
                      dl.removeAll();
                    }
                  },
                  child: const Text('حذف الكل', style: TextStyle(color: kRed)),
                ),
              const SizedBox(width: 6),
            ]),
            body: list.isEmpty && dl.busy.isEmpty
                ? const Nothing(CupertinoIcons.arrow_down_circle, 'لم تنزّل درسًا بعد.\nاضغط النقاط الثلاث بجانب أي درس ثم «تنزيل الدرس»، فتسمعه بلا إنترنت.')
                : ListView(padding: EdgeInsets.only(top: 8, bottom: barRoom(context)), children: [
                    Sheet(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(children: [
                        const IconSquare(CupertinoIcons.arrow_down_circle_fill, color: Color(0xFF34C759), size: 40),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(lessonsOf(list.length), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                            Text('تأخذ من جوالك ${Downloads.size(dl.bytes)}', style: TextStyle(fontSize: 13, color: mutedOf(context))),
                          ]),
                        ),
                        if (dl.busy.isNotEmpty) Text('يُنزَّل الآن ${dl.busy.length}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: toneOf(context))),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    if (list.isNotEmpty)
                      RowsCard(indent: 64, children: [
                        for (final e in list)
                          _KeptRow(e.key, e.value,
                              sub: Downloads.size((e.value['size'] as num?)?.toInt() ?? 0),
                              trailing: IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'حذف التنزيل',
                                icon: const Icon(CupertinoIcons.trash, size: 19, color: kRed),
                                onPressed: () => dl.remove(e.key),
                              )),
                      ]),
                  ]),
          );
        },
      );
}

/// What he wrote while listening; a touch takes him to that minute.
class NotesPage extends StatelessWidget {
  const NotesPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.I,
        builder: (context, _) {
          final notes = Store.I.notes;
          return Scaffold(
            appBar: AppBar(title: const Text('ملاحظاتي')),
            body: notes.isEmpty
                ? const Nothing(CupertinoIcons.pencil_circle, 'لا ملاحظات بعد.\nوأنت تسمع درسًا، افتح المشغّل واضغط «ملاحظة»، فتُحفظ مع دقيقتها.')
                : ListView.separated(
                    padding: EdgeInsets.only(top: 8, bottom: barRoom(context)),
                    itemCount: notes.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => NoteCard(notes[i]),
                  ),
          );
        },
      );
}

class NoteCard extends StatelessWidget {
  final Map<String, dynamic> n;
  final bool showLesson;
  const NoteCard(this.n, {super.key, this.showLesson = true});
  @override
  Widget build(BuildContext context) {
    final pos = (n['pos'] as num).toInt(), id = (n['id'] as num).toInt();
    return Sheet(
      padding: const EdgeInsets.fromLTRB(6, 13, 16, 13),
      onTap: () => playKept(context, (n['src'] as num).toInt(), n, at: pos > 3 ? pos - 3 : 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${n['text']}', style: const TextStyle(fontSize: 15.5, height: 1.8, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: toneOf(context).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(CupertinoIcons.play_fill, size: 11, color: toneOf(context)),
                  const SizedBox(width: 4),
                  Text(clock(pos), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: toneOf(context))),
                ]),
              ),
              if (showLesson) ...[
                const SizedBox(width: 8),
                Expanded(child: Text('${n['t'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.3, color: mutedOf(context)))),
              ],
            ]),
          ]),
        ),
        Builder(
          builder: (bctx) => IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(CupertinoIcons.ellipsis, size: 20, color: mutedOf(context)),
            onPressed: () async {
              final box = bctx.findRenderObject() as RenderBox;
              final v = await showGlassMenu<int>(context, box.localToGlobal(Offset(box.size.width / 2, box.size.height)), const [
                MenuItem(1, 'تعديل', CupertinoIcons.pencil),
                MenuItem(2, 'مشاركة', CupertinoIcons.share),
                MenuItem(3, 'حذف', CupertinoIcons.trash),
              ]);
              if (!context.mounted || v == null) return;
              if (v == 1) {
                final t = await askText(context, 'تعديل الملاحظة', initial: '${n['text']}');
                if (t != null && t.trim().isNotEmpty) Store.I.editNote(id, t);
              } else if (v == 2) {
                Share.share('${n['text']}\n\n${n['t'] ?? ''} (عند ${clock(pos)})\n${lessonLink((n['src'] as num).toInt())}');
              } else if (await confirm(context, 'حذف الملاحظة', 'تُحذف هذه الملاحظة نهائيًا.', yes: 'حذف', danger: true)) {
                Store.I.removeNote(id);
              }
            },
          ),
        ),
      ]),
    );
  }
}
