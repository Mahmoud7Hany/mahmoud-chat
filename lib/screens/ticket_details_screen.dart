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
              // رد إنسان من الدعم بس — مش رد المساعد الذكي ولا رسايل
              // النظام (تحويل/قفل)، عشان ميتعرضش كأنه رد.
              if (_isOwner &&
                  live.messages.any((m) =>
                      m.fromSupport &&
                      m.senderId != 'ai' &&
                      m.senderId != 'system'))
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.greenSoftFor(
                        Theme.of(context).brightness),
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
                      Text(live.messages
                          .lastWhere((m) =>
                              m.fromSupport &&
                              m.senderId != 'ai' &&
                              m.senderId != 'system')
                          .text),
                    ],
                  ),
                ),
              // بانر التحويل (لسه ما اتحولتش لحد): جاري تحويلك للدعم.
              if (_isOwner &&
                  live.status == TicketStatus.waitingAdmin &&
                  live.assignedToId == null)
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
              // بانر التحويل (اتحولت لشخص باسمه): جاري التحويل إلى
              // فلان — في انتظار رده، وبيوصلك إشعار أول ما يرد.
              if (_isOwner && live.waitsForAssigneeReply)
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
                  child: Row(
                    children: [
                      const Text('🤝', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '🔄 جاري التحويل إلى ${live.assignedToName}…',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              '⏳ في انتظار رد ${live.assignedToName} — هيوصلك إشعار أول ما يرد عليك ✅',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              // سبب إغلاق التذكرة (لو اتقفلت بسبب مكتوب).
              if (live.closeReason != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Text(
                    '🔒 سبب الإغلاق: ${live.closeReason}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              // بانر صاحب التذكرة محظور (للأدمن): السبب والمدة + أزرار القرار.
              if (_isStaff && isBanAppeal && ownerBanned)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.redSoftFor(
                        Theme.of(context).brightness),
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
                    color: AppTheme.amberSoftFor(
                        Theme.of(context).brightness),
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
                    color: AppTheme.softTintFor(
                        Theme.of(context).brightness),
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
                              ? AppTheme.softTintFor(
                                  Theme.of(context).brightness)
                              : fromMe
                                  ? AppTheme.myBubbleFor(
                                      Theme.of(context).brightness)
                                  : AppTheme.deletedBubbleFor(
                                      Theme.of(context).brightness),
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
                            AppTheme.timeText(
                              AppTheme.timeLabel(m.time),
                              fontSize: 10,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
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
                // الدعم قفل المحادثة على المستخدم: بانر واضح بدل صندوق الكتابة.
                if (!_isStaff && _isOwner && live.chatLockedForUser)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.redSoftFor(
                        Theme.of(context).brightness),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red),
                    ),
                    child: const Row(
                      children: [
                        Text('🔒', style: TextStyle(fontSize: 24)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'الدعم قفل المحادثة — مش هتقدر تبعت رسايل تاني في التذكرة دي لحد ما يفتحها.',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  )
                // المستخدم مستني رد الدعم: بانر واضح بدل صندوق الكتابة.
                else if (userLocked)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.amberSoftFor(
                        Theme.of(context).brightness),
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
                                            '⏳ مش هتقدر تبعت دلوقتي — المحادثة مقفولة أو لسه مستني رد الدعم')),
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
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: () async {
              // التحويل للمالك والأدمن والمشرفين (من غير نفسك).
              final staff = store.users
                  .where((u) =>
                      (u.role == UserRole.superAdmin ||
                          u.role == UserRole.admin ||
                          u.role == UserRole.moderator) &&
                      u.id != store.currentUserId)
                  .toList();
              if (staff.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('مفيش حد من الدعم متاح')),
                );
                return;
              }
              String roleLabel(UserRole r) => switch (r) {
                    UserRole.superAdmin => '👑 مالك التطبيق',
                    UserRole.admin => '🛡️ أدمن',
                    _ => '⭐ مشرف',
                  };
              final picked = await showDialog<String>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('حوّل التذكرة لـ...'),
                  children: staff
                      .map((m) => SimpleDialogOption(
                            onPressed: () => Navigator.of(ctx).pop(m.id),
                            child: Text('${m.name} — ${roleLabel(m.role)}'),
                          ))
                      .toList(),
                ),
              );
              if (picked != null) {
                await store.assignTicket(live.id, picked);
              }
            },
            icon: const Icon(Icons.person_add),
            label: const Text('تحويل لمشرف/مالك'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final reasonCtrl = TextEditingController();
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('قفل التذكرة 🔒'),
                  content: TextField(
                    controller: reasonCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'سبب القفل (هيوصل للمستخدم)',
                      hintText: 'مثال: تم حل المشكلة وتفعيل الميزة ✅',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('إلغاء'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('قفل التذكرة ✅'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                await store.closeTicket(live.id, reason: reasonCtrl.text);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
            icon: const Icon(Icons.check),
            label: const Text('قفل بعد الحل'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await store.setTicketChatLocked(
                  live.id, !live.chatLockedForUser);
              if (context.mounted && ok) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(live.chatLockedForUser
                        ? '🔓 تم فتح المحادثة للمستخدم'
                        : '🔒 تم قفل المحادثة على المستخدم'),
                  ),
                );
              }
            },
            icon: Icon(
                live.chatLockedForUser ? Icons.lock_open : Icons.lock),
            label: Text(
                live.chatLockedForUser ? 'فتح المحادثة 🔓' : 'قفل المحادثة 🔒'),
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
