import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/more.dart';
import '../services/downloads.dart';
import '../services/player.dart';
import '../services/store.dart';
import 'kit.dart';
import 'reports.dart';
import 'series_page.dart';
import 'sheikh_page.dart';

Future<void> openLink(BuildContext c, String url) async {
  try {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok && c.mounted) toast(c, 'تعذّر فتح الرابط.', bad: true);
  } catch (_) {
    if (c.mounted) toast(c, 'تعذّر فتح الرابط.', bad: true);
  }
}

void push(BuildContext c, Widget page) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => page));

/// Over everything, the main bar too: for pages that write (a conversation, the forum).
void pushOver(BuildContext c, Widget page) => Navigator.of(c, rootNavigator: true).push(MaterialPageRoute(builder: (_) => page));

/// The heading of a group on a main page, with an optional «الكل» beside it.
class SectionHead extends StatelessWidget {
  final String title;
  final VoidCallback? onAll;
  const SectionHead(this.title, {super.key, this.onAll});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 14, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.3))),
          if (onAll != null)
            TextButton(
              onPressed: onAll,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('الكل'),
                const SizedBox(width: 2),
                Icon(CupertinoIcons.chevron_left, size: 14, color: toneOf(context)),
              ]),
            ),
        ]),
      );
}

/// A white rounded card, the same on every page.
class Sheet extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;
  const Sheet({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.margin = const EdgeInsets.symmetric(horizontal: 16), this.onTap});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final body = Material(
      color: dark ? const Color(0xFF1C1C1E) : Colors.white,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onTap!();
              },
              child: Padding(padding: padding, child: child)),
    );
    return Padding(padding: margin, child: onTap == null ? body : Pulse(low: 0.98, child: body));
  }
}

/// The square that stands for a series: a plain tile like the rows of the iPhone's settings, with a
/// sign and a colour taken from what the series is about, so a list of them does not look all alike.
class SeriesMark extends StatelessWidget {
  final Series s;
  final double size;
  const SeriesMark(this.s, {super.key, this.size = 54});

  static const _kinds = <(List<String>, IconData, int)>[
    (['المصحف', 'تلاو', 'ختم', 'مرتل'], CupertinoIcons.bookmark_fill, 0xFF34A56F),
    (['تجويد', 'روايه', 'القراءات', 'ضبط', 'الجزريه', 'تحفه الاطفال'], CupertinoIcons.waveform, 0xFF30B0C7),
    (['تفسير', 'التنزيل', 'سوره', 'علوم القران', 'التبيان'], CupertinoIcons.text_quote, 0xFF5856D6),
    (['صحيح', 'حديث', 'بلوغ', 'رياض', 'الاربعين', 'مسند', 'سنن', 'عمده الاحكام', 'مصطلح', 'الجرح', 'البيقونيه', 'نخبه'], CupertinoIcons.doc_text_fill, 0xFFFF9500),
    (['توحيد', 'عقيد', 'الاصول الثلاثه', 'الواسطيه', 'السنه', 'الايمان', 'كشف الشبهات', 'لمعه', 'الطحاويه', 'القواعد الاربع'], CupertinoIcons.shield_fill, 0xFF007AFF),
    (['فقه', 'الصلاه', 'الصيام', 'الزكاه', 'الحج', 'الطهاره', 'زاد', 'الدرر البهيه', 'البيوع', 'النكاح', 'المواريث', 'الفرائض', 'احكام'], CupertinoIcons.square_list_fill, 0xFF8E6B3A),
    (['نحو', 'الاجروميه', 'الفيه', 'صرف', 'بلاغه', 'اللغه', 'قطر الندي', 'ملحه', 'الاعراب', 'املاء'], CupertinoIcons.text_alignright, 0xFFAF52DE),
    (['سيره', 'تاريخ', 'قصص', 'الصحابه', 'تراجم', 'البدايه'], CupertinoIcons.clock_fill, 0xFFA2845E),
    (['خطب', 'خطبه', 'الجمعه', 'العيد'], CupertinoIcons.speaker_2_fill, 0xFFFF3B30),
    (['فتاو', 'اسئله', 'اجوبه', 'سؤال'], CupertinoIcons.question_circle_fill, 0xFF32ADE6),
    (['محاضر', 'كلمه', 'كلمات', 'نصيحه', 'نصائح', 'موعظه', 'مواعظ', 'لقاء', 'وصايا'], CupertinoIcons.lightbulb_fill, 0xFFFFB300),
    (['اداب', 'اخلاق', 'تزكيه', 'الرقائق', 'الزهد', 'حليه طالب'], CupertinoIcons.leaf_arrow_circlepath, 0xFF30A46C),
    (['شعر', 'قصيده', 'منظومه', 'نونيه', 'لاميه', 'متن'], CupertinoIcons.pencil_outline, 0xFF636E7B),
  ];
  static const _plain = [0xFF8E8E93, 0xFF636E7B, 0xFF7A6652, 0xFF5E7A8A];

