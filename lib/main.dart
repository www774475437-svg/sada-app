import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'data/api.dart';
import 'services/account.dart';
import 'services/downloads.dart';
import 'services/live.dart';
import 'services/forum.dart';
import 'services/more.dart';
import 'services/notice.dart';
import 'services/push.dart';
import 'services/store.dart';
import 'ui/home.dart';
import 'ui/forum.dart';
import 'ui/profile.dart';
import 'ui/kit.dart';
import 'ui/library_tab.dart';
import 'ui/live_tab.dart';
import 'ui/more.dart';
import 'ui/nav.dart';
import 'ui/parts.dart' show openLink;
import 'ui/player_ui.dart';
import 'ui/search.dart';
import 'ui/sheikhs_tab.dart';
import 'ui/staff.dart' show inviteFromClipboard;
import 'ui/live_room.dart';
import 'ui/live_studio.dart';
import 'ui/reports.dart';
import 'ui/series_page.dart';
import 'ui/sheikh_page.dart';

/// True in the copy built as a file for Android, outside the stores.
const kSideload = bool.fromEnvironment('APK');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Store.I.load();
  await Downloads.I.load();
  Lives.I.start();
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'com.abualathari.sada.audio',
      androidNotificationChannelName: 'تشغيل الدروس',
      androidNotificationOngoing: true,
    );
  } catch (_) {}
  // the list kept on the phone shows at once; the fresh one follows
  Library.I.load();
  Library.I.opened();
  Account.I.init();
  Notice.I.start();
  Push.I.start();
  More.I.load();
  Forum.I.load();
  runApp(const SadaApp());
}

class SadaApp extends StatelessWidget {
  const SadaApp({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Store.I,
        builder: (context, _) {
          final m = Store.I.themeMode;
          return MaterialApp(
            title: 'صدى السلفية',
            debugShowCheckedModeBanner: false,
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: buildTheme(false),
            darkTheme: buildTheme(true),
            themeMode: m == 1 ? ThemeMode.light : (m == 2 ? ThemeMode.dark : ThemeMode.system),
            builder: (context, child) {
              // a wide screen keeps a phone's comfortable width in the middle
              final mq = MediaQuery.of(context);
              const maxW = 720.0;
              if (child == null || mq.size.width <= maxW) return child ?? const SizedBox.shrink();
              return ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: Center(
                  child: SizedBox(
                    width: maxW,
                    child: MediaQuery(data: mq.copyWith(size: Size(maxW, mq.size.height)), child: ClipRect(child: child)),
                  ),
                ),
              );
            },
            home: kSideload ? const _ApkGate() : const Shell(),
          );
        },
      );
}

