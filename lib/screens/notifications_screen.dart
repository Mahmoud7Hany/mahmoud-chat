// notifications_screen.dart — مركز إشعارات كامل عند المستخدم،
// متقسم تبويبين:
// 1) "إشعاراتي 🔔": إشعارات الكل + اللي ليا بس (رد دعم، شارة، ميزة،
//    طلب، بلاغ اتراجع) — دي اللي بيشوفها المستخدم العادي.
// 2) "إشعارات الإدارة 👑" (للمشرفين والمالك بس): البلاغات والتذاكر
//    وطلبات المزايا الجديدة — قائمة شغل الطاقم.
// الضغط على إشعار واحد بيعلّمه هو بس كمقروء وبيودّي لمكانه الصح
// (محادثة / تذكرة / شارات / بلاغاتي)، وفي زر "قراءة الكل" واضح
// في كل تبويب. لما الأدمن يرد على تذكرة: الرد يظهر فوراً كبانر
// بارز فوق + نافذة منبثقة قصيرة (وإشعار). ملاحظة: الإشعارات
// الفورية الحقيقية (Push) خارج التطبيق بتحتاج سيرفر/Firebase بعدين.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import 'chat_screen.dart';
import 'locked_features_screen.dart';
import 'my_badges_screen.dart';
import 'my_reports_screen.dart';
import 'ticket_details_screen.dart';

