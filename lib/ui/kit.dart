import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoPageTransitionsBuilder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';


/// The colours of the app: gold for the app itself, green for what he is owed, red for what he owes.
const kGold = Color(0xFFC9A24A);
const kGoldDeep = Color(0xFF8A5E24);
const kGoldLight = Color(0xFFE3C67A);
const kGreen = Color(0xFF2E8B63);
const kRed = Color(0xFFD64545);

/// The letters: the iPhone's own font on Apple devices, and its nearest kin elsewhere.
const String kFont = 'Tajawal';

const bool uiRtl = true;
const TextDirection uiDir = TextDirection.rtl;
String tr(String s) => s;
String? aboutOf(String s) => null;

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color toneOf(BuildContext c) => isDark(c) ? const Color(0xFFD2B27A) : kGoldDeep;
Color inkOf(BuildContext c) => isDark(c) ? Colors.white : const Color(0xFF1F1B14);
Color mutedOf(BuildContext c) => isDark(c) ? const Color(0xFFB9AE96) : const Color(0xFF8C8577);

ThemeData buildTheme(bool dark) {
  final bg = dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
  final primary = dark ? const Color(0xFFD2B27A) : kGoldDeep;
  final scheme = ColorScheme.fromSeed(seedColor: kGold, brightness: dark ? Brightness.dark : Brightness.light).copyWith(
    primary: primary,
    secondary: kGold,
    surface: dark ? const Color(0xFF1C1C1E) : Colors.white,
  );
  final ink = dark ? Colors.white : const Color(0xFF1F1B14);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: kFont,
    scaffoldBackgroundColor: bg,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    textSelectionTheme: TextSelectionThemeData(cursorColor: primary, selectionHandleColor: primary),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? Colors.white.withValues(alpha: 0.07) : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: dark ? Colors.white10 : const Color(0x14000000))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: primary, width: 1.4)),
      hintStyle: TextStyle(color: dark ? Colors.white38 : const Color(0xFFA49E92), fontWeight: FontWeight.w500),
      labelStyle: TextStyle(color: dark ? Colors.white60 : const Color(0xFF8C8577)),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            backgroundColor: dark ? const Color(0xFFF2F2F2) : const Color(0xFF1F1B14),
            foregroundColor: dark ? Colors.black : Colors.white,
            elevation: 0,
            minimumSize: const Size(64, 48),
            shape: const StadiumBorder(),
            textStyle: TextStyle(fontFamily: kFont, fontWeight: FontWeight.w700, fontSize: 15))),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
            foregroundColor: primary,
            shape: const StadiumBorder(),
            textStyle: TextStyle(fontFamily: kFont, fontWeight: FontWeight.w600, fontSize: 15))),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      thumbIcon: const WidgetStatePropertyAll(Icon(Icons.circle, color: Colors.transparent)),
      trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? const Color(0xFF34C759) : (dark ? Colors.white24 : const Color(0xFFE3E3E8))),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        surfaceTintColor: Colors.transparent,
        backgroundColor: dark ? const Color(0xFF1C1C1E) : Colors.white),
    bottomSheetTheme: BottomSheetThemeData(
        surfaceTintColor: Colors.transparent,
        backgroundColor: bg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30)))),
    dividerTheme: DividerThemeData(color: dark ? Colors.white10 : const Color(0x14000000), thickness: 1),
    actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (c) => const CrystalBack()),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: dark ? const Color(0xFF1C1C1E) : Colors.white,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: dark ? const Color(0xFF2A2A2C) : const Color(0xFFF6F1E4),
      headerForegroundColor: ink,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      foregroundColor: ink,
      titleTextStyle: TextStyle(fontFamily: kFont, fontSize: 19, fontWeight: FontWeight.w700, color: ink),
    ),
  );
}

// ───────────────────────── short words after an action ─────────────────────────

OverlayEntry? _toastEntry;
Timer? _toastTimer;

