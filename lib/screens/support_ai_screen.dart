// support_ai_screen.dart — المساعد الذكي لخدمة العملاء:
// يرحب بالمستخدم، يسأله عن مشكلته خطوة بخطوة (نوع المشكلة، وصفها)،
// يجاوب على الأسئلة الشائعة من قاعدة جاهزة، ولو حل المشكلة يقترح
// قفل التذكرة، ولو محتاجة إنسان (أو المستخدم طلب "كلّم الأدمن")
// بيحوّل التذكرة للأدمن تلقائياً مع ملخص وكل المحادثة.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../data/support_ai.dart';
import '../models/models.dart';
import 'ticket_details_screen.dart';

/// شاشة المساعد الذكي: محادثة محلية (قواعد جاهزة من غير إنترنت)
/// بتجمع مشكلة المستخدم خطوة بخطوة، بتجاوب على الأسئلة الشائعة،
/// ولو المشكلة محتاجة إنسان بتحوّلها للأدمن كتذكرة مع الملخص
/// وكل المحادثة — أو بتقفلها لو المستخدم قال إنها اتحلت.
/// مع banAppeal=true بتشتغل كاعتراض على الحظر (ترحيب وتصنيف خاص).
class SupportAiScreen extends StatefulWidget {
  const SupportAiScreen(
      {super.key, required this.store, this.banAppeal = false});

  final ChatStore store;

  /// true = المستخدم محظور وبيعترض على الحظر من شاشة "تم حظرك":
  /// ترحيب خاص بيوضح إن القرار للأدمن بس، والتذكرة بتتبعت
  /// بتصنيف "اعتراض على الحظر" مع سبب الحظر ومدته.
  final bool banAppeal;

  @override
  State<SupportAiScreen> createState() => _SupportAiScreenState();
}

class _SupportAiScreenState extends State<SupportAiScreen> {
  final TextEditingController _controller = TextEditingController();
  late final List<Map<String, String>> _chat = [
    {
      'from': 'ai',
      'text':
          widget.banAppeal ? SupportAi.banAppealGreeting : SupportAi.greeting
    },
  ];
  bool _solvedOffer =
      false; // المساعد قال إن الحل موجود — نعرض أزرار القفل/التحويل
  bool _done = false; // خلصنا (اتقفلت أو اتحولت)
  bool _transferring = false; // جاري التحويل للمشرف/المالك — كارت مميز
  SupportTicket? _createdTicket; // التذكرة اللي اتعملت من التحويل

  ChatStore get store => widget.store;

  /// بيضيف رد من المساعد للمحادثة — ولو الرد فيه حل للمشكلة
  /// (solved) بيظهر زراري «اتحلت ✅» و«لسه محتاج الأدمن».
  void _addAi(String text, {bool solved = false}) {
    setState(() {
      _chat.add({'from': 'ai', 'text': text});
      if (solved) _solvedOffer = true;
    });
  }

