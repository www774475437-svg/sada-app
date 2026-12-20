import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../services/account.dart';
import '../services/forum.dart';
import '../services/store.dart';
import 'dev_panel.dart';
import '../services/downloads.dart';
import '../services/notice.dart';
import '../services/push.dart';
import 'assistant.dart';
import 'library_tab.dart';
import 'messages.dart';
import 'profile.dart';
import 'forum.dart';
import 'kit.dart';
import 'reports.dart';
import '../services/more.dart';
import 'parts.dart';
import 'pages.dart';
import 'sign_in.dart';
import 'staff.dart';

const kVersion = String.fromEnvironment('BUILD', defaultValue: '1');
const kDeveloperLink = 'https://t.me/alhsaar4';

/// The last tab: the account, the look, the supervisors' work, and what the app is.
class MoreTab extends StatefulWidget {
  final ScrollController controller;
  const MoreTab({super.key, required this.controller});
  @override
  State<MoreTab> createState() => _MoreTabState();
}

class _MoreTabState extends State<MoreTab> {
  int _taps = 0;
  DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);

  /// Fifteen touches on the version open the developer's panel, for the developer's account alone.
  Future<void> _versionTap() async {
    final now = DateTime.now();
    if (now.difference(_lastTap).inSeconds > 3) _taps = 0;
    _lastTap = now;
    _taps++;
    if (_taps < 15) return;
    _taps = 0;
    HapticFeedback.mediumImpact();
    await Account.I.init();
    if (!mounted) return;
    if (!Account.I.signedIn) {
      await ensureAccount(context, why: 'خانة المطوّر تُفتح بحساب المطوّر.');
      if (!mounted) return;
    }
    if (Account.I.isDev) {
      push(context, const DevPanel());
    } else {
      toast(context, 'هذه الخانة لحساب المطوّر فقط.', bad: true);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'حذف الحساب', 'يُحذف حسابك واسمك ورسائلك إلى الإدارة نهائيًا، ولا يمكن التراجع. مفضلتك تبقى في جهازك.', yes: 'حذف الحساب', danger: true)) return;
    final e = await Account.I.deleteForever();
    if (!mounted) return;
    toast(context, e == null ? 'حُذف الحساب' : (e.isEmpty ? 'لم يكتمل الحذف.' : e), bad: e != null);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: Listenable.merge([Account.I, Store.I, Notice.I, Downloads.I, More.I, Forum.I]),
      builder: (context, _) {
        final a = Account.I;
        return ListView(
          controller: widget.controller,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          padding: EdgeInsets.only(top: top, bottom: barRoom(context)),
          children: [
            const PageHead(title: 'المزيد'),
            // the account
            Sheet(
              onTap: () => push(context, const MyPage()),
              child: Row(children: [
                a.complete
                    ? FAvatar(a.name, ((Forum.I.me['photo'] as num?) ?? 0).toInt(), size: 56)
                    : Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: mutedOf(context).withValues(alpha: 0.16)),
                        child: Icon(CupertinoIcons.square_arrow_left, color: mutedOf(context), size: 28)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.complete ? a.name : 'تسجيل الدخول', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.4)),
                    const SizedBox(height: 2),
                    Text(a.complete ? 'صفحتي: استماعك وملاحظاتك ومفضلتك' : 'صفحتي، وبالحساب تكتب في المنتدى وتراسل',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: mutedOf(context))),
                  ]),
                ),
                Icon(CupertinoIcons.chevron_left, size: 17, color: mutedOf(context)),
              ]),
            ),
            if (a.complete)
              GroupCard(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), children: [
                GroupTile(
                  icon: CupertinoIcons.pencil,
                  title: 'تغيير الاسم',
                  onTap: () async {
                    final v = await askText(context, 'اسمك', initial: a.name, hint: 'الاسم');
                    if (v == null || v == a.name) return;
                    final e = await a.saveName(v);
                    if (context.mounted) toast(context, e ?? 'حُفظ الاسم', bad: e != null);
                  },
                ),
                GroupTile(
                  icon: CupertinoIcons.square_arrow_right,
                  title: 'تسجيل الخروج',
                  onTap: () async {
                    if (await confirm(context, 'تسجيل الخروج', 'تخرج من حسابك في هذا الجهاز.', yes: 'خروج')) await a.signOut();
                  },
                ),
              ]),

            GroupCard(title: 'المظهر', children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: LensTabs(items: const ['حسب الجهاز', 'فاتح', 'ليلي'], selected: Store.I.themeMode, onChanged: Store.I.setTheme),
              ),
            ]),

            if (Push.I.supported)
              ListenableBuilder(
                listenable: Push.I,
                builder: (context, _) => GroupCard(title: 'الإشعارات', children: [
                  for (final e in Push.topics.entries)
                    GroupTile(
                      icon: e.key == 'live' ? CupertinoIcons.dot_radiowaves_left_right : CupertinoIcons.bell_fill,
                      color: e.key == 'live' ? kRed : null,
                      title: e.value,
                      subtitle: e.key == 'live' ? 'يصلك تنبيه ولو كان التطبيق مغلقًا' : null,
                      trailing: Switch(value: Push.I.on[e.key] == true, onChanged: (v) => Push.I.set(e.key, v)),
                    ),
                  if (!Push.I.allowed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text('الإشعارات ممنوعة لهذا التطبيق في جوالك. اسمح بها من إعدادات الجوال.', style: TextStyle(fontSize: 12.5, color: kRed.withValues(alpha: .9))),
                    ),
                ]),
              ),

            GroupCard(title: 'التواصل', children: [
              GroupTile(
                icon: CupertinoIcons.envelope_fill,
                title: 'مراسلة الإدارة',
                subtitle: 'اكتب سؤالك أو ملاحظتك، ويردّ عليك المشرفون',
                onTap: () async {
                  if (!await ensureAccount(context, why: 'سجّل الدخول لتكتب إلى الإدارة ويصلك ردّها.')) return;
                  if (context.mounted) pushOver(context, ChatPage(uid: Account.I.uid, title: 'مراسلة الإدارة', asStaff: false));
                },
              ),
              if (!Forum.I.hidden || a.isStaff)
                GroupTile(
                  icon: CupertinoIcons.chat_bubble_2_fill,
                  title: 'المنتدى',
                  subtitle: Forum.I.unread > 0 ? '${fig(Forum.I.unread)} رسالة جديدة' : (Forum.I.open ? 'مجلس المتابعين: فوائد وأسئلة ونقاش بأدب' : 'مغلق الآن للكتابة، ومفتوح للقراءة'),
                  onTap: () => pushOver(context, const ForumPage()),
                ),
              GroupTile(icon: CupertinoIcons.lightbulb_fill, title: 'اسأل المساعد', subtitle: 'يدلّك على الدرس بكلامك', onTap: () => pushOver(context, const AssistantPage())),
              if (a.signedIn)
                GroupTile(
                  icon: CupertinoIcons.tray_arrow_down_fill,
                  title: 'بلاغاتي وأسئلتي',
                  subtitle: More.I.replies + More.I.answers > 0 ? 'وصلك ${fig(More.I.replies + More.I.answers)} رد جديد' : 'ما أبلغت عنه، وما سألت المشايخ، وردودهم',
                  trailing: More.I.replies + More.I.answers > 0 ? const Icon(CupertinoIcons.circle_fill, color: kRed, size: 10) : null,
                  onTap: () => push(context, const MyRepliesPage()),
                ),
              // a sheikh let this account read and answer his questions
              for (final q in More.I.qaFor)
                GroupTile(
                  icon: CupertinoIcons.question_circle_fill,
                  color: kGreen,
                  title: 'أسئلة ${q['who']}',
                  subtitle: (q['n'] as num? ?? 0) > 0 ? '${fig((q['n'] as num).toInt())} سؤالًا ينتظر الجواب' : 'أذن لك الشيخ أن تقرأ أسئلة الناس إليه وتجيب',
                  onTap: () => push(context, SheikhQuestionsPage(host: '${q['host']}', who: '${q['who']}')),
                ),
            ]),

            GroupCard(title: 'الاستماع', children: [
              GroupTile(
                icon: CupertinoIcons.arrow_down_circle_fill,
                title: 'التنزيلات',
                subtitle: Downloads.I.items.isEmpty ? 'ما تنزّله تسمعه بلا إنترنت' : '${lessonsOf(Downloads.I.items.length)} · ${Downloads.size(Downloads.I.bytes)}',
                onTap: () => push(context, const DownloadsPage()),
              ),
              GroupTile(
                icon: CupertinoIcons.clock_fill,
                title: 'مسح سجل الاستماع',
                subtitle: 'يزيل «تابع الاستماع» من الصفحة الأولى',
                onTap: () async {
                  if (await confirm(context, 'مسح سجل الاستماع', 'تُزال السلاسل التي استمعت إليها من «تابع الاستماع».', yes: 'مسح')) {
                    Store.I.forgetRecent();
                    if (context.mounted) toast(context, 'مُسح السجل');
                  }
                },
              ),
            ]),

            if (a.isStaff)
              GroupCard(title: 'الإشراف', children: [
                GroupTile(icon: CupertinoIcons.tray_full_fill, title: 'رسائل المتابعين', subtitle: 'ما كتبوه إلى الإدارة، والردّ عليهم', onTap: () => push(context, const InboxPage())),
                GroupTile(
                  icon: CupertinoIcons.cloud_upload_fill,
                  title: 'رفع صوتية إلى القناة',
                  subtitle: 'تُنشر في قناة المؤسسة الأصل ثم تُرتَّب',
                  onTap: () => push(context, const UploadPage()),
                ),
                if (a.isGeneral) GroupTile(icon: CupertinoIcons.checkmark_shield_fill, title: 'المشرفون وطلبات الإشراف', onTap: () => push(context, const StaffPage())),
                if (a.isGeneral) GroupTile(icon: CupertinoIcons.bell_fill, title: 'إعلان للجميع', onTap: () => editNotice(context)),
                GroupTile(
                  icon: CupertinoIcons.exclamationmark_bubble_fill,
                  title: 'بلاغات الدروس',
                  subtitle: More.I.open > 0 ? '${fig(More.I.open)} بلاغًا ينتظر' : 'أخطاء أبلغ عنها المستمعون، والرد عليهم، وتصديرها ملفًا',
                  onTap: () => push(context, const LessonReportsPage()),
                ),
                GroupTile(icon: CupertinoIcons.checkmark_seal_fill, color: kGreen, title: 'سجلّ التوثيق', subtitle: 'من وثّق أي درس', onTap: () => push(context, const VerifyLogPage())),
                GroupTile(icon: CupertinoIcons.flag_fill, title: 'بلاغات المنتدى', onTap: () => push(context, const ReportsPage())),
                GroupTile(icon: CupertinoIcons.chart_bar_alt_fill, title: 'الإحصائيات', onTap: () => push(context, const StatsPage())),
                if (a.isDev) GroupTile(icon: CupertinoIcons.hammer_fill, title: 'خانة المطوّر', onTap: () => push(context, const DevPanel())),
              ])
            else
              GroupCard(title: 'الإشراف', children: [
                GroupTile(
                  icon: CupertinoIcons.shield_fill,
                  title: 'طلب الإشراف',
                  subtitle: 'لمن عنده رمز من الإدارة',
                  onTap: () => joinStaff(context),
                ),
              ]),

            GroupCard(title: 'المؤسسة', children: [
              GroupTile(icon: CupertinoIcons.paperplane_fill, title: 'قناة المؤسسة في تيليجرام', onTap: () => openLink(context, 'https://t.me/$kSourceChannel')),
              GroupTile(icon: CupertinoIcons.square_list_fill, title: 'القناة المرتبة', onTap: () => openLink(context, 'https://t.me/$kSortedChannel')),
              GroupTile(icon: CupertinoIcons.search_circle_fill, title: 'دليل الدروس في تيليجرام', subtitle: 'يجيبك عن الدروس والمشايخ', onTap: () => openLink(context, 'https://t.me/$kBot')),
            ]),

            GroupCard(title: 'التطبيق', children: [
              GroupTile(
                icon: CupertinoIcons.share_solid,
                title: 'شارك التطبيق',
                subtitle: 'الدالّ على الخير كفاعله',
                onTap: () => Share.share('تطبيق مؤسسة صدى السلفية: دروس المشايخ مرتبة شيخًا شيخًا وسلسلة سلسلة.\n$kApi/get'),
              ),
              GroupTile(icon: CupertinoIcons.chat_bubble_text_fill, title: 'تواصل مع المطوّر', subtitle: 'أبو عبد الرحمن الأثري', onTap: () => openLink(context, kDeveloperLink)),
              GroupTile(icon: CupertinoIcons.lock_shield_fill, title: 'سياسة الخصوصية', onTap: () => push(context, const PrivacyPage())),
              GroupTile(icon: CupertinoIcons.info_circle_fill, title: 'عن التطبيق', onTap: () => push(context, const AboutPage())),
              if (a.signedIn) GroupTile(icon: CupertinoIcons.trash_fill, color: kRed, titleColor: kRed, title: 'حذف الحساب', onTap: _delete),
            ]),

            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _versionTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Center(child: Text('الإصدار 1.0 ($kVersion)', style: TextStyle(fontSize: 12.5, color: mutedOf(context), fontWeight: FontWeight.w600))),
              ),
            ),
          ],
        );
      },
    );
  }
}