/// The frame of the app: the pages in the middle, and under them the player's strip and the main bar,
/// which stay in place on every page.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _nav = GlobalKey<NavigatorState>();
  final _tabs = GlobalKey<_TabsState>();
  int _i = 0;
  bool _small = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // a tapped notification: a live lesson opens its room
    Push.I.attach((d) {
      final id = '${d['live'] ?? ''}';
      if (id.isNotEmpty && mounted) Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => LiveRoomPage(id: id)));
      if (d['tab'] == 'live' && mounted) _show(2);
    });
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) inviteFromClipboard(context);
    });
    // one light request: did a reply come to his reports or questions?
    Future.delayed(const Duration(seconds: 5), () async {
      await More.I.checkInbox();
      final n = More.I.replies + More.I.answers;
      if (n > 0 && mounted) toast(context, 'وصلك $n رد على بلاغاتك وأسئلتك. تجده في «المزيد».');
    });
    // pictures of single pages, for checking their look (empty in every real build)
    final shot = kIsWeb && const bool.fromEnvironment('SHOTS') ? (Uri.base.queryParameters['shot'] ?? '') : '';
    LiveRoom.shotHost = kIsWeb && const bool.fromEnvironment('SHOTS') && Uri.base.queryParameters['host'] == '1';
    if (shot.isNotEmpty) {
      Future.delayed(const Duration(seconds: 6), () {
        if (!mounted) return;
        final sh = Library.I.sheikhs.isEmpty ? null : Library.I.sheikhs.first;
        final Widget page = shot == 'studio'
            ? const LiveStudioPage()
            : shot == 'editor'
                ? const LiveEditorPage(id: 'p1')
                : shot == 'stats'
                    ? const LiveStatsPage()
                    : shot == 'sheikh' && sh != null
                        ? SheikhPage(sh)
                        : shot == 'series' && sh != null
                            ? SeriesPage(sh.series.first)
                            : shot == 'reports'
                                ? const MyRepliesPage()
                                : shot == 'forum'
                                    ? const ForumPage()
                                    : shot == 'fmod'
                                        ? const ForumModPage()
                                        : shot == 'me'
                                            ? const MyPage()
                                : LiveRoomPage(id: 'abc123');
        Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => page));
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && mounted) inviteFromClipboard(context);
  }

  void _show(int i) {
    final nav = _nav.currentState;
    final deep = nav?.canPop() ?? false;
    if (deep) nav!.popUntil((r) => r.isFirst);
    if (i == _i && !deep) {
      _tabs.currentState?.toTop(i);
    }
    setState(() {
      _i = i;
      _small = false;
    });
    _tabs.currentState?.show(i);
  }

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n.direction == ScrollDirection.reverse && !_small && n.metrics.pixels > 40) {
      setState(() => _small = true);
    } else if (n.direction == ScrollDirection.forward && _small) {
      setState(() => _small = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, _) {
          if (did) return;
          final nav = _nav.currentState;
          if (nav != null && nav.canPop()) {
            nav.pop();
          } else if (_i != 0) {
            _show(0);
          }
        },
        child: Scaffold(
          extendBody: true,
          body: NotificationListener<UserScrollNotification>(
            onNotification: _onScroll,
            child: Navigator(
              key: _nav,
              onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _Tabs(key: _tabs, onAllSheikhs: () => _show(1))),
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const MiniPlayer(),
              ListenableBuilder(
                listenable: Lives.I,
                builder: (context, _) => NavBar(
                liveOn: Lives.I.live.isNotEmpty,
                selected: _i,
                collapsed: _small,
                onExpand: () => setState(() => _small = false),
                onTap: _show,
                onAdd: () {
                  final nav = _nav.currentState;
                  nav?.push(MaterialPageRoute(builder: (_) => const SearchPage()));
                },
              )),
            ]),
          ),
        ),
      );
}

class _Tabs extends StatefulWidget {
  final VoidCallback onAllSheikhs;
  const _Tabs({super.key, required this.onAllSheikhs});
  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> with SingleTickerProviderStateMixin {
  int _i = 0;
  final _scroll = [for (var i = 0; i < 5; i++) ScrollController()];
  late final AnimationController _fade = AnimationController(vsync: this, duration: const Duration(milliseconds: 220), value: 1);

  void show(int i) {
    if (i == _i) return;
    setState(() => _i = i);
    _fade.forward(from: 0.3);
  }

  void toTop(int i) {
    final c = _scroll[i];
    if (c.hasClients) c.animateTo(0, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    for (final c in _scroll) {
      c.dispose();
    }
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: FadeTransition(
          opacity: _fade,
          child: IndexedStack(index: _i, children: [
            HomeTab(onAllSheikhs: widget.onAllSheikhs, controller: _scroll[0]),
            SheikhsTab(controller: _scroll[1]),
            LiveTab(controller: _scroll[2]),
            LibraryTab(controller: _scroll[3]),
            MoreTab(controller: _scroll[4]),
          ]),
        ),
      );
}

/// In the copy installed from a file: when the developer stops it, nothing opens but a page that sends
/// its people to the store.
class _ApkGate extends StatelessWidget {
  const _ApkGate();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Notice.I,
        builder: (context, _) {
          if (!Notice.I.apkStop) return const Shell();
          final link = Notice.I.apkPlay;
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    width: 104,
                    height: 104,
                    decoration: const BoxDecoration(shape: BoxShape.circle),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
                  ),
                  const SizedBox(height: 24),
                  Text(link.isEmpty ? 'توقفت هذه النسخة' : 'انتقل التطبيق إلى المتجر', textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Text(
                      link.isEmpty
                          ? 'هذه النسخة لم تعد تعمل. تابع قناة المؤسسة لتعرف النسخة الجديدة.'
                          : 'هذه النسخة لم تعد تعمل. احذف هذا التطبيق من جوالك أولًا، ثم نزّله من متجر جوجل بلاي.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15.5, height: 1.8, fontWeight: FontWeight.w500, color: mutedOf(context))),
                  const SizedBox(height: 28),
                  if (link.isNotEmpty) SoftButton(label: 'افتح جوجل بلاي', icon: Icons.shop_outlined, onTap: () => openLink(context, link)),
                ]),
              ),
            ),
          );
        },
      );
}
