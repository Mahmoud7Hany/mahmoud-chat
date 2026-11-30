// support_screen.dart — خدمة العملاء من جهة المستخدم:
// زر "تواصل مع خدمة العملاء" يفتح تذكرة جديدة، وقائمة تذاكري
// (مفتوحة/قيد المعالجة/مغلقة) مع الردود اللي بتوصل من الأدمن.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import 'support_ai_screen.dart';
import 'ticket_details_screen.dart';

/// شاشة خدمة العملاء من جهة المستخدم: بطاقة المساعد الذكي فوق،
/// وتحتها قائمة تذاكري (مفتوحة/مستنية الأدمن/مغلقة) — الضغط على
/// تذكرة بيفتح تفاصيلها وردود الأدمن عليها.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final tickets = store.myTickets();
    return Scaffold(
      appBar: AppBar(
        title: const Text('خدمة العملاء 🎧'),
      ),
      body: Column(
        children: [
          _aiCard(context),
          Expanded(
            child: tickets.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.support_agent,
                            size: 64, color: AppTheme.primary),
                        const SizedBox(height: 12),
                        const Text('لسه مفيش تذاكر — اسأل المساعد الذكي أولاً'),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: () => _openAi(context),
                          icon: const Icon(Icons.smart_toy),
                          label: const Text('اسأل المساعد الذكي'),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: tickets.length,
                    itemBuilder: (context, index) {
                      final ticket = tickets[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: AppTheme.primary,
                            child:
                                Icon(Icons.support_agent, color: Colors.white),
                          ),
                          title: Text(ticket.title),
                          subtitle: Text(
                            '${ticketStatusLabel(ticket.status)} • ${ticket.messages.length} رسائل'
                            '${ticket.isPriority ? ' • أولوية ⭐' : ''}',
                          ),
                          trailing: Chip(
                            label: Text(ticketStatusLabel(ticket.status)),
                            backgroundColor:
                                ticket.status == TicketStatus.closed
                                    ? AppTheme.deletedBubbleFor(
                                        Theme.of(context).brightness)
                                    : ticket.status == TicketStatus.waitingAdmin
                                        ? AppTheme.amberChipFor(
                                            Theme.of(context).brightness)
                                        : AppTheme.softTintFor(
                                            Theme.of(context).brightness),
                          ),
                          onTap: () => _openTicket(context, ticket),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAi(context),
        icon: const Icon(Icons.smart_toy),
        label: const Text('المساعد الذكي'),
      ),
    );
  }

  /// بطاقة المساعد الذكي — أول حاجة المستخدم يشوفها في خدمة العملاء.
  Widget _aiCard(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.softTintFor(Theme.of(context).brightness),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            backgroundColor: AppTheme.primary,
            child: Icon(Icons.smart_toy, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'المساعد الذكي 🤖',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  'هيرحب بيك ويسألك عن مشكلتك خطوة بخطوة، ويحوّلك للأدمن لو محتاج إنسان.',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _newTicket(context),
            child: const Text('تذكرة يدوية'),
          ),
        ],
      ),
    );
  }

  /// بيفتح المساعد الذكي — الطريق الأساسي لفتح تذكرة جديدة
  /// (المساعد بيجمع المشكلة الأول وبعدين يحوّلها للأدمن).
  void _openAi(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SupportAiScreen(store: widget.store),
      ),
    );
  }

  /// تذكرة يدوية من غير المساعد: العنوان + وصف المشكلة —
  /// لازم الاتنين يتمليوا، وإلا الزرار ما يبعتش حاجة.
  void _newTicket(BuildContext context) {
    final titleCtrl = TextEditingController();
    final msgCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تذكرة جديدة — خدمة العملاء'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'عنوان المشكلة'),
            ),
            TextField(
              controller: msgCtrl,
              decoration:
                  const InputDecoration(labelText: 'اشرح مشكلتك أو استفسارك'),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (titleCtrl.text.trim().isEmpty ||
                  msgCtrl.text.trim().isEmpty) {
                return;
              }
              Navigator.of(ctx).pop();
              await widget.store.createTicket(
                titleCtrl.text,
                msgCtrl.text,
              );
              if (context.mounted) {
                setState(() {});
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ التذكرة اتبعتت — هنرد عليك قريب'),
                  ),
                );
              }
            },
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
  }

  /// بيفتح تفاصيل التذكرة: كل الخطوات والردود + بانر رد الأدمن.
  void _openTicket(BuildContext context, SupportTicket ticket) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            TicketDetailsScreen(store: widget.store, ticket: ticket),
      ),
    );
  }
}