  (IconData, Color) get _look {
    if (s.isQuran && !_kinds.skip(1).any((k) => k.$1.any(s.key.contains))) return (_kinds[0].$2, Color(_kinds[0].$3));
    for (final k in _kinds) {
      if (k.$1.any(s.key.contains)) return (k.$2, Color(k.$3));
    }
    return (CupertinoIcons.headphones, Color(_plain[s.sid % _plain.length]));
  }

  @override
  Widget build(BuildContext context) {
    final l = _look;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: l.$2, borderRadius: BorderRadius.circular(size * 0.27)),
      child: Icon(l.$1, color: Colors.white, size: size * 0.52),
    );
  }
}

/// One series in a list.
class SeriesTile extends StatelessWidget {
  final Series s;
  final bool showSheikh;
  const SeriesTile(this.s, {super.key, this.showSheikh = true});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          push(context, SeriesPage(s));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(children: [
            SeriesMark(s, size: 50),
            const SizedBox(width: 13),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.45)),
                const SizedBox(height: 3),
                Text(
                    [if (showSheikh && s.who.isNotEmpty) s.who, lessonsOf(s.n), if (s.length > 0) span(s.length)].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.8, color: mutedOf(context), height: 1.4)),
              ]),
            ),
            const SizedBox(width: 8),
            AvailRing(s, size: 34),
          ]),
        ),
      );
}

/// A list of rows inside one white card, with thin lines between them.
class RowsCard extends StatelessWidget {
  final List<Widget> children;
  final double indent;
  const RowsCard({super.key, required this.children, this.indent = 77});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Material(
        color: dark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Padding(padding: EdgeInsetsDirectional.only(start: indent, end: 16), child: Container(height: 0.6, color: dark ? Colors.white12 : const Color(0x1F3C3C43))),
            children[i],
          ],
        ]),
      ),
    );
  }
}

/// One sheikh in a list.
class SheikhTile extends StatelessWidget {
  final Sheikh s;
  const SheikhTile(this.s, {super.key});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          push(context, SheikhPage(s));
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(children: [
            NameCircle(s.short, size: 48),
            const SizedBox(width: 13),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.45)),
                const SizedBox(height: 3),
                Text('${seriesOf(s.series.length)} · ${lessonsOf(s.lessons)}', style: TextStyle(fontSize: 12.8, color: mutedOf(context))),
              ]),
            ),
            Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context)),
          ]),
        ),
      );
}

/// Shown in the middle of a page while its list comes, or when it could not come.
class Waiting extends StatelessWidget {
  final bool failed;
  final VoidCallback? onRetry;
  final String? words;
  const Waiting({super.key, this.failed = false, this.onRetry, this.words});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: failed
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(CupertinoIcons.wifi_slash, size: 44, color: mutedOf(context)),
                  const SizedBox(height: 14),
                  Text(words ?? 'تأكد من اتصال الشبكة', textAlign: TextAlign.center, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
                  if (onRetry != null) ...[
                    const SizedBox(height: 16),
                    SizedBox(width: 170, child: SoftButton(label: 'أعد المحاولة', soft: true, height: 46, onTap: onRetry)),
                  ],
                ])
              : SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.6, color: toneOf(context))),
        ),
      );
}

