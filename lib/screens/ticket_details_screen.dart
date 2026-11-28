// ticket_details_screen.dart — تفاصيل تذكرة خدمة عملاء:
// كل اللي حصل فيها خطوة بخطوة (رسائل المستخدم والمساعد الذكي ورد
// الأدمن كامل) + حالتها وتاريخها.
// للأدمن: بانر لو صاحب التذكرة محظور (السبب والمدة) + زر "موافقة
// وفك الحظر" أو "رفض الاعتراض" (للأدمن بس — الـ AI لا يفك الحظر
// أبداً)، رد مباشر، تحويل لمشرف، قفل بعد الحل.
// لما الأدمن يرد: الرد يظهر للمستخدم فوراً كتنبيه بارز (بانر فوق
// + إشعار) ويظهر هنا في التذكرة.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../widgets/feature_request_dialog.dart';

/// تفاصيل تذكرة دعم: كل اللي حصل فيها خطوة بخطوة (رسائل
/// المستخدم والمساعد الذكي ورد الأدمن) + حالتها وتاريخها.
/// للطاقم: بانر لو صاحب التذكرة محظور مع أزرار الموافقة
/// وفك الحظر أو رفض الاعتراض، ورد مباشر وتحويل لمشرف وقفل.
/// المستخدم اللي مستني رد الدعم ما يقدرش يبعت تاني لحد ما يردوا.
class TicketDetailsScreen extends StatefulWidget {
  const TicketDetailsScreen({
    super.key,
    required this.store,
    required this.ticket,
  });

  final ChatStore store;
  final SupportTicket ticket;

  @override
  State<TicketDetailsScreen> createState() => _TicketDetailsScreenState();
}

class _TicketDetailsScreenState extends State<TicketDetailsScreen> {
  final TextEditingController _replyCtrl = TextEditingController();
  final TextEditingController _rejectCtrl = TextEditingController();

  ChatStore get store => widget.store;
  SupportTicket get ticket => widget.ticket;

  @override
  void dispose() {
    _replyCtrl.dispose();
    _rejectCtrl.dispose();
    super.dispose();
  }

