import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../services/notice.dart';
import '../services/player.dart';
import '../services/store.dart';
import 'assistant.dart';
import '../services/account.dart';
import '../services/forum.dart';
import '../services/live.dart';
import 'forum.dart';
import 'kit.dart';
import 'live_tab.dart' show LiveNowCard;
import 'parts.dart';
import 'search.dart';
import 'series_page.dart';

/// The first page: where he stopped, what is new, the sheikhs with the most lessons, and the Quran.
class HomeTab extends StatelessWidget {
  final VoidCallback onAllSheikhs;
  final ScrollController controller;
  const HomeTab({super.key, required this.onAllSheikhs, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([Library.I, Store.I, Notice.I, Lives.I]),
      builder: (context, _) {
        final lib = Library.I;
        final top = MediaQuery.of(context).padding.top;
        if (!lib.ready) {
          return Column(children: [
            SizedBox(height: top),
            const _Head(),
            Expanded(child: Waiting(failed: lib.failed, onRetry: lib.refresh)),
          ]);
        }
        final recent = Store.I.recent.where((r) => lib.byId[(r['sid'] as num).toInt()] != null).toList();
        final latest = lib.latest;
        final quran = lib.quran;
        final notice = Notice.I.text;
        return RefreshIndicator(
          color: toneOf(context),
          edgeOffset: top,
          onRefresh: lib.refresh,
          child: ListView(
            controller: controller,
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: EdgeInsets.only(top: top, bottom: barRoom(context)),
            children: [
              const _Head(),
              for (final l in Lives.I.live) Padding(padding: const EdgeInsets.only(top: 4), child: LiveNowCard(l)),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                child: _SearchDoor(onTap: () => push(context, const SearchPage())),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _AskDoor(onTap: () => pushOver(context, const AssistantPage())),
              ),
              if (notice.isNotEmpty && !Notice.I.closed)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: HintCard(text: notice, icon: CupertinoIcons.bell, onClose: Notice.I.close),
                ),
              if (recent.isNotEmpty) ...[
                const SectionHead('تابع الاستماع'),
                SizedBox(
                  height: 132,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: recent.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => _Resume(recent[i]),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  _Figure(fig(lib.lessons), 'درس', CupertinoIcons.waveform),
                  const SizedBox(width: 10),
                  _Figure(fig(lib.sheikhs.length), 'شيخ', CupertinoIcons.mic),
                  const SizedBox(width: 10),
                  _Figure(fig(lib.series.length), 'سلسلة', CupertinoIcons.square_stack_3d_up),
                ]),
              ),
              if (latest.isNotEmpty) ...[
                const SectionHead('أحدث ما أُضيف'),
                SizedBox(
                  height: 186,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: latest.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (_, i) => _SeriesCard(latest[i]),
                  ),
                ),
              ],
              SectionHead('المشايخ', onAll: onAllSheikhs),
              RowsCard(children: [for (final s in lib.sheikhs.take(6)) SheikhTile(s)]),
              if (quran.isNotEmpty) ...[
                const SectionHead('القرآن الكريم'),
                RowsCard(children: [for (final s in quran) SeriesTile(s)]),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Head extends StatelessWidget {
  const _Head();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('مؤسسة', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: toneOf(context), height: 1.2)),
              const Text('صدى السلفية', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.3)),
            ]),
          ),
          const _ForumDoor(),
        ]),
      );
}

/// Looks like the search capsule; a touch opens the search page.
class _SearchDoor extends StatelessWidget {
  final VoidCallback onTap;
  const _SearchDoor({required this.onTap});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Pulse(
      low: 0.98,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF1C1C1E) : Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: dark ? null : const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
          ),
          padding: const EdgeInsetsDirectional.only(start: 14, end: 14),
          child: Row(children: [
            Icon(CupertinoIcons.search, size: 20, color: mutedOf(context)),
            const SizedBox(width: 8),
            Text('ابحث عن شيخ أو سلسلة أو درس', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: mutedOf(context))),
          ]),
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String n, label;
  final IconData icon;
  const _Figure(this.n, this.label, this.icon);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, borderRadius: BorderRadius.circular(22)),
          child: Column(children: [
            Icon(icon, size: 20, color: mutedOf(context)),
            const SizedBox(height: 6),
            FittedBox(child: Text(n, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: toneOf(context), height: 1.2))),
            const SizedBox(height: 1),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
          ]),
        ),
      );
}