/// A quiet page for a list that has nothing in it yet.
class Nothing extends StatelessWidget {
  final IconData icon;
  final String words;
  const Nothing(this.icon, this.words, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 46, color: mutedOf(context).withValues(alpha: 0.7)),
            const SizedBox(height: 14),
            Text(words, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.7, fontWeight: FontWeight.w500, color: mutedOf(context))),
          ]),
        ),
      );
}

/// The small moving bars beside the lesson that is playing.
class Bars extends StatefulWidget {
  final bool moving;
  final Color color;
  const Bars({super.key, required this.moving, required this.color});
  @override
  State<Bars> createState() => _BarsState();
}

class _BarsState extends State<Bars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  @override
  void initState() {
    super.initState();
    if (widget.moving) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(Bars o) {
    super.didUpdateWidget(o);
    if (widget.moving && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.moving && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          final hs = [0.35 + 0.65 * t, 1 - 0.6 * t, 0.5 + 0.5 * (1 - (t - 0.5).abs() * 2)];
          return SizedBox(
            width: 18,
            height: 18,
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final h in hs) Container(width: 4, height: 18 * h, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
            ]),
          );
        },
      );
}

/// Opens the series the listener stopped in, at the lesson and second he stopped at.
Future<void> resumeRecent(BuildContext c, Map<String, dynamic> r) async {
  final s = Library.I.byId[(r['sid'] as num).toInt()];
  if (s == null) return;
  try {
    final all = await Library.I.lessonsOfSeries(s.sid);
    final src = (r['src'] as num).toInt();
    final l = all.firstWhere((x) => x.src == src, orElse: () => all.firstWhere((x) => x.playable, orElse: () => all.first));
    if (!l.playable) {
      if (c.mounted) push(c, SeriesPage(s));
      return;
    }
    await Player.I.open(s, all, l);
  } catch (_) {
    if (c.mounted) toast(c, 'تأكد من اتصال الشبكة', bad: true);
  }
}

/// The page of a lesson or a series on the site: it opens for anyone, with the app or without it.
String lessonLink(int src) => '$kApi/l/$src';
String seriesLink(int sid) => '$kApi/s/$sid';

String lessonName(Series s, Lesson l) => l.number != null ? '${s.name} - ${l.label(s.name)}' : (l.title.isEmpty ? s.name : l.title);

void shareLesson(Series s, Lesson l) => Share.share('${lessonName(s, l)}\n${s.who}\n${lessonLink(l.src)}');

/// A small ring that says how much of the series can be heard inside the app.
class AvailRing extends StatelessWidget {
  final Series s;
  final double size;
  final double? known; // the true share, when the lessons themselves were counted
  const AvailRing(this.s, {super.key, this.size = 36, this.known});
  @override
  Widget build(BuildContext context) {
    final part = known ?? (s.n <= 0 ? 0.0 : (s.pub / s.n).clamp(0.0, 1.0));
    final full = part >= 0.999, none = part <= 0;
    final c = full ? kGreen : (none ? mutedOf(context) : toneOf(context));
    final pc = (part * 100).round().clamp(none ? 0 : 1, full ? 100 : 99);
    return Tooltip(
      message: full ? 'كل دروسها في التطبيق' : (none ? 'تُضاف إلى التطبيق قريبًا' : 'في التطبيق $pc% من دروسها'),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox(
            width: size - 3,
            height: size - 3,
            child: CircularProgressIndicator(
              value: full ? 1 : part,
              strokeWidth: 3,
              strokeCap: StrokeCap.round,
              color: c,
              backgroundColor: c.withValues(alpha: isDark(context) ? 0.2 : 0.14),
            ),
          ),
          full
              ? Icon(CupertinoIcons.checkmark_alt, size: size * 0.46, color: c)
              : none
                  ? Icon(CupertinoIcons.clock, size: size * 0.42, color: c)
                  : Text('$pc', style: TextStyle(fontSize: size * 0.31, fontWeight: FontWeight.w800, color: c, height: 1)),
        ]),
      ),
    );
  }
}

