import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../services/downloads.dart';
import '../services/player.dart';
import '../services/store.dart';
import 'kit.dart';
import 'reports.dart';
import 'parts.dart';

/// The strip above the main bar while a lesson is open: its name, a thin line of its progress,
/// and play or pause. A touch opens the whole player.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Player.I,
        builder: (context, _) {
          final p = Player.I;
          final l = p.current;
          if (l == null) return const SizedBox.shrink();
          final tone = toneOf(context);
          final frac = p.duration.inMilliseconds > 0 ? (p.position.inMilliseconds / p.duration.inMilliseconds).clamp(0.0, 1.0) : 0.0;
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Pulse(
              low: 0.98,
              child: Glass(
                radius: 26,
                tint: 0.92,
                child: InkWell(
                  borderRadius: BorderRadius.circular(26),
                  onTap: () => openPlayer(context),
                  child: SizedBox(
                    height: 60,
                    child: Stack(children: [
                      PositionedDirectional(
                        start: 18,
                        end: 18,
                        bottom: 0,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(value: frac, minHeight: 2.5, backgroundColor: Colors.transparent, color: tone),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(10, 0, 4, 0),
                        child: Row(children: [
                          if (p.series != null) SeriesMark(p.series!, size: 42),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(p.titleOf(l), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.4)),
                              Text(p.problem ?? (p.series?.who ?? ''),
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.problem != null ? kRed : mutedOf(context), height: 1.4)),
                            ]),
                          ),
                          if (p.waiting)
                            Padding(padding: const EdgeInsets.all(14), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: tone)))
                          else
                            IconButton(
                              icon: Icon(p.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 26, color: inkOf(context)),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                p.toggle();
                              },
                            ),
                          IconButton(
                            icon: Icon(CupertinoIcons.xmark, size: 19, color: mutedOf(context)),
                            onPressed: () => p.close(),
                          ),
                        ]),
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

void openPlayer(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _PlayerSheet(),
  );
}