/// A light capsule at the top of the screen: a green tick, or a quiet gold mark when something failed.
void toast(BuildContext c, String m, {bool bad = false}) {
  final overlay = Overlay.maybeOf(c, rootOverlay: true);
  if (overlay == null) return;
  _toastTimer?.cancel();
  _toastEntry?.remove();
  final dark = isDark(c);
  final entry = OverlayEntry(
    builder: (ctx) => Positioned(
      top: MediaQuery.of(ctx).padding.top + 8,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, -14 * (1 - v)), child: child)),
            child: Material(
              color: dark ? const Color(0xFF202022) : const Color(0xFFF7F4EC),
              elevation: 6,
              shadowColor: Colors.black38,
              shape: const StadiumBorder(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Directionality(
                  textDirection: uiDir,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(bad ? Icons.info_rounded : Icons.check_circle_rounded, color: bad ? kGoldDeep : kGreen, size: 22),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(m,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontFamily: kFont,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                              decoration: TextDecoration.none,
                              color: dark ? const Color(0xFFE9E3D2) : const Color(0xFF1C1810))),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  _toastEntry = entry;
  overlay.insert(entry);
  _toastTimer = Timer(const Duration(milliseconds: 2400), () {
    if (_toastEntry == entry) {
      entry.remove();
      _toastEntry = null;
    }
  });
}

// ───────────────────────── crystal ─────────────────────────

/// Crystal: what is behind shows through, blurred, under a bright edge.
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final double tint;
  final bool lifted;
  const Glass({super.key, required this.child, this.radius = 28, this.tint = 1, this.lifted = true});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final r = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: lifted
            ? [
                BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.35 : 0.10), blurRadius: 22, offset: const Offset(0, 8)),
                BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.2 : 0.04), blurRadius: 3, offset: const Offset(0, 1)),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [Colors.white.withValues(alpha: 0.16 * tint), Colors.white.withValues(alpha: 0.07 * tint)]
                    : [Colors.white.withValues(alpha: (0.82 * tint).clamp(0.0, 1.0)), Colors.white.withValues(alpha: (0.62 * tint).clamp(0.0, 1.0))],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.18 : 0.9), width: 1.2),
            ),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    );
  }
}

/// The beat of a button under the finger: it sinks a little, then springs back.
class Pulse extends StatefulWidget {
  final Widget child;
  final double low;
  const Pulse({super.key, required this.child, this.low = 0.95});
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> {
  bool _down = false;
  void _set(bool v) {
    if (mounted && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? widget.low : 1,
          duration: Duration(milliseconds: _down ? 90 : 460),
          curve: _down ? Curves.easeOut : Curves.elasticOut,
          child: widget.child,
        ),
      );
}

/// A round crystal button, one size everywhere.
class GlassCircle extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  final String? tip;
  const GlassCircle(this.icon, {super.key, this.onTap, this.size = 46, this.color, this.tip});
  @override
  Widget build(BuildContext context) {
    final w = Pulse(
      low: 0.9,
      child: Glass(
        radius: size / 2,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.48, color: color ?? inkOf(context))),
        ),
      ),
    );
    return tip == null ? w : Tooltip(message: tip!, child: w);
  }
}

/// The round way-back button: white and a little see-through, like the phone's.
class CrystalBack extends StatelessWidget {
  const CrystalBack({super.key});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.3 : 0.10), blurRadius: 12, offset: const Offset(0, 3))],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [Colors.white.withValues(alpha: 0.18), Colors.white.withValues(alpha: 0.09)]
                    : [Colors.white.withValues(alpha: 0.86), Colors.white.withValues(alpha: 0.64)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.18 : 0.95), width: 1),
            ),
            child: Icon(uiRtl ? CupertinoIcons.chevron_right : CupertinoIcons.chevron_left, size: 21, color: inkOf(context)),
          ),
        ),
      ),
    );
  }
}