  bool get _isStaff =>
      canReplyToTickets(store.effectiveRole, store.activePermissions);
  bool get _isOwner => ticket.userId == store.currentUserId;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        // التذكرة ممكن تتحدث (رد أدمن/تغيير حالة) فنجيب النسخة الحية.
        final live = store.tickets.firstWhere(
          (t) => t.id == ticket.id,
          orElse: () => ticket,
        );
        final owner = store.userById(live.userId);
        final isBanAppeal = live.category == 'اعتراض على الحظر';
        final ownerBanned = owner.isCurrentlyBanned;
        // طلب الميزة المرتبط بالتذكرة (لو دي تذكرة «طلب ميزة»).
        final req = live.featureRequestId != null
            ? store.featureRequestById(live.featureRequestId!)
            : null;
        // المستخدم بعت رسالته ولسه مستني رد الدعم: مايبعتش تاني.
        final userLocked = !_isStaff && _isOwner && live.userWaitsForStaffReply;
        return Scaffold(
          appBar: AppBar(
            title: Text(live.title),
          ),
          body: Column(
            children: [
              // بانر رد الأدمن الأخير (للمستخدم): يظهر فوراً وبارزاً.
              if (_isOwner && live.messages.any((m) => m.fromSupport))
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.support_agent, color: Colors.green),
                          SizedBox(width: 6),
                          Text(
                            '📩 رد الأدمن وصلك!',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(live.messages.lastWhere((m) => m.fromSupport).text),
                    ],
                  ),
                ),
              // بانر التحويل: التذكرة اتحولت للمشرف/المالك ولسه مستنية الرد.
              if (_isOwner && live.status == TicketStatus.waitingAdmin)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFFD54F), Color(0xFFFFA000)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Text('🤝', style: TextStyle(fontSize: 28)),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '⏳ جاري تحويلك للمشرف / المالك...',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              'مشكلتك وصلت مع الملخص، وحد من الدعم هيرد عليك قريب ✅',
                              style: TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              // بانر صاحب التذكرة محظور (للأدمن): السبب والمدة + أزرار القرار.
              if (_isStaff && isBanAppeal && ownerBanned)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.red),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '🚫 صاحب التذكرة محظور حالياً',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text('السبب: ${owner.banReason ?? 'غير محدد'}'),
                      Text('المدة: ${banLabel(owner)}'
                          '${owner.banUntil == null ? '' : ' — حتى ${owner.banUntil!.day}/${owner.banUntil!.month}/${owner.banUntil!.year}'}'),
                      Text(
                          'الدعم: ${owner.supportBlocked ? 'مقفول عليه' : 'مفتوح'}'),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                final ok =
                                    await store.approveBanAppeal(live.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(ok
                                          ? '✅ تمت الموافقة وفك الحظر — ووصله إشعار'
                                          : 'مش قادر تفك الحظر'),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.check_circle),
                              label: const Text('موافقة وفك الحظر ✅'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _rejectDialog(context, live),
                              icon: const Icon(Icons.cancel),
                              label: const Text('رفض الاعتراض ❌'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              // بطاقة طلب الميزة المرتبط بالتذكرة: اسم الميزة
              // ووصفها وحالتها ورد الأدمن — وزرار القرار للطاقم
              // لما يكون الطلب معلّق (موافقة/رفض مع سبب/تجاهل).
              if (req != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.amber),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.lock_open, color: Colors.amber),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '🔓 طلب ميزة: ${AppConstants.featureNames[req.feature] ?? req.feature}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(AppConstants.featureDescriptions[req.feature] ??
                          ''),
                      const SizedBox(height: 4),
                      Text(
                        'الحالة: ${req.status == 'pending' ? 'معلّق ⏳ مستني رد الأدمن' : req.status == 'approved' ? 'اتقبل ✅' : req.status == 'ignored' ? 'اتجاهل ⏭️' : 'اترفض ❌'}'
                        '${req.adminReply != null ? ' — السبب: ${req.adminReply}' : ''}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      if (_isStaff && req.status == 'pending') ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () async {
                              await showFeatureRequestDecisionDialog(
                                  context, store, req);
                            },
                            icon: const Icon(Icons.reply),
                            label: const Text('الرد على الطلب 💬'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    Chip(label: Text(ticketStatusLabel(live.status))),
                    const SizedBox(width: 8),
                    if (live.category != null)
                      Chip(label: Text('📌 ${live.category!}')),
                    const SizedBox(width: 8),
                    if (live.isPriority) const Chip(label: Text('أولوية ⭐')),
                    const Spacer(),
                    Text(
                      '${live.createdAt.day}/${live.createdAt.month}/${live.createdAt.year}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
              if (live.aiSummary != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '🤖 ملخص المساعد الذكي:\n${live.aiSummary!}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: live.messages.length,
                  itemBuilder: (context, index) {
                    final m = live.messages[index];
                    final fromMe = m.senderId == store.currentUserId;
                    return Align(
                      alignment: m.fromSupport
                          ? Alignment.centerRight
                          : fromMe
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.8,
                        ),
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: m.fromSupport
                              ? AppTheme.primaryLight
                              : fromMe
                                  ? AppTheme.myBubble
                                  : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.fromSupport
                                  ? '🛎️ الدعم: ${m.senderName}'
                                  : m.senderName,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(m.text),
                            Text(
                              '${m.time.hour}:${m.time.minute.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (live.status != TicketStatus.closed) ...[
                if (_isStaff) _staffActions(context, live),
                // المستخدم مستني رد الدعم: بانر واضح بدل صندوق الكتابة.
                if (userLocked)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.amber),
                    ),
                    child: const Row(
                      children: [
                        Text('⏳', style: TextStyle(fontSize: 24)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'بعت رسالتك — استنى رد المشرف أو المالك، مش هتقدر تبعت رسالة تانية لحد ما يرد عليك.',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _replyCtrl,
                            decoration: const InputDecoration(
                              hintText: 'اكتب ردك...',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        CircleAvatar(
                          backgroundColor: AppTheme.primary,
                          child: IconButton(
                            icon: const Icon(Icons.send, color: Colors.white),
                            onPressed: () async {
                              final text = _replyCtrl.text.trim();
                              if (text.isEmpty) return;
                              _replyCtrl.clear();
                              if (_isStaff) {
                                await store.replyToTicket(live.id, text);
                              } else {
                                final ok =
                                    await store.replyAsUser(live.id, text);
                                if (!ok && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            '⏳ لسه مستني رد الدعم — مش هتقدر تبعت تاني لحد ما يرد عليك')),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
              ] else
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('التذكرة دي مغلقة — افتح تذكرة جديدة لو محتاج'),
                ),
            ],
          ),
        );
      },
    );
  }

  /// أزرار الطاقم تحت التذكرة: تحويل لمشرف، قفل بعد الحل،
  /// وفك الحظر (بيظهر بس لو صاحب التذكرة محظور حالياً).
  Widget _staffActions(BuildContext context, SupportTicket live) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: () async {
              final mods = store.users
                  .where((u) => u.role == UserRole.moderator)
                  .toList();
              if (mods.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('مفيش مشرفين متاحين')),
                );
                return;
              }
              final picked = await showDialog<String>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('حوّل التذكرة لمشرف'),
                  children: mods
                      .map((m) => SimpleDialogOption(
                            onPressed: () => Navigator.of(ctx).pop(m.id),
                            child: Text(m.name),
                          ))
                      .toList(),
                ),
              );
              if (picked != null) {
                await store.assignTicket(live.id, picked);
              }
            },
            icon: const Icon(Icons.person_add),
            label: const Text('تحويل لمشرف'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await store.closeTicket(live.id);
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.check),
            label: const Text('قفل بعد الحل'),
          ),
          const SizedBox(width: 8),
          if (ownerBannedFor(live))
            OutlinedButton.icon(
              onPressed: () async {
                await store.unbanUser(live.userId);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('✅ تم فك الحظر من التذكرة')),
                  );
                }
              },
              icon: const Icon(Icons.lock_open),
              label: const Text('فك الحظر'),
            ),
        ],
      ),
    );
  }

  /// هل صاحب التذكرة دي محظور حالياً؟ (بيحدد ظهور زر «فك الحظر»).
  bool ownerBannedFor(SupportTicket live) =>
      store.userById(live.userId).isCurrentlyBanned;

  /// نافذة رفض الاعتراض على الحظر: لازم سبب الرفض يتكتب —
  /// بيوصل للمستخدم مع القرار، والحظر بيفضل ساري.
  Future<void> _rejectDialog(BuildContext context, SupportTicket live) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رفض اعتراض الحظر ❌'),
        content: TextField(
          controller: _rejectCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'سبب الرفض (هيوصل للمستخدم)',
            hintText: 'مثال: الحظر كان بسبب إساءة متكررة...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('رفض وإغلاق التذكرة'),
          ),
        ],
      ),
    );
    if (ok == true && _rejectCtrl.text.trim().isNotEmpty) {
      await store.rejectBanAppeal(live.id, _rejectCtrl.text);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم رفض الاعتراض — والحظر لسه ساري')),
        );
      }
    }
  }
}
