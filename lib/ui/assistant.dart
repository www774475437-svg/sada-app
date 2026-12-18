import 'dart:convert';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../data/api.dart';
import 'kit.dart';
import 'messages.dart' show Bubble, Composer;
import 'parts.dart';

class _Turn {
  final bool mine;
  final String text;
  final List<Series> series;
  final Sheikh? sheikh;
  _Turn(this.mine, this.text, {this.series = const [], this.sheikh});
}

/// The guide of «صدى» inside the app: the same mind and rules as its Telegram guide. It answers about
/// the foundation and leads to the sheikhs and series; it gives no fatwa.
class AssistantPage extends StatefulWidget {
  final String first;
  const AssistantPage({super.key, this.first = ''});
  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final List<_Turn> _turns = [];
  bool _busy = false;

  static const _ideas = ['أريد شرحًا للأصول الثلاثة', 'ما آخر دروس الشيخ يحيى الحجوري؟', 'دروس في النحو للمبتدئ', 'كم عدد الدروس والمشايخ؟'];

  @override
  void initState() {
    super.initState();
    if (widget.first.trim().isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _ask(widget.first.trim()));
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
      });

  Future<void> _ask(String q) async {
    if (q.isEmpty || _busy) return;
    final hist = [for (final t in _turns.length > 6 ? _turns.sublist(_turns.length - 6) : _turns) [t.mine ? 'u' : 'a', t.text]];
    setState(() {
      _turns.add(_Turn(true, q));
      _busy = true;
    });
    _text.clear();
    _down();
    _Turn answer;
    try {
      final r = await http
          .post(Uri.parse('$kApi/ask'), headers: {'content-type': 'application/json'}, body: jsonEncode({'q': q, 'hist': hist}))
          .timeout(const Duration(seconds: 45));
      if (r.statusCode == 404) throw const FormatException('soon');
      final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final lib = Library.I;
      final series = [for (final id in (m['series'] as List? ?? const [])) lib.byId[(id as num).toInt()]].whereType<Series>().take(8).toList();
      final sh = lib.byName['${m['sheikh'] ?? ''}'];
      final words = en('${m['reply'] ?? m['error'] ?? ''}').trim();
      answer = _Turn(false, words.isEmpty ? (series.isEmpty && sh == null ? 'لم أجد جوابًا. جرّب صياغة أخرى.' : 'هذا ما وجدته:') : words, series: series, sheikh: sh);
    } on FormatException {
      answer = _Turn(false, 'المساعد يُجهَّز الآن. جرّب بعد قليل.');
    } catch (_) {
      answer = _Turn(false, 'تأكد من اتصال الشبكة ثم أعد السؤال.');
    }
    if (!mounted) return;
    setState(() {
      _turns.add(answer);
      _busy = false;
    });
    _down();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('المساعد')),
        body: Column(children: [
          Expanded(
            child: _turns.isEmpty
                ? ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 20), children: [
                    Center(child: IconSquare(CupertinoIcons.lightbulb_fill, color: const Color(0xFFFFB300), size: 64)),
                    const SizedBox(height: 16),
                    const Center(child: Text('اسأل عن أي درس', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
                    const SizedBox(height: 8),
                    Text('اكتب ما تبحث عنه بكلامك، ويدلّك المساعد على الشيخ والسلسلة المناسبة. هو دليل إلى الدروس، ولا يفتي.',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, height: 1.8, fontWeight: FontWeight.w500, color: mutedOf(context))),
                    const SizedBox(height: 22),
                    RowsCard(indent: 16, children: [
                      for (final i in _ideas)
                        InkWell(
                          onTap: () => _ask(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            child: Row(children: [
                              Expanded(child: Text(i, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                              Icon(CupertinoIcons.arrow_up_left, size: 16, color: mutedOf(context)),
                            ]),
                          ),
                        ),
                    ]),
                  ])
                : ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    children: [
                      for (final t in _turns) ...[
                        Bubble(text: t.text, mine: t.mine),
                        if (t.sheikh != null) Padding(padding: const EdgeInsets.only(top: 6, bottom: 4), child: _card([SheikhTile(t.sheikh!)])),
                        if (t.series.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6, bottom: 8), child: _card([for (final s in t.series) SeriesTile(s)])),
                      ],
                      if (_busy)
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: toneOf(context))),
                          ),
                        ),
                    ],
                  ),
          ),
          Composer(controller: _text, sending: _busy, onSend: () => _ask(_text.text.trim()), hint: 'اكتب سؤالك'),
        ]),
      );

  Widget _card(List<Widget> rows) => Material(
        color: isDark(context) ? const Color(0xFF1C1C1E) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(children: rows),
      );
}