/// A strip of places with one lens that slides to the chosen one and follows the finger.
class LensTabs extends StatefulWidget {
  final List<String> items;
  final int selected;
  final ValueChanged<int> onChanged;
  final List<Color?>? tones;
  final double height;
  const LensTabs({super.key, required this.items, required this.selected, required this.onChanged, this.tones, this.height = 44});
  @override
  State<LensTabs> createState() => _LensTabsState();
}

class _LensTabsState extends State<LensTabs> {
  int? _drag;
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final idle = dark ? const Color(0xFFB9AE96) : const Color(0xFF6E6A62);
    final n = widget.items.length;
    final at = _drag ?? widget.selected;
    Color toneAt(int i) => widget.tones?[i] ?? toneOf(context);
    return Container(
      height: widget.height,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark ? Colors.white.withValues(alpha: 0.08) : const Color(0x12000000),
        borderRadius: BorderRadius.circular(widget.height / 2),
      ),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / n;
        // right to left: the first place is at the right
        int idx(double dx) => ((uiRtl ? c.maxWidth - dx : dx) / w).floor().clamp(0, n - 1);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final i = idx(d.localPosition.dx);
            if (i != widget.selected) {
              HapticFeedback.selectionClick();
              widget.onChanged(i);
            }
          },
          onHorizontalDragStart: (d) => setState(() => _drag = idx(d.localPosition.dx)),
          onHorizontalDragUpdate: (d) {
            final i = idx(d.localPosition.dx);
            if (i != _drag) {
              HapticFeedback.selectionClick();
              setState(() => _drag = i);
            }
          },
          onHorizontalDragCancel: () => setState(() => _drag = null),
          onHorizontalDragEnd: (_) {
            final i = _drag;
            setState(() => _drag = null);
            if (i != null && i != widget.selected) widget.onChanged(i);
          },
          child: Stack(clipBehavior: Clip.none, children: [
            AnimatedPositionedDirectional(
              duration: Duration(milliseconds: _drag == null ? 340 : 150),
              curve: _drag == null ? Curves.easeOutBack : Curves.easeOut,
              start: at * w - (_drag == null ? 0 : 3),
              top: _drag == null ? 0 : -3,
              bottom: _drag == null ? 0 : -3,
              width: w + (_drag == null ? 0 : 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: dark ? Colors.white.withValues(alpha: _drag == null ? 0.16 : 0.24) : Colors.white,
                  borderRadius: BorderRadius.circular(widget.height / 2 - 3),
                  border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.14 : 1)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: _drag == null ? 0.08 : 0.18), blurRadius: _drag == null ? 8 : 16, offset: const Offset(0, 3))
                  ],
                ),
              ),
            ),
            Row(children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(widget.items[i],
                            maxLines: 1,
                            style: TextStyle(
                                fontSize: 14, fontWeight: i == at ? FontWeight.w700 : FontWeight.w500, color: i == at ? toneAt(i) : idle)),
                      ),
                    ),
                  ),
                ),
            ]),
          ]),
        );
      }),
    );
  }
}

// ───────────────────────── crystal menus ─────────────────────────

class MenuItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? color;
  const MenuItem(this.value, this.label, [this.icon, this.color]);
}

/// A crystal menu that opens out of its button; a finger held down slides over the rows and the
/// row under it lights, and lifting the finger chooses it.
Future<T?> showGlassMenu<T>(BuildContext context, Offset at, List<MenuItem<T>> items) {
  HapticFeedback.selectionClick();
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '',
    barrierColor: Colors.black.withValues(alpha: 0.08),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (ctx, a, _) => _GlassMenu<T>(at: at, items: items, anim: a),
  );
}

/// Opens the crystal menu out of the widget [c] belongs to.
Future<T?> showGlassMenuFrom<T>(BuildContext c, List<MenuItem<T>> items) {
  final box = c.findRenderObject() as RenderBox;
  final at = box.localToGlobal(box.size.center(Offset.zero));
  return showGlassMenu<T>(c, at, items);
}

