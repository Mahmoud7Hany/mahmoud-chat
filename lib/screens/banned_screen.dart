// banned_screen.dart — شاشة "تم حظرك": بتظهر للمستخدم المحظور
// حظر كامل بدل التطبيق كله، وفيها سبب الحظر ومدته (مؤقت/دائم).
// ملاحظة: زر "تبديل الحساب" للتجربة بس — على جهاز حقيقي كل مستخدم
// بيدخل بحسابه هو، والمحظور ما بيقدرش يعدّي الشاشة دي.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import 'support_ai_screen.dart';

/// شاشة «تم حظرك»: بتقفل التطبيق كله على المحظور — بتعرض سبب
/// الحظر ومدته (مؤقت/دائم)، وبتسيب له طريق واحد بس: الاعتراض
/// على الحظر من خدمة العملاء (إلا لو الأدمن قفل عليه الدعم).
class BannedScreen extends StatelessWidget {
  const BannedScreen({super.key, required this.store});

  final ChatStore store;

  /// سطر مدة الحظر: «الحظر دائم» لو مفيش تاريخ نهاية،
  /// أو تاريخ انتهاء الحظر المؤقت باليوم/الشهر/السنة.
  String _untilLabel(ChatUser user) {
    if (user.banUntil == null) return 'الحظر دائم';
    final until = user.banUntil!;
    return 'الحظر ينتهي يوم ${until.day}/${until.month}/${until.year}';
  }

  @override
  Widget build(BuildContext context) {
    final user = store.me;
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF2A1210)
          : Colors.red.shade50,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.block, size: 90, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'تم حظرك من التطبيق',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'أهلاً ${user.name}',
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('📌 سبب الحظر: ${user.banReason ?? 'غير محدد'}'),
                      const SizedBox(height: 8),
                      Text('⏱️ نوع الحظر: ${banLabel(user)}'),
                      const SizedBox(height: 8),
                      Text('📅 ${_untilLabel(user)}'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'لو شايف إن الحظر ده غلط، تواصل مع إدارة التطبيق '
                'عشان تراجع حالتك. الأدمن يقدر يفك الحظر في أي وقت.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              // ⛔ استثناء مهم: المحظور يقدر يتواصل مع خدمة العملاء عادي
              // حتى وهو محظور — الزر ده بيفتح تدفق خدمة العملاء فقط
              // (المساعد الذكي الأول ثم التذكرة للأدمن)، من غير ما يفتح
              // الشات أو المجموعات أو أي جزء تاني من التطبيق.
              // المساعد الذكي لا يقدر يفك الحظر ولا يوعد بفكه — بيجمع
              // التفاصيل ويبعتها للأدمن وهو اللي هيقرر.
              // إلا لو الأدمن قفل عليه الدعم (supportBlocked) — ساعتها
              // الزر بيختفي وبيظهر إن الدعم مقفول عليه.
              if (!user.supportBlocked)
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SupportAiScreen(
                            store: store,
                            banAppeal: true,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.support_agent),
                    label: const Text(
                      'تواصل مع خدمة العملاء / اعترض على الحظر',
                      style: TextStyle(fontSize: 15),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                )
              else
                const Card(
                  color: Color(0xFFFFF3E0),
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      '🔒 الأدمن قفل عليك التواصل مع خدمة العملاء — '
                      'مش هتقدر تبعت اعتراض من هنا.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              // آخر رد من الأدمن على اعتراضاتك (لو فيه) — بيظهر هنا
              // حتى وانت محظور، عشان تعرف قرار الأدمن فوراً.
              _AdminReplyCard(store: store),
              const SizedBox(height: 24),
              TextButton.icon(
                onPressed: () async {
                  // وضع التجربة بس: تبديل الحساب عشان الأدمن يشوف باقي التطبيق.
                  // على جهاز حقيقي الزر ده مش موجود.
                  final users = store.users;
                  final next = await showDialog<String>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: const Text('تبديل الحساب'),
                      children: users
                          .map((u) => SimpleDialogOption(
                                onPressed: () => Navigator.of(ctx).pop(u.id),
                                child: Text(u.name),
                              ))
                          .toList(),
                    ),
                  );
                  if (next != null) {
                    await store.switchUser(next);
                  }
                },
                icon: const Icon(Icons.switch_account),
                label: const Text('تبديل الحساب (وضع التجربة فقط)'),
              ),
              const SizedBox(height: 8),
              const Text(
                'الأدمن يقدر يفك الحظر من: لوحة التحكم ← تبويب الحظر',
                style: TextStyle(fontSize: 12, color: AppTheme.primary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بطاقة "آخر رد من الأدمن على اعتراضك": بتعرض آخر رسالة من الأدمن
/// في تذاكر الاعتراض على الحظر بتاعتك — موافقة أو رفض مع السبب.
class _AdminReplyCard extends StatelessWidget {
  const _AdminReplyCard({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final myAppeals = store.tickets
        .where((t) =>
            t.userId == store.currentUserId && t.category == 'اعتراض على الحظر')
        .toList();
    if (myAppeals.isEmpty) return const SizedBox.shrink();
    TicketMessage? lastAdminReply;
    for (final t in myAppeals) {
      for (final m in t.messages) {
        if (m.fromSupport) lastAdminReply = m;
      }
    }
    if (lastAdminReply == null) {
      return Card(
        color: AppTheme.amberSoftFor(Theme.of(context).brightness),
        child: const Padding(
          padding: EdgeInsets.all(14),
          child: Text(
            '⏳ اعتراضك اتبعت للأدمن ولسه مستني رده — هتعرف النتيجة هنا أول ما يرد.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final approved = lastAdminReply.text.contains('وافق') ||
        lastAdminReply.text.contains('✅');
    return Card(
      color: approved
          ? AppTheme.greenSoftFor(Theme.of(context).brightness)
          : AppTheme.amberSoftFor(Theme.of(context).brightness),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              approved
                  ? '✅ آخر رد من الأدمن على اعتراضك:'
                  : '📩 آخر رد من الأدمن على اعتراضك:',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(lastAdminReply.text),
          ],
        ),
      ),
    );
  }
}