class _SeriesCard extends StatelessWidget {
  final Series s;
  const _SeriesCard(this.s);
  @override
  Widget build(BuildContext context) => Pulse(
        low: 0.97,
        child: SizedBox(
          width: 164,
          child: Material(
            color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white,
            borderRadius: BorderRadius.circular(26),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                push(context, SeriesPage(s));
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SeriesMark(s, size: 46),
                  const SizedBox(height: 10),
                  Expanded(child: Text(s.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.5))),
                  Text(s.who, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: toneOf(context))),
                  const SizedBox(height: 2),
                  Text(lessonsOf(s.n), style: TextStyle(fontSize: 12, color: mutedOf(context))),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Resume extends StatelessWidget {
  final Map<String, dynamic> r;
  const _Resume(this.r);
  @override
  Widget build(BuildContext context) {
    final s = Library.I.byId[(r['sid'] as num).toInt()]!;
    final pos = (r['pos'] as num?)?.toInt() ?? 0;
    return ListenableBuilder(
      listenable: Player.I,
      builder: (context, _) {
        final on = Player.I.series?.sid == s.sid && Player.I.active;
        return Pulse(
          low: 0.97,
          child: SizedBox(
            width: 290,
            child: Material(
              color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white,
              borderRadius: BorderRadius.circular(26),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (on) {
                    Player.I.toggle();
                  } else {
                    resumeRecent(context, r);
                  }
                },
                onLongPress: () => push(context, SeriesPage(s)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    SeriesMark(s, size: 64),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.8, fontWeight: FontWeight.w700, height: 1.5)),
                        const SizedBox(height: 3),
                        Text(s.who, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: toneOf(context))),
                        const SizedBox(height: 3),
                        Text(on ? 'يُشغَّل الآن' : (pos > 20 ? 'وقفت عند ${clock(pos)}' : 'ابدأ الاستماع'), style: TextStyle(fontSize: 12, color: mutedOf(context))),
                      ]),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: toneOf(context).withValues(alpha: 0.12)),
                      child: Icon(on && Player.I.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 19, color: toneOf(context)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The door to the assistant, under the search.
class _AskDoor extends StatelessWidget {
  final VoidCallback onTap;
  const _AskDoor({required this.onTap});
  @override
  Widget build(BuildContext context) => Sheet(
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
        child: Row(children: [
          const IconSquare(CupertinoIcons.lightbulb_fill, color: Color(0xFFFFB300), size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('اسأل المساعد', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, height: 1.4)),
              Text('اكتب طلبك بكلامك، ويدلّك على الدرس', style: TextStyle(fontSize: 12.5, color: mutedOf(context))),
            ]),
          ),
          Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context)),
        ]),
      );
}

/// The forum's button at the top of the first page: red while the forum is open for writing.
class _ForumDoor extends StatelessWidget {
  const _ForumDoor();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([Forum.I, Account.I]),
        builder: (context, _) {
          if (Forum.I.hidden && !Account.I.isStaff) return const SizedBox.shrink();
          final n = Forum.I.unread;
          return Stack(clipBehavior: Clip.none, children: [
            GlassCircle(CupertinoIcons.chat_bubble_2_fill, size: 46, color: Forum.I.open ? kRed : mutedOf(context), tip: 'المنتدى', onTap: () => pushOver(context, const ForumPage())),
            if (n > 0)
              PositionedDirectional(
                top: -4,
                end: -4,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: kRed, borderRadius: BorderRadius.circular(10), border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 2)),
                  child: Text(n > 99 ? '99+' : '$n', style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, height: 1.1)),
                ),
              ),
          ]);
        },
      );
}