class _GlassMenu<T> extends StatefulWidget {
  final Offset at;
  final List<MenuItem<T>> items;
  final Animation<double> anim;
  const _GlassMenu({required this.at, required this.items, required this.anim});
  @override
  State<_GlassMenu<T>> createState() => _GlassMenuState<T>();
}

class _GlassMenuState<T> extends State<_GlassMenu<T>> {
  static const _rowH = 50.0;
  int? _hot;

  // a finger resting on a row brings its explanation, and lifting it then chooses nothing
  Timer? _holdT;
  bool _held = false;
  String? _tip;
  void _watch(int? i) {
    _holdT?.cancel();
    _held = false;
    if (_tip != null) _tip = null;
    if (i == null) return;
    final a = aboutOf(widget.items[i].label);
    if (a == null) return;
    _holdT = Timer(const Duration(milliseconds: 650), () {
      if (!mounted || _hot != i) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _held = true;
        _tip = a;
      });
    });
  }

  @override
  void dispose() {
    _holdT?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final dark = isDark(context);
    const w = 260.0;
    final maxH = mq.size.height - mq.padding.top - mq.padding.bottom - 40;
    final h = math.min(widget.items.length * _rowH + 12, maxH);
    final left = (widget.at.dx - w / 2).clamp(12.0, mq.size.width - w - 12);
    final roomBelow = mq.size.height - mq.padding.bottom - 12 - (widget.at.dy + 18);
    final down = roomBelow >= h || widget.at.dy < mq.size.height / 2;
    var top = down ? widget.at.dy + 18 : widget.at.dy - 18 - h;
    top = top.clamp(mq.padding.top + 8, mq.size.height - mq.padding.bottom - h - 8);
    final ax = ((widget.at.dx - left) / w) * 2 - 1;
    final scroll = widget.items.length * _rowH + 12 > maxH;
    int? rowAt(Offset p) {
      final i = ((p.dy - 6) / _rowH).floor();
      return (i < 0 || i >= widget.items.length || p.dx < 0 || p.dx > w) ? null : i;
    }

    void pick(int? i) {
      _holdT?.cancel();
      if (_held) {
        _held = false;
        return;
      }
      if (i == null) return;
      HapticFeedback.selectionClick();
      Navigator.of(context).pop(widget.items[i].value);
    }

    Widget row(int i) {
      final it = widget.items[i];
      final c = it.color ?? inkOf(context);
      return AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        height: _rowH,
        margin: const EdgeInsets.symmetric(horizontal: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _hot == i ? (dark ? Colors.white.withValues(alpha: 0.14) : Colors.black.withValues(alpha: 0.07)) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(children: [
          if (it.icon != null) ...[Icon(it.icon, size: 21, color: c), const SizedBox(width: 12)],
          Expanded(
            child: Text(it.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: kFont, fontSize: 15.5, fontWeight: FontWeight.w500, decoration: TextDecoration.none, color: c)),
          ),
        ]),
      );
    }

    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < widget.items.length; i++) row(i)]),
    );

    return Directionality(
      textDirection: uiDir,
      child: Stack(children: [
        Positioned(
          left: left,
          top: top,
          width: w,
          height: h,
          child: AnimatedBuilder(
            animation: widget.anim,
            builder: (_, child) {
              final v = Curves.easeOutBack.transform(widget.anim.value.clamp(0.0, 1.0));
              return Opacity(
                opacity: widget.anim.value.clamp(0.0, 1.0),
                child: Transform.scale(scale: 0.3 + 0.7 * v, alignment: Alignment(ax.clamp(-1.0, 1.0), down ? -1 : 1), child: child),
              );
            },
            child: Glass(
              radius: 26,
              tint: 1.1,
              child: scroll
                  ? ListView(padding: EdgeInsets.zero, children: [
                      for (var i = 0; i < widget.items.length; i++) InkWell(onTap: () => pick(i), child: row(i)),
                    ])
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanDown: (d) {
                        final i = rowAt(d.localPosition);
                        _watch(i);
                        setState(() => _hot = i);
                      },
                      onPanUpdate: (d) {
                        final i = rowAt(d.localPosition);
                        if (i != _hot) {
                          if (i != null) HapticFeedback.selectionClick();
                          _watch(i);
                          setState(() => _hot = i);
                        }
                      },
                      onPanCancel: () => setState(() => _hot = null),
                      onPanEnd: (_) => pick(_hot),
                      onTapUp: (d) => pick(rowAt(d.localPosition)),
                      child: body,
                    ),
            ),
          ),
        ),
        if (_tip != null)
          Positioned(
            left: left,
            width: w,
            top: down ? null : math.max(mq.padding.top + 4, top - 64),
            bottom: down ? math.max(mq.padding.bottom + 4, mq.size.height - top - h - 64) : null,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: const Color(0xF21F1B14), borderRadius: BorderRadius.circular(18)),
                child: Text(_tip!,
                    style: TextStyle(fontFamily: kFont, color: Colors.white, fontSize: 13, height: 1.5, fontWeight: FontWeight.w600, decoration: TextDecoration.none)),
              ),
            ),
          ),
      ]),
    );
  }
}