  /// إرسال رسالتي للمساعد: بيضيفها للمحادثة وبعد وقفة قصيرة
  /// (محاكاة «بيكتب...») بيجيب الرد من القواعد — ولو الرد
  /// بيطلب تصعيد للأدمن، بيحوّل التذكرة تلقائياً.
  Future<void> _send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _done) return;
    setState(() {
      _chat.add({'from': 'user', 'text': trimmed});
      _controller.clear();
      _solvedOffer = false;
    });
    // محاكاة "المساعد بيكتب..." لحظة قبل الرد.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    final reply = SupportAi.answer(trimmed);
    if (reply.escalate) {
      _addAi(reply.text);
      await _escalate();
      return;
    }
    _addAi(reply.text, solved: reply.solved);
  }

  /// التحويل للأدمن: بيعمل ملخص للمحادثة وبينشئ تذكرة
  /// (أو اعتراض على الحظر مع سبب الحظر ومدته)، وبعدين
  /// بيقفّل المحادثة برسالة تأكيد — والمساعد نفسه لا يفك
  /// الحظر ولا يوعد بفكه أبداً؛ القرار للأدمن بس.
  Future<void> _escalate() async {
    if (_done || _transferring) return;
    setState(() => _transferring = true);
    final summary = SupportAi.summarize(_chat);
    final firstUser = _chat.firstWhere((m) => m['from'] == 'user',
        orElse: () => {'text': 'مشكلة عامة'})['text']!;
    // في حالة الاعتراض على الحظر: التذكرة بتتبعت بتصنيف واضح،
    // والملخص بيضم سبب الحظر ومدته عشان الأدمن يشوفهم في التذكرة.
    // ⛔ المساعد لا يفك الحظر ولا يوعد بفكه — القرار للأدمن بس.
    final me = store.me;
    final fullSummary = widget.banAppeal
        ? '🚫 اعتراض على الحظر — المستخدم محظور حالياً.\n'
            'سبب الحظر: ${me.banReason ?? 'غير محدد'}\n'
            'مدة الحظر: ${me.banUntil == null ? 'دائم' : 'حتى ${me.banUntil!.day}/${me.banUntil!.month}/${me.banUntil!.year}'}\n'
            '$summary'
        : summary;
    final created = await store.createTicketFromAi(
      title: widget.banAppeal
          ? 'اعتراض على الحظر: ${firstUser.length > 30 ? '${firstUser.substring(0, 30)}...' : firstUser}'
          : firstUser.length > 40
              ? '${firstUser.substring(0, 40)}...'
              : firstUser,
      summary: fullSummary,
      transcript: _chat,
      category: widget.banAppeal ? 'اعتراض على الحظر' : null,
    );
    _createdTicket = created;
    // وقفة قصيرة عشان المستخدم يشوف كارت «جاري التحويل» بشكل كويس.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    setState(() {
      _transferring = false;
      _done = true;
      _chat.add({
        'from': 'ai',
        'text': widget.banAppeal
            ? '✅ طلبك اتبعت للأدمن وهو اللي هيقرر — '
                'هيوافق ويفك الحظر أو يرفض مع السبب، وهيوصلك رده وإشعار.\n'
                '⚠️ أنا مقدرش أفك الحظر ولا أوعدك إنه هيتفك.'
            : '✅ التذكرة اتحولت للأدمن (حالتها: بانتظار الأدمن) '
                'وهيوصلك إشعار أول ما يرد. شكراً لتواصلك!',
      });
    });
  }

  /// «اتحلت ✅ اقفل التذكرة»: بيقفّل المحادثة دي محلياً بس
  /// برسالة شكر — من غير ما ينشئ تذكرة أصلاً، لأن المشكلة
  /// اتحلت بالمساعد ومش محتاجة الأدمن.
  Future<void> _closeAsSolved() async {
    setState(() {
      _done = true;
      _chat.add({
        'from': 'ai',
        'text': 'تمام، سعيد إن المشكلة اتحلت ✅ لو احتجت أي حاجة تانية '
            'ارجع لي في أي وقت.',
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('المساعد الذكي 🤖'),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            color: AppTheme.softTintFor(Theme.of(context).brightness),
            child: Text(
              'مساعد محلي ذكي (قواعد جاهزة) — من غير إنترنت. '
              'لو مشكلتك محتاجة إنسان، اكتب "كلّم الأدمن".',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF80CBC4)
                      : AppTheme.primary),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _chat.length,
              itemBuilder: (context, index) {
                final msg = _chat[index];
                final isAi = msg['from'] == 'ai';
                return Align(
                  alignment:
                      isAi ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.8,
                    ),
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isAi
                          ? AppTheme.otherBubbleFor(
                              Theme.of(context).brightness)
                          : AppTheme.myBubbleFor(
                              Theme.of(context).brightness),
                      borderRadius: BorderRadius.circular(14),
                      border: isAi
                          ? Border.all(
                              color: AppTheme.softTintFor(
                                  Theme.of(context).brightness))
                          : null,
                    ),
                    child: Text(msg['text'] ?? ''),
                  ),
                );
              },
            ),
          ),
          if (_transferring)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.amber.withOpacity(0.4),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: const Row(
                children: [
                  Text('🤝', style: TextStyle(fontSize: 36)),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '⏳ جاري تحويلك للمشرف / المالك...',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'بنبعت مشكلتك مع الملخص، وحد من الدعم هيرد عليك قريب ✅',
                          style: TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                        strokeWidth: 3, color: Colors.black87),
                  ),
                ],
              ),
            ),
          if (_solvedOffer && !_done)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _closeAsSolved,
                      icon: const Icon(Icons.check_circle),
                      label: const Text('اتحلت ✅ اقفل التذكرة'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _escalate,
                      icon: const Icon(Icons.support_agent),
                      label: const Text('لسه محتاج الأدمن'),
                    ),
                  ),
                ],
              ),
            ),
          if (!_done) ...[
            if (widget.banAppeal)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _escalate,
                    icon: const Icon(Icons.send),
                    label: const Text('ابعت اعتراضي للأدمن 📨'),
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: SupportAi.problemTypes.map((type) {
                    return Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: ActionChip(
                        label: Text(type),
                        onPressed: () => _send(type),
                      ),
                    );
                  }).toList(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      decoration: InputDecoration(
                        hintText: 'اكتب مشكلتك...',
                        filled: true,
                        fillColor: AppTheme.inputFillFor(
                            Theme.of(context).brightness),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: _send,
                    ),
                  ),
                  const SizedBox(width: 6),
                  CircleAvatar(
                    backgroundColor: AppTheme.primary,
                    child: IconButton(
                      icon: const Icon(Icons.send, color: Colors.white),
                      onPressed: () => _send(_controller.text),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_done)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // بعد التحويل: زرار يفتح التذكرة نفسها عشان
                  // المستخدم يشوف «جاري التحويل» وحالة الرد بنفسه.
                  if (_createdTicket != null)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TicketDetailsScreen(
                                store: store,
                                ticket: _createdTicket!,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.confirmation_number),
                        label: const Text('شوف التذكرة 🎫'),
                      ),
                    ),
                  if (_createdTicket != null) const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('رجوع'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
