import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../services/player.dart';
import 'kit.dart';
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

/// The square that stands for a series: its first letters on a calm tone of its own.
class SeriesMark extends StatelessWidget {
  final Series s;
  final double size;
  const SeriesMark(this.s, {super.key, this.size = 54});
  static const _tones = [0xFF8A5E24, 0xFF26386B, 0xFF7A2F3E, 0xFF1F6F78, 0xFF5B4A8A, 0xFF4F5B66, 0xFF3E7C6B, 0xFFA8605B];
  @override
  Widget build(BuildContext context) {
    final c = Color(_tones[s.sid % _tones.length]);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color.lerp(c, Colors.white, 0.22)!, c]),
      ),
      child: Icon(s.isQuran ? CupertinoIcons.book_fill : CupertinoIcons.waveform, color: Colors.white.withValues(alpha: 0.95), size: size * 0.46),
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
            const SizedBox(width: 6),
            Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context)),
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