// ───────────────────────── grouped cards (like the phone's settings) ─────────────────────────

/// Rounded square with an icon, like grouped iOS settings.
class IconSquare extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  const IconSquare(this.icon, {super.key, this.color, this.size = 42});
  @override
  Widget build(BuildContext context) {
    final c = color ?? kGoldDeep;
    // a filled rounded tile with a white sign, like the rows of the iPhone's settings
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(c, Colors.white, 0.14)!, c]),
        borderRadius: BorderRadius.circular(size * 0.27),
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.58),
    );
  }
}

/// Each row's tile takes its own colour from one family, the same for the same icon wherever it
/// shows, so a page of rows is not all one colour. Red stays for what deletes.
Color rowTint(BuildContext context, IconData icon) {
  const tones = [0xFFFF9500, 0xFF34C759, 0xFF00C7BE, 0xFF30B0C7, 0xFF32ADE6, 0xFF007AFF, 0xFF5856D6, 0xFFAF52DE, 0xFFFF2D55, 0xFF8E8E93, 0xFFA2845E];
  final h = ((icon.codePoint * 2654435761) & 0x7fffffff) >> 7;
  return Color(tones[h % tones.length]);
}

/// A small rounded button with a word, for the tops of pages, all of one look.
class TopPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const TopPill({super.key, required this.icon, required this.label, required this.onTap, this.color, this.onLongPress});
  @override
  Widget build(BuildContext context) {
    final c = color ?? toneOf(context);
    return Material(
      color: c.withValues(alpha: isDark(context) ? 0.16 : 0.09),
      shape: StadiumBorder(side: BorderSide(color: c.withValues(alpha: 0.3))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c)),
          ]),
        ),
      ),
    );
  }
}

/// A titled group of rows. Each row is its own rounded card, set apart from the next one.
class GroupCard extends StatelessWidget {
  final String? title;
  final Widget? action;
  final List<Widget> children;
  final EdgeInsets padding;
  const GroupCard({super.key, this.title, this.action, required this.children, this.padding = const EdgeInsets.fromLTRB(16, 6, 16, 10)});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final shown = children.where((w) => w is! SizedBox || (w.width ?? 1) != 0 || (w.height ?? 1) != 0).toList();
    return Padding(
      padding: padding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
            child: Row(children: [
              Expanded(child: Text(title!, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: toneOf(context)))),
              if (action != null) action!,
            ]),
          ),
        if (shown.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1C1C1E) : Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(26),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: EdgeInsetsDirectional.only(start: shown[i] is GroupTile ? 62 : 16, end: 16),
                    child: Container(height: 0.6, color: dark ? Colors.white12 : const Color(0x1F3C3C43)),
                  ),
                shown[i],
              ],
            ]),
          ),
      ]),
    );
  }
}

