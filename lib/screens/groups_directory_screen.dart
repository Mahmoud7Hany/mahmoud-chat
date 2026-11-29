import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../models/models.dart';
import 'chat_screen.dart';

/// شاشة «اكتشف جروبات» (v1.4.7) — قايمة الجروبات العامة من دليل
/// الجروبات: العنوان + عدد الأعضاء + مقفولة ولا لأ، وزر انضمام.
/// الجروب المقفول بيطلب كلمة المرور في ديالوج قبل الانضمام،
/// والانضمام نفسه بيتفرض من قواعد Firestore مش من الواجهة بس.
class GroupsDirectoryScreen extends StatefulWidget {
  const GroupsDirectoryScreen({super.key, required this.store});

  final ChatStore store;

  @override
  State<GroupsDirectoryScreen> createState() => _GroupsDirectoryScreenState();
}

class _GroupsDirectoryScreenState extends State<GroupsDirectoryScreen> {
  Future<void> _join(GroupDirectoryEntry entry) async {
    final store = widget.store;
    // عضو فيها أصلاً — افتحها على طول من غير ديالوج.
    final existing = store.conversations
        .where((c) => c.id == entry.convId)
        .firstOrNull;
    if (existing != null &&
        existing.memberIds.contains(store.currentUserId)) {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(store: store, conversation: existing),
        ),
      );
      return;
    }
    var password = '';
    if (entry.isLocked) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('🔐 "${entry.title}" مقفولة'),
          content: TextField(
            controller: ctrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'كلمة مرور الجروب',
              hintText: 'اكتب كلمة المرور عشان تنضم',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('انضمام'),
            ),
          ],
        ),
      );
      if (ok != true) return;
      password = ctrl.text;
    }
    final result = await store.joinGroup(entry.convId, password);
    if (!mounted) return;
    switch (result) {
      case JoinGroupResult.ok:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('انضممت لمجموعة "${entry.title}" ✅')),
        );
        final joined = store.conversations
            .where((c) => c.id == entry.convId)
            .firstOrNull;
        if (joined != null) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ChatScreen(store: store, conversation: joined),
            ),
          );
        }
      case JoinGroupResult.wrongPassword:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('🔐 كلمة المرور غلط — جرّب تاني')),
        );
      case JoinGroupResult.failed:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('⚠️ مقدرتش أنضم — حاول تاني')),
        );
      case JoinGroupResult.alreadyMember:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('إنت عضو في المجموعة دي أصلاً ✅')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final entries = widget.store.groupDirectory;
        return Scaffold(
          appBar: AppBar(title: const Text('اكتشف جروبات 👥')),
          body: entries.isEmpty
              ? const Center(
                  child: Text(
                      'مفيش جروبات عامة دلوقتي — أنشئ أول جروب من زر +'),
                )
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final isMember = widget.store.conversations.any((c) =>
                        c.id == entry.convId &&
                        c.memberIds.contains(widget.store.currentUserId));
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: ListTile(
                        leading: Text(entry.isLocked ? '🔐' : '👥',
                            style: const TextStyle(fontSize: 28)),
                        title: Text(entry.title),
                        subtitle: Text('${entry.memberCount} أعضاء'
                            '${entry.isLocked ? ' • مقفولة بكلمة مرور' : ''}'),
                        trailing: isMember
                            ? const Text('عضو بالفعل ✅',
                                style: TextStyle(color: Colors.green))
                            : ElevatedButton(
                                onPressed: () => _join(entry),
                                child: const Text('انضمام'),
                              ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
