// notifications_screen.dart — مركز إشعارات كامل عند المستخدم:
// جرس بعدّاد، إشعار غير مقروء مميز، الضغط عليه يودّي للمكان الصح
// (محادثة / تذكرة / شارات / ميزة / طلب مراسلة).
// أنواع الإشعارات: رسالة جديدة، "فلان قرأ رسالتك ✓✓"، رد الأدمن،
// شارة جديدة، ميزة اتفتحت/اتقفلت، تنبيه أدمن إجباري، مستخدم جديد، بث.
// لما الأدمن يرد على تذكرة: الرد يظهر فوراً كبانر بارز فوق + نافذة
// منبثقة قصيرة (وإشعار). ملاحظة: الإشعارات الفورية الحقيقية (Push)
// خارج التطبيق بتحتاج سيرفر/Firebase بعدين.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../models/models.dart';
import 'chat_screen.dart';
import 'my_badges_screen.dart';
import 'ticket_details_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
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

  Future<void> _open(AppNotification n) async {
    final store = widget.store;
    await store.markNotificationRead(n.id);
    if (!mounted) return;
    final targetType = n.targetType;
    final targetId = n.targetId;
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
    // بانر رد الأدمن: آخر إشعار تذكرة فيه رد أدمن يظهر بارزاً فوق.
    final adminReply = store.notificationsForMe.firstWhere(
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
    final showBanner = adminReply.id.isNotEmpty && !adminReply.isRead;
    return Scaffold(
      body: AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          return Column(
            children: [
              if (showBanner)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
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
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(adminReply.body),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () => _open(adminReply),
                        child: const Text('شوف الرد'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: store.notificationsForMe.isEmpty
                    ? const Center(
                        child: Text('مفيش إشعارات دلوقتي 🔕'),
                      )
                    : ListView.builder(
                        itemCount: store.notificationsForMe.length,
                        itemBuilder: (context, index) {
                          final n = store.notificationsForMe[index];
                          return Card(
                            color: n.isRead ? null : AppTheme.primaryLight,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: n.isRead
                                    ? AppTheme.primaryLight
                                    : AppTheme.primary,
                                child: Icon(
                                  _iconFor(n),
                                  color: n.isRead
                                      ? AppTheme.primary
                                      : Colors.white,
                                ),
                              ),
                              title: Text(
                                n.title,
                                style: TextStyle(
                                  fontWeight: n.isRead
                                      ? FontWeight.normal
                                      : FontWeight.bold,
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
                              trailing: Text(
                                '${n.time.day}/${n.time.month} '
                                '${n.time.hour}:${n.time.minute.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.grey),
                              ),
                              onTap: () => _open(n),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: store.notificationsForMe.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () async {
                await store.markAllNotificationsRead();
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.done_all),
              label: const Text('تعليم الكل كمقروء'),
            )
          : null,
    );
  }
}