class GroupTile extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  const GroupTile({super.key, required this.icon, this.color, required this.title, this.subtitle, this.trailing, this.onTap, this.titleColor});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(children: [
            IconSquare(icon, size: 32, color: color == kRed ? const Color(0xFFFF3B30) : rowTint(context, icon)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w500, fontSize: 16.5, color: titleColor)),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: TextStyle(fontSize: 13, height: 1.4, color: mutedOf(context))),
                ],
              ]),
            ),
            const SizedBox(width: 8),
            trailing ?? (onTap != null ? Icon(uiRtl ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right, size: 18, color: mutedOf(context)) : const SizedBox.shrink()),
          ]),
        ),
      );
}

/// A row of selectable pills.
class Pills<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onChanged;
  final bool scroll;
  const Pills({super.key, required this.values, required this.selected, required this.label, required this.onChanged, this.scroll = false});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final tone = toneOf(context);
    Widget pill(T v) {
      final on = v == selected;
      return Pulse(
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onChanged(v);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: on
                  ? (dark ? Colors.white.withValues(alpha: 0.16) : Colors.white)
                  : (dark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.5)),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: on ? tone : (dark ? Colors.white12 : Colors.white), width: on ? 1.5 : 1.2),
              boxShadow: on ? [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 10, offset: const Offset(0, 3))] : null,
            ),
            child: Text(label(v),
                style: TextStyle(color: on ? tone : inkOf(context), fontWeight: on ? FontWeight.w700 : FontWeight.w500, fontSize: 14)),
          ),
        ),
      );
    }

    if (scroll) {
      return SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          itemCount: values.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Center(child: pill(values[i])),
        ),
      );
    }
    return Wrap(spacing: 8, runSpacing: 8, children: [for (final v in values) pill(v)]);
  }
}

/// The app's own button: a clean rounded face of glass. [soft] is the second button beside a chief one;
/// [color] gives it a tone of its own (green for what he is owed, red for what he owes).
class SoftButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool soft;
  final Color? color;
  final double height;
  const SoftButton({super.key, required this.label, this.icon, this.onTap, this.soft = false, this.color, this.height = 54});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final r = BorderRadius.circular(height / 2);
    final List<Color> faces;
    final Color ink;
    if (color != null) {
      // a clear glass button with the word in its colour, like the buttons of «تبيان القرآن»
      faces = dark
          ? [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0.08)]
          : [Colors.white.withValues(alpha: 0.92), Colors.white.withValues(alpha: 0.72)];
      ink = color!;
    } else if (soft) {
      faces = dark
          ? [Colors.white.withValues(alpha: 0.16), Colors.white.withValues(alpha: 0.08)]
          : [Colors.white.withValues(alpha: 0.92), Colors.white.withValues(alpha: 0.72)];
      ink = inkOf(context);
    } else {
      faces = dark
          ? [const Color(0xFFF6F4EF), const Color(0xFFE6E2DA)]
          : [const Color(0xFF332B20), const Color(0xFF1F1B14)];
      ink = dark ? Colors.black : Colors.white;
    }
    final off = onTap == null;
    return Opacity(
      opacity: off ? 0.45 : 1,
      child: Pulse(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: r,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.25 : 0.09), blurRadius: 16, offset: const Offset(0, 5))],
          ),
          child: ClipRRect(
            borderRadius: r,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Material(
                color: Colors.transparent,
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: faces),
                    border: Border.all(color: Colors.white.withValues(alpha: (soft || color != null) && !dark ? 0.95 : 0.22), width: 1),
                  ),
                  child: InkWell(
                    borderRadius: r,
                    onTap: off
                        ? null
                        : () {
                            HapticFeedback.lightImpact();
                            onTap!();
                          },
                    child: SizedBox(
                      height: height,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        if (icon != null) ...[Icon(icon, color: ink, size: 21), const SizedBox(width: 8)],
                        Flexible(
                            child: Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: ink))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The big title at the top of a main page, with its round buttons beside it in one white capsule.
class PageHead extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  const PageHead({super.key, required this.title, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 22, 6),
      child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, height: 1.3))),
        if (actions.isNotEmpty)
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(26),
              boxShadow: dark ? null : const [BoxShadow(color: Color(0x145A4020), blurRadius: 12, offset: Offset(0, 3))],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
      ]),
    );
  }
}