/// مركز الإشعارات: تبويب «إشعاراتي 🔔» لكل المستخدمين،
/// وتبويب «إشعارات الإدارة 👑» للطاقم بس (بلاغات وتذاكر
/// وطلبات مزايا جديدة) — الضغط على إشعار بيعلّمه مقروء
/// وبيفتح مكانه الصح (محادثة / تذكرة / شارات / بلاغاتي).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  // التبويب الحالي: 0 = إشعاراتي، 1 = إشعارات الإدارة.
  // ملاحظة: كان التبديل بـ DefaultTabController/TabBar بيفشل حياً
  // على الويب (الضغط ما كانش بيبدّل إطلاقاً رغم إنه شغال في
  // اختبارات الواجهة)، فاتبدّل بأزرار عادية + setState — أبسط
  // وأضمن، وزي باقي تبويبات التطبيق (الرئيسية ولوحة الأدمن).
  int _tab = 0;
  /// أيقونة الإشعار حسب نوعه (تذكرة / شارة / ميزة / نظام...).
  IconData _iconFor(AppNotification n) {
    switch (n.kind) {
      case 'read':
        return Icons.done_all;
      case 'ticket':
        return Icons.support_agent;
      case 'badge':
        return Icons.emoji_events;
      case 'feature':
        return Icons.lock_open;
      case 'system':
        return Icons.info;
      default:
        return Icons.chat_bubble;
    }
  }

  /// فتح إشعار: بيعلّمه مقروء أولاً، وبعدين بيفتح هدفه —
  /// محادثة، تذكرة، شارات، مزايا، بلاغاتي، أو نافذة قبول/حظر
  /// طلب المراسلة لو لسه معلّق.
  Future<void> _open(AppNotification n) async {
    final store = widget.store;
    // الضغطة بتعلّم الإشعار ده بس كمقروء — مش الكل.
    await store.markNotificationRead(n.id);
    if (!mounted) return;
    final targetType = n.targetType;
    final targetId = n.targetId;
    // إشعار قرار على طلب ميزة (الهدف هو معرّف الطلب مش مفتاح
    // الميزة): بيفتح شاشة «المزايا 🔓» عشان المستخدم يشوف
    // الرد والسبب على طلبه.
    if (targetType == 'feature' &&
        targetId != null &&
        store.featureRequestById(targetId) != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => LockedFeaturesScreen(store: store),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    // إشعارات الشارات والمزايا (من غير هدف محدد): بتفتح "شاراتي".
    if ((targetType == null || targetType == 'feature') &&
        (n.kind == 'badge' || n.kind == 'feature')) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => MyBadgesScreen(store: store),
        ),
      );
      if (mounted) setState(() {});
      return;
    }
    if (targetType == null || targetId == null) {
      setState(() {});
      return;
    }
    switch (targetType) {
      case 'conversation':
        Conversation? conv;
        for (final c in store.conversations) {
          if (c.id == targetId) conv = c;
        }
        if (conv != null) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatScreen(store: store, conversation: conv!),
            ),
          );
        }
      case 'ticket':
        SupportTicket? ticket;
        for (final t in store.tickets) {
          if (t.id == targetId) ticket = t;
        }
        if (ticket != null) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  TicketDetailsScreen(store: store, ticket: ticket!),
            ),
          );
        }
      case 'badges':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MyBadgesScreen(store: store),
          ),
        );
      case 'feature':
        // لو الهدف طلب ميزة (معرّف طلب) → «المزايا 🔓»؛
        // غير كده (مفتاح ميزة) → «شاراتي».
        if (store.featureRequestById(targetId) != null) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => LockedFeaturesScreen(store: store),
            ),
          );
          break;
        }
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MyBadgesScreen(store: store),
          ),
        );
      case 'report':
        // إشعار مراجعة بلاغ: بيفتح "بلاغاتي" (القرار + رد الأدمن).
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => MyReportsScreen(store: store),
          ),
        );
      case 'request':
        ChatRequest? req;
        for (final r in store.chatRequests) {
          if (r.id == targetId) req = r;
        }
        if (req != null && req.status == ChatRequestStatus.pending) {
          await _requestDialog(req);
        }
      default:
        break;
    }
    if (mounted) setState(() {});
  }

  /// نافذة طلب المراسلة من الإشعار: قبول بيفتح شات خاص،
  /// وحظر بيحظر صاحب الطلب فوراً.
  Future<void> _requestDialog(ChatRequest req) async {
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('💬 طلب مراسلة'),
        content: Text(
          '${req.fromUserName} عايز يكلّمك في شات خاص.\n'
          'اقبل عشان يتفتح شات بينكم، أو احظر عشان يتحظر فوراً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('block'),
            child: const Text('حظر 🚫', style: TextStyle(color: Colors.red)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop('accept'),
            child: const Text('قبول ✅'),
          ),
        ],
      ),
    );
    if (action == null) return;
    await widget.store.respondChatRequest(
      req.id,
      accept: action == 'accept',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final isStaff = isStaffUser(store.me);
    final tab = (_tab == 1 && isStaff) ? 1 : 0;
    return Scaffold(
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          return Column(
            children: [
              if (isStaff)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: _tabButton(
                          0,
                          'إشعاراتي 🔔 (${store.unreadNotifications})',
                          tab == 0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _tabButton(
                          1,
                          'إشعارات الإدارة 👑 (${store.unreadStaffNotifications})',
                          tab == 1,
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: tab == 0
                    ? _buildList(store.notificationsForMe, isStaffList: false)
                    : _buildList(
                        store.staffNotificationsForMe,
                        isStaffList: true,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// زر تبويب واحد (إشعاراتي / إشعارات الإدارة) — الضغط عليه
  /// بيبدّل القائمة فوراً بـ setState.
  Widget _tabButton(int index, String label, bool selected) {
    return InkWell(
      onTap: () => setState(() => _tab = index),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primary.withOpacity(0.15)
              : Colors.grey.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color:
                selected ? AppTheme.primary : Colors.grey.withOpacity(0.4),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? AppTheme.primary : Colors.grey,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  /// قائمة إشعارات واحدة (شخصية أو إدارة): شريط علوي بعدّاد غير المقروء
  /// + زر "قراءة الكل"، وبانر رد الأدمن في القائمة الشخصية بس.
  Widget _buildList(List<AppNotification> list, {required bool isStaffList}) {
    final store = widget.store;
    final unread = list.where((n) => !n.isRead).length;
    // بانر رد الأدمن: آخر إشعار تذكرة فيه رد أدمن يظهر بارزاً فوق.
    AppNotification? adminReply;
    if (!isStaffList) {
      adminReply = store.notificationsForMe.firstWhere(
        (n) => n.kind == 'ticket' && n.title.contains('رد'),
        orElse: () => store.notificationsForMe.firstWhere(
          (n) => n.kind == 'ticket',
          orElse: () => AppNotification(
            id: '',
            title: '',
            body: '',
            time: DateTime.now(),
          ),
        ),
      );
      if (adminReply.id.isEmpty || adminReply.isRead) adminReply = null;
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  isStaffList
                      ? 'إشعارات الإدارة • غير مقروء: $unread'
                      : 'الإشعارات • غير مقروء: $unread',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              if (list.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () async {
                    if (isStaffList) {
                      await store.markAllStaffNotificationsRead();
                    } else {
                      await store.markAllNotificationsRead();
                    }
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.done_all, size: 18),
                  label: const Text('قراءة الكل ✅'),
                ),
            ],
          ),
        ),
        if (adminReply != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.greenSoftFor(Theme.of(context).brightness),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.green),
            ),
            child: Row(
              children: [
                const Icon(Icons.support_agent, color: Colors.green),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        adminReply.title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(adminReply.body),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => _open(adminReply!),
                  child: const Text('شوف الرد'),
                ),
              ],
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Text(isStaffList
                      ? 'مفيش إشعارات إدارة دلوقتي 👑'
                      : 'مفيش إشعارات دلوقتي 🔕'),
                )
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final n = list[index];
                    return Card(
                      color: n.isRead
                          ? null
                          : AppTheme.softTintFor(
                              Theme.of(context).brightness),
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: n.isRead
                              ? Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest
                              : AppTheme.primary,
                          child: Icon(
                            _iconFor(n),
                            color: n.isRead ? AppTheme.primary : Colors.white,
                          ),
                        ),
                        title: Text(
                          n.title,
                          style: TextStyle(
                            fontWeight:
                                n.isRead ? FontWeight.normal : FontWeight.bold,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(n.body),
                            if (n.isForced)
                              const Text(
                                '📢 إشعار إجباري — ظهر في نص الشاشة',
                                style: TextStyle(
                                  color: Colors.red,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                        trailing: AppTheme.timeText(
                          '${n.time.day}/${n.time.month} '
                          '${n.time.hour.toString().padLeft(2, '0')}:${n.time.minute.toString().padLeft(2, '0')}',
                          fontSize: 11,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                        onTap: () => _open(n),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