class _PlayerSheet extends StatefulWidget {
  const _PlayerSheet();
  @override
  State<_PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<_PlayerSheet> {
  double? _drag;

  static const _speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
  String _speedName(double s) => '\u200E${s == s.roundToDouble() ? '${s.toInt()}' : '$s'}×';

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return ListenableBuilder(
      listenable: Listenable.merge([Player.I, Store.I, Downloads.I]),
      builder: (context, _) {
        final p = Player.I;
        final l = p.current;
        final s = p.series;
        if (l == null || s == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
          });
          return const SizedBox.shrink();
        }
        final tone = toneOf(context);
        final total = p.duration.inSeconds.toDouble();
        final pos = (_drag ?? p.position.inSeconds.toDouble()).clamp(0.0, total <= 0 ? 0.0 : total);
        final fav = Store.I.favLessons.containsKey(l.src);
        final sleep = p.sleepAt;
        final kept = Downloads.I.has(l.src);
        final coming = Downloads.I.busy[l.src];
        final notes = Store.I.notesOf(l.src).length;
        return Container(
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF0B0B0D) : const Color(0xFFF2F2F7),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
          ),
          padding: EdgeInsets.fromLTRB(22, 10, 22, MediaQuery.of(context).padding.bottom + 18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 40, height: 5, decoration: BoxDecoration(color: dark ? Colors.white24 : const Color(0x33000000), borderRadius: BorderRadius.circular(3))),
            const SizedBox(height: 22),
            AnimatedScale(
              scale: p.playing ? 1 : 0.9,
              duration: const Duration(milliseconds: 380),
              curve: Curves.easeOutBack,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(46),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.5 : 0.18), blurRadius: 34, offset: const Offset(0, 16))],
                ),
                child: SeriesMark(s, size: 154),
              ),
            ),
            const SizedBox(height: 26),
            Text(l.number != null ? l.label(s.name) : (l.title.isEmpty ? s.name : l.title),
                textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.45)),
            const SizedBox(height: 4),
            Text(s.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: inkOf(context).withValues(alpha: 0.8), height: 1.5)),
            if (s.who.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(s.who, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: tone, height: 1.5)),
            ],
            if (p.problem != null) ...[
              const SizedBox(height: 10),
              Text(p.problem!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: kRed, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 14),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Column(children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 5,
                    activeTrackColor: tone,
                    inactiveTrackColor: dark ? Colors.white12 : const Color(0x1F000000),
                    thumbColor: tone,
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                  ),
                  child: Slider(
                    value: pos.toDouble(),
                    max: total <= 0 ? 1 : total,
                    onChanged: total <= 0 ? null : (v) => setState(() => _drag = v),
                    onChangeEnd: (v) {
                      p.seek(Duration(seconds: v.round()));
                      setState(() => _drag = null);
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(clock(pos.round()), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
                    Text(total > 0 ? '-${clock((total - pos).round())}' : '', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mutedOf(context))),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 10),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _Round(CupertinoIcons.backward_end_fill, onTap: p.prev, tip: 'السابق'),
                _Round(CupertinoIcons.gobackward_15, onTap: () => p.jump(-15), tip: 'رجوع 15 ثانية'),
                Pulse(
                  low: 0.9,
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      p.toggle();
                    },
                    child: Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: dark ? [const Color(0xFFF6F4EF), const Color(0xFFE6E2DA)] : [const Color(0xFF332B20), const Color(0xFF1F1B14)]),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 8))],
                      ),
                      child: p.waiting
                          ? Padding(padding: const EdgeInsets.all(24), child: CircularProgressIndicator(strokeWidth: 2.6, color: dark ? Colors.black : Colors.white))
                          : Icon(p.playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 34, color: dark ? Colors.black : Colors.white),
                    ),
                  ),
                ),
                _Round(CupertinoIcons.goforward_15, onTap: () => p.jump(15), tip: 'تقديم 15 ثانية'),
                _Round(CupertinoIcons.forward_end_fill, onTap: p.hasNext ? p.next : null, tip: 'التالي'),
              ]),
            ),
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Builder(
                builder: (bctx) => _Chip(
                  icon: CupertinoIcons.speedometer,
                  label: _speedName(Store.I.speed),
                  onTap: () async {
                    final box = bctx.findRenderObject() as RenderBox;
                    final v = await showGlassMenu<double>(context, box.localToGlobal(Offset(box.size.width / 2, 0)),
                        [for (final x in _speeds) MenuItem(x, _speedName(x), Store.I.speed == x ? CupertinoIcons.checkmark_alt : null)]);
                    if (v != null) p.setSpeed(v);
                  },
                ),
              ),
              Builder(
                builder: (bctx) => _Chip(
                  icon: sleep == null ? CupertinoIcons.moon : CupertinoIcons.moon_fill,
                  label: sleep == null ? 'مؤقت' : '${(sleep.difference(DateTime.now()).inSeconds / 60).ceil()} د',
                  on: sleep != null,
                  onTap: () async {
                    final box = bctx.findRenderObject() as RenderBox;
                    final v = await showGlassMenu<int>(context, box.localToGlobal(Offset(box.size.width / 2, 0)), [
                      if (sleep != null) const MenuItem(0, 'إلغاء المؤقت', CupertinoIcons.xmark),
                      const MenuItem(10, 'بعد 10 دقائق'),
                      const MenuItem(20, 'بعد 20 دقيقة'),
                      const MenuItem(30, 'بعد 30 دقيقة'),
                      const MenuItem(45, 'بعد 45 دقيقة'),
                      const MenuItem(60, 'بعد ساعة'),
                    ]);
                    if (v != null) {
                      p.sleepIn(v);
                      if (context.mounted) toast(context, v == 0 ? 'أُلغي المؤقت' : 'يتوقف الصوت بعد $v دقيقة');
                    }
                  },
                ),
              ),
              _Chip(
                icon: fav ? CupertinoIcons.star_fill : CupertinoIcons.star,
                label: 'المفضلة',
                on: fav,
                onTap: () {
                  final now = Store.I.toggleLesson(l.src, l.sid, l.number, l.msg, p.titleOf(l));
                  toast(context, now ? 'أُضيف إلى المفضلة' : 'أُزيل من المفضلة');
                },
              ),
              _Chip(
                icon: CupertinoIcons.share,
                label: 'مشاركة',
                onTap: () => shareLesson(s, l),
              ),
            ]),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _Chip(
                icon: kept ? CupertinoIcons.checkmark_circle_fill : (coming != null ? CupertinoIcons.xmark : CupertinoIcons.arrow_down_circle),
                label: kept ? 'منزَّل' : (coming != null ? (coming < 0 ? 'يُنزَّل' : '${(coming * 100).round()}%') : 'تنزيل'),
                on: kept || coming != null,
                onTap: () async {
                  if (coming != null) {
                    Downloads.I.cancel(l.src);
                  } else if (kept) {
                    if (await confirm(context, 'حذف التنزيل', 'يُحذف هذا الدرس من جوالك، ويبقى في التطبيق.', yes: 'حذف')) Downloads.I.remove(l.src);
                  } else if (context.mounted) {
                    downloadLesson(context, s, l);
                  }
                },
              ),
              _Chip(
                icon: notes == 0 ? CupertinoIcons.pencil : CupertinoIcons.pencil_circle_fill,
                label: notes == 0 ? 'ملاحظة' : 'ملاحظة ($notes)',
                on: notes > 0,
                onTap: () => writeNote(context, s, l, p.position.inSeconds),
              ),
              Builder(
                builder: (bctx) => _Chip(
                  icon: CupertinoIcons.text_badge_plus,
                  label: 'قائمة',
                  on: Store.I.inAnyList(l.src),
                  onTap: () {
                    final box = bctx.findRenderObject() as RenderBox;
                    chooseList(context, box.localToGlobal(Offset(box.size.width / 2, 0)), s, l);
                  },
                ),
              ),
              _Chip(icon: CupertinoIcons.stop_fill, label: 'إغلاق', onTap: p.close),
            ]),
            if (s.sid > 0) ...[
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () => reportLesson(context, s, l),
                icon: Icon(CupertinoIcons.flag, size: 15, color: mutedOf(context)),
                label: Text(l.vby.isEmpty ? 'إبلاغ عن خطأ في هذا الدرس' : 'موثّق · إبلاغ عن خطأ', style: TextStyle(color: mutedOf(context), fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ],
          ]),
        );
      },
    );
  }
}

class _Round extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String tip;
  const _Round(this.icon, {required this.onTap, required this.tip});
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? 0.35 : 1,
        child: Tooltip(
          message: tip,
          child: Pulse(
            low: 0.88,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap == null
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      onTap!();
                    },
              child: SizedBox(width: 54, height: 54, child: Icon(icon, size: 29, color: inkOf(context))),
            ),
          ),
        ),
      );
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool on;
  const _Chip({required this.icon, required this.label, required this.onTap, this.on = false});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final c = on ? toneOf(context) : inkOf(context);
    return Pulse(
      child: Material(
        color: dark ? Colors.white.withValues(alpha: 0.09) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            width: 74,
            height: 58,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 21, color: on && icon == CupertinoIcons.star_fill ? kGold : c),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c)),
            ]),
          ),
        ),
      ),
    );
  }
}