/// A gentle card that explains something once; it stays until he closes it.
class HintCard extends StatelessWidget {
  final String text;
  final IconData icon;
  final VoidCallback onClose;
  const HintCard({super.key, required this.text, required this.icon, required this.onClose});
  @override
  Widget build(BuildContext context) {
    final tone = toneOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
        decoration: BoxDecoration(
          color: tone.withValues(alpha: isDark(context) ? 0.14 : 0.09),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: tone.withValues(alpha: 0.22)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, color: tone, size: 22)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.8, height: 1.6, fontWeight: FontWeight.w500))),
          InkWell(
            customBorder: const CircleBorder(),
            onTap: onClose,
            child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.close_rounded, size: 22, color: mutedOf(context))),
          ),
        ]),
      ),
    );
  }
}

/// A yes/no question in the app's own look.
Future<bool> confirm(BuildContext c, String title, String body, {String? yes, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      content: Text(body, style: const TextStyle(height: 1.6)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('إلغاء'))),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes ?? tr('نعم'), style: TextStyle(color: danger ? kRed : null, fontWeight: FontWeight.w700))),
      ],
    ),
  );
  return r ?? false;
}

/// Asks for one line of text.
Future<String?> askText(BuildContext c, String title, {String initial = '', String hint = '', TextInputType? type, int lines = 1}) {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: lines > 1 ? TextInputType.multiline : type,
        minLines: 1,
        maxLines: lines,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: lines > 1 ? null : (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء'))),
        TextButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: Text(tr('حفظ'), style: const TextStyle(fontWeight: FontWeight.w700))),
      ],
    ),
  );
}

/// The circle with the first letter of a name, in a colour of its own that never changes for that name.
class NameCircle extends StatelessWidget {
  final String name;
  final double size;
  const NameCircle(this.name, {super.key, this.size = 44});
  static const _tones = [
    Color(0xFFB08A3E),
    Color(0xFF3E7C6B),
    Color(0xFF5B6FA8),
    Color(0xFFA8605B),
    Color(0xFF7A5BA8),
    Color(0xFF4F8AA0),
    Color(0xFF8A7A4F),
    Color(0xFF6B8A3E),
  ];
  @override
  Widget build(BuildContext context) {
    final t = name.trim();
    // the first letter of the name itself, not of a title before it («الشيخ», «العلامة»)
    final bare = t.replaceFirst(RegExp(r'^(الشيخ|العلامة|العلّامة|فضيلة|الإمام)\s+'), '').trim();
    final letter = bare.isEmpty ? tr('؟') : bare.characters.first;
    var h = 0;
    for (final r in t.runes) {
      h = (h * 31 + r) & 0x7fffffff;
    }
    final c = _tones[h % _tones.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(c, Colors.white, 0.18)!, c]),
      ),
      child: Text(letter, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.42, height: 1.2)),
    );
  }
}

/// Room to leave at the end of a page so the last line is not under the floating bar.
double barRoom(BuildContext c) => MediaQuery.of(c).padding.bottom + 24;


/// A search capsule like the iPhone's: a glass sign, the words, and a cross that clears them.
class SearchPill extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  const SearchPill({super.key, required this.controller, required this.hint, required this.onChanged, this.autofocus = true});
  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: dark ? null : const [BoxShadow(color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 4))],
      ),
      padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
      child: Row(children: [
        Icon(CupertinoIcons.search, size: 20, color: mutedOf(context)),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            onChanged: onChanged,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
                hintText: hint,
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero),
          ),
        ),
        if (controller.text.isNotEmpty)
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(CupertinoIcons.xmark_circle_fill, size: 19, color: mutedOf(context)),
            onPressed: () {
              controller.clear();
              onChanged('');
            },
          ),
      ]),
    );
  }
}
