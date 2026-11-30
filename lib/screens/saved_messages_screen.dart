// saved_messages_screen.dart — "الرسائل المحفوظة":
// أي رسالة المستخدم يحفظها (بالنجمة ⭐ من الضغط المطوّل) تظهر هنا
// مع اسم المحادثة ووقتها، والضغط عليها يفتح المحادثة الأصلية.
import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../models/models.dart';
import 'chat_screen.dart';

/// شاشة "الرسائل المحفوظة": أي رسالة المستخدم يحفظها (بالنجمة ⭐
/// من الضغط المطوّل) تظهر هنا مع اسم المحادثة ووقتها، والضغط
/// عليها يفتح المحادثة الأصلية. النجمة في كل صف بتلغي الحفظ.
class SavedMessagesScreen extends StatelessWidget {
  const SavedMessagesScreen({super.key, required this.store});

  /// مخزن الشات: منه الرسايل المحفوظة وأسماء المستخدمين.
  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    final starred = store.starredMessages();
    return Scaffold(
      appBar: AppBar(title: const Text('الرسائل المحفوظة ⭐')),
      body: starred.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'لسه مفيش رسائل محفوظة.\n'
                  'اضغط مطوّلاً على أي رسالة واختار "حفظ الرسالة ⭐" عشان تظهر هنا.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              itemCount: starred.length,
              itemBuilder: (context, index) {
                final msg = starred[index];
                final conv = _findConversation(msg);
                return Card(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: const Icon(Icons.star, color: Colors.amber),
                    ),
                    title: Text(msg.displayText),
                    subtitle: Text(
                      '${conv?.title ?? 'محادثة'} • '
                      'من ${store.userName(msg.senderId)} • '
                      '${msg.time.day}/${msg.time.month}/${msg.time.year}',
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.star, color: Colors.amber),
                      tooltip: 'إلغاء الحفظ',
                      onPressed: () async {
                        // إلغاء الحفظ من المحادثة الأصلية (مش من هنا بس).
                        if (conv != null) {
                          await store.toggleStar(conv.id, msg.id);
                        }
                      },
                    ),
                    // الضغط على الصف بيفتح المحادثة الأصلية؛ لو المحادثة
                    // اتمسحت (conv == null) الصف مش قابل للضغط.
                    onTap: conv == null
                        ? null
                        : () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ChatScreen(
                                    store: store, conversation: conv),
                              ),
                            );
                          },
                  ),
                );
              },
            ),
    );
  }

  /// بيلاقي المحادثة اللي الرسالة دي جواها (بمعرّف الرسالة) —
  /// عشان الضغط عليها يفتح المحادثة الأصلية. بيرجع null لو
  /// الرسالة مش في أي محادثة حالية (اتمسحت مثلاً).
  Conversation? _findConversation(ChatMessage msg) {
    for (final conv in store.conversations) {
      if (conv.messages.any((m) => m.id == msg.id)) return conv;
    }
    return null;
  }
}