/// The round sign before a lesson, the same shape everywhere: it plays, it is heard, it is kept on the
/// phone, or it is not in the app yet.
class LessonDot extends StatelessWidget {
  final bool playable, heard, on, kept;
  final double? coming; // a download on its way
  const LessonDot({super.key, required this.playable, this.heard = false, this.on = false, this.kept = false, this.coming});
  @override
  Widget build(BuildContext context) {
    final tone = toneOf(context);
    final c = !playable ? mutedOf(context) : (heard ? kGreen : tone);
    return SizedBox(
      width: 38,
      height: 38,
      child: Stack(alignment: Alignment.center, children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: isDark(context) ? 0.2 : 0.11)),
          child: Center(
            child: on
                ? Bars(moving: Player.I.playing, color: tone)
                : Icon(!playable ? CupertinoIcons.clock : (heard ? CupertinoIcons.checkmark_alt : CupertinoIcons.play_fill), size: !playable ? 18 : (heard ? 19 : 15), color: c),
          ),
        ),
        if (coming != null)
          SizedBox(width: 38, height: 38, child: CircularProgressIndicator(value: coming! < 0 ? null : coming, strokeWidth: 2.6, color: tone, strokeCap: StrokeCap.round)),
        if (kept && coming == null)
          PositionedDirectional(
            end: 0,
            bottom: 0,
            child: Container(
              width: 15,
              height: 15,
              decoration: BoxDecoration(color: kGreen, shape: BoxShape.circle, border: Border.all(color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white, width: 1.6)),
              child: const Icon(CupertinoIcons.arrow_down, size: 9, color: Colors.white),
            ),
          ),
      ]),
    );
  }
}

/// Keeps the lesson on the phone, and says how it went.
Future<void> downloadLesson(BuildContext c, Series s, Lesson l) async {
  if (Downloads.I.has(l.src)) {
    toast(c, 'الدرس منزَّل في جوالك');
    return;
  }
  toast(c, 'بدأ التنزيل');
  final e = await Downloads.I.fetch(l, s);
  if (!c.mounted) return;
  if (e == null) {
    toast(c, 'نُزِّل الدرس، وتجده في «التنزيلات»');
  } else if (e.isNotEmpty) {
    toast(c, e, bad: true);
  }
}

/// Chooses a list for the lesson: «للاستماع لاحقًا», one of his own, or a new one.
Future<void> chooseList(BuildContext c, Offset at, Series s, Lesson l) async {
  final st = Store.I;
  final v = await showGlassMenu<String>(c, at, [
    for (final name in st.lists.keys) MenuItem(name, name, st.inList(name, l.src) ? CupertinoIcons.checkmark_alt : (name == Store.kLater ? CupertinoIcons.clock : CupertinoIcons.list_bullet)),
    const MenuItem('+', 'قائمة جديدة', CupertinoIcons.add),
  ]);
  if (v == null || !c.mounted) return;
  var name = v;
  if (v == '+') {
    final n = await askText(c, 'اسم القائمة', hint: 'مثل: دروس العقيدة');
    if (n == null || n.trim().isEmpty || !c.mounted) return;
    name = n.trim();
    st.addList(name);
  }
  final on = st.toggleInList(name, l.src, l.sid, l.number, l.msg, lessonName(s, l));
  if (c.mounted) toast(c, on ? 'أُضيف إلى «$name»' : 'أُزيل من «$name»');
}

/// Writes a note at a second of the lesson.
Future<void> writeNote(BuildContext c, Series s, Lesson l, int pos) async {
  final t = await askText(c, 'ملاحظة عند ${clock(pos)}', hint: 'اكتب الفائدة أو القاعدة');
  if (t == null || t.trim().isEmpty) return;
  Store.I.addNote(l.src, l.sid, l.number, l.msg, lessonName(s, l), pos, t);
  if (c.mounted) toast(c, 'حُفظت في «ملاحظاتي»');
}

