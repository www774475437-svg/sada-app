import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account.dart';
import 'kit.dart';

/// Opens the sign-in sheet when he is not in yet, then the name sheet when his name is not written.
/// Returns true when he is in with a name, so the page that asked can go on.
Future<bool> ensureAccount(BuildContext context, {String why = ''}) async {
  await Account.I.init();
  if (!context.mounted) return false;
  if (Account.I.complete) return true;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SignInSheet(why: why),
  );
  return Account.I.complete;
}

class _SignInSheet extends StatefulWidget {
  final String why;
  const _SignInSheet({required this.why});
  @override
  State<_SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends State<_SignInSheet> {
  String _err = '';
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _go(Future<String?> Function() f) async {
    HapticFeedback.selectionClick();
    setState(() => _err = '');
    final e = await f();
    if (!mounted) return;
    if (e != null && e.isNotEmpty) setState(() => _err = e);
    if (Account.I.complete) Navigator.of(context).pop();
    if (Account.I.signedIn && _name.text.isEmpty) _name.text = Account.I.user?.displayName ?? '';
  }

  Future<void> _save() async {
    HapticFeedback.selectionClick();
    setState(() => _err = '');
    final e = await Account.I.saveName(_name.text);
    if (!mounted) return;
    if (e != null) {
      setState(() => _err = e);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = Account.I;
    final dark = isDark(context);
    final muted = mutedOf(context);
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) => Container(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF0B0B0D) : const Color(0xFFF2F2F7),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
        ),
        padding: EdgeInsets.fromLTRB(24, 10, 24, MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 18),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 40, height: 5, decoration: BoxDecoration(color: dark ? Colors.white24 : const Color(0x33000000), borderRadius: BorderRadius.circular(3))),
          const SizedBox(height: 26),
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 24, offset: const Offset(0, 10))],
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.asset('assets/images/logo.png', fit: BoxFit.cover),
          ),
          const SizedBox(height: 20),
          Text(a.signedIn ? 'اكتب اسمك' : 'تسجيل الدخول', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
              a.signedIn
                  ? 'يظهر اسمك مع ما تكتبه في الرسائل والمنتدى.'
                  : (widget.why.isEmpty ? 'الدروس مفتوحة للجميع بلا حساب. الحساب يلزم للرسائل والمنتدى فقط.' : widget.why),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.5, height: 1.7, color: muted, fontWeight: FontWeight.w500)),
          const SizedBox(height: 24),
          if (!a.signedIn) ...[
            if (Account.appleOffered) ...[
              _Way(label: 'المتابعة بحساب أبل', icon: Icons.apple, dark: !dark, onTap: a.busy ? null : () => _go(a.signInApple)),
              const SizedBox(height: 12),
            ],
            _Way(label: 'المتابعة بحساب جوجل', google: true, dark: false, onTap: a.busy ? null : () => _go(a.signInGoogle)),
          ] else ...[
            TextField(
              controller: _name,
              autofocus: true,
              textAlign: TextAlign.center,
              maxLength: 40,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(hintText: 'الاسم', counterText: ''),
            ),
            const SizedBox(height: 14),
            SoftButton(label: 'حفظ', onTap: a.busy ? null : _save),
          ],
          SizedBox(
            height: 50,
            child: Center(
              child: a.busy
                  ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: toneOf(context)))
                  : Text(_err, textAlign: TextAlign.center, style: const TextStyle(color: kRed, fontWeight: FontWeight.w600, fontSize: 13.5)),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(CupertinoIcons.lock_fill, size: 14, color: muted),
            const SizedBox(width: 6),
            Flexible(child: Text('لا نأخذ من حسابك غير الاسم والبريد.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: muted, fontWeight: FontWeight.w500))),
          ]),
        ]),
      ),
    );
  }
}

/// One way in: a full-width capsule, black (or white at night) for Apple, white for Google.
class _Way extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool google;
  final bool dark;
  final VoidCallback? onTap;
  const _Way({required this.label, this.icon, this.google = false, required this.dark, this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF0B0B0C) : Colors.white;
    final ink = dark ? Colors.white : const Color(0xFF1F1F1F);
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: Pulse(
        child: Material(
          color: bg,
          shape: StadiumBorder(side: BorderSide(color: dark ? Colors.transparent : const Color(0xFFDADCE0))),
          elevation: 0,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: SizedBox(
              height: 54,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                if (google) const _GoogleG(size: 20) else Icon(icon, color: ink, size: 24),
                const SizedBox(width: 10),
                Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Google's «G», drawn in its four colours.
class _GoogleG extends StatelessWidget {
  final double size;
  const _GoogleG({required this.size});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GPainter());
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final w = s.width * 0.2;
    final r = Rect.fromLTWH(w / 2, w / 2, s.width - w, s.height - w);
    Paint p(Color col) => Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    const d = 3.14159265 / 180;
    c.drawArc(r, -40 * d, -95 * d, false, p(const Color(0xFFEA4335)));
    c.drawArc(r, -135 * d, -90 * d, false, p(const Color(0xFFFBBC05)));
    c.drawArc(r, 135 * d, -95 * d, false, p(const Color(0xFF34A853)));
    c.drawArc(r, 40 * d, -40 * d, false, p(const Color(0xFF4285F4)));
    c.drawRect(Rect.fromLTWH(s.width / 2, s.height / 2 - w / 2, s.width / 2 - w / 4, w), Paint()..color = const Color(0xFF4285F4));
  }

  @override
  bool shouldRepaint(covariant CustomPainter o) => false;
}