/// What can be done with a lesson, the same list wherever a lesson shows.
Future<void> lessonMenu(BuildContext c, Offset at, Series s, Lesson l, {VoidCallback? onPlay}) async {
  final fav = Store.I.favLessons.containsKey(l.src);
  final kept = Downloads.I.has(l.src), coming = Downloads.I.busy.containsKey(l.src);
  final v = await showGlassMenu<int>(c, at, [
    if (onPlay != null && l.playable) const MenuItem(0, 'استماع', CupertinoIcons.play_fill),
    if (l.playable && Downloads.I.can)
      MenuItem(3, coming ? 'إيقاف التنزيل' : (kept ? 'حذف التنزيل' : 'تنزيل الدرس'), coming ? CupertinoIcons.xmark : (kept ? CupertinoIcons.trash : CupertinoIcons.arrow_down_circle)),
    MenuItem(4, Store.I.inAnyList(l.src) ? 'تعديل القوائم' : 'إضافة إلى قائمة', CupertinoIcons.text_badge_plus),
    MenuItem(1, fav ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة', fav ? CupertinoIcons.star_slash : CupertinoIcons.star),
    const MenuItem(2, 'مشاركة الدرس', CupertinoIcons.share),
    if (s.sid > 0 && (Account.I.isStaff || (Account.I.liveAs.isNotEmpty && More.bare(Account.I.liveAs) == More.bare(s.who))))
      MenuItem(6, l.vby.isEmpty ? 'وثّقه: الشيخ والسلسلة والترتيب صحيحة' : 'ألغِ توثيقه (وثّقه ${l.vby})', l.vby.isEmpty ? CupertinoIcons.checkmark_seal : CupertinoIcons.xmark_seal, l.vby.isEmpty ? kGreen : null),
    if (s.sid > 0) const MenuItem(5, 'إبلاغ عن خطأ في الدرس', CupertinoIcons.flag),
  ]);
  if (!c.mounted || v == null) return;
  switch (v) {
    case 0:
      onPlay?.call();
    case 1:
      final on = Store.I.toggleLesson(l.src, l.sid, l.number, l.msg, lessonName(s, l));
      toast(c, on ? 'أُضيف إلى المفضلة' : 'أُزيل من المفضلة');
    case 2:
      shareLesson(s, l);
    case 3:
      if (coming) {
        Downloads.I.cancel(l.src);
      } else if (kept) {
        Downloads.I.remove(l.src);
        toast(c, 'حُذف التنزيل');
      } else {
        downloadLesson(c, s, l);
      }
    case 4:
      chooseList(c, at, s, l);
    case 5:
      reportLesson(c, s, l);
    case 6:
      if (await verifyLesson(c, s, l, l.vby.isEmpty) && c.mounted) {
        toast(c, l.vby.isEmpty ? 'أُلغي التوثيق' : 'وُثّق الدرس');
        More.I.changed();
      }
  }
}

/// Plays a lesson known only by what was kept of it (a list, a note, a download): the series is
/// brought first, so the lessons after it follow.
Future<void> playKept(BuildContext c, int src, Map<String, dynamic> m, {int? at}) async {
  final s = Library.I.byId[(m['sid'] as num).toInt()];
  if (s == null) {
    toast(c, 'هذه السلسلة لم تعد في القائمة.', bad: true);
    return;
  }
  try {
    final all = await Library.I.lessonsOfSeries(s.sid);
    final l = all.firstWhere((x) => x.src == src, orElse: () => all.first);
    if (!c.mounted) return;
    if (l.src != src || !l.playable) {
      toast(c, 'هذا الدرس يُضاف إلى التطبيق قريبًا.');
      return;
    }
    await Player.I.open(s, all, l, at0: at);
  } catch (_) {
    // with no network, a lesson kept on the phone still plays alone
    final f = Downloads.I.pathOf(src);
    if (f != null) {
      final l = Lesson(src, s.sid, (m['n'] as num?)?.toInt(), (m['m'] as num?)?.toInt() ?? 0, '${m['t'] ?? ''}');
      await Player.I.open(s, [l], l, at0: at);
    } else if (c.mounted) {
      toast(c, 'تأكد من اتصال الشبكة', bad: true);
    }
  }
}
