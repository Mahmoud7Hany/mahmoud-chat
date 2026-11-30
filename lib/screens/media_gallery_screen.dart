// media_gallery_screen.dart — معرض الوسائط الخاص بكل محادثة:
// كل الصور والرسائل الصوتية اللي اتبعتت في المحادثة دي في مكان واحد.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../models/models.dart';

/// معرض الوسائط الخاص بكل محادثة: كل الصور والرسائل الصوتية
/// اللي اتبعتت في المحادثة دي في مكان واحد (شبكة 3 أعمدة).
/// الرسايل المحذوفة مبتظهرش، والوسائط هنا أيقونات بس (تجريبية)
/// — الضغط عليها مبيفتحش عرض كامل لسه.
class MediaGalleryScreen extends StatelessWidget {
  const MediaGalleryScreen({
    super.key,
    required this.store,
    required this.conversation,
  });

  /// مخزن الشات: منه اسم مرسل كل رسالة.
  final ChatStore store;

  /// المحادثة اللي بيتعرض معرض وسائطها.
  final Conversation conversation;

  @override
  Widget build(BuildContext context) {
    // صور + رسايل صوتية بس، ومن غير المحذوفة.
    final media = conversation.messages
        .where((m) =>
            !m.isDeleted &&
            (m.type == MessageType.image || m.type == MessageType.voice))
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text('وسائط: ${conversation.title}'),
      ),
      body: media.isEmpty
          ? const Center(
              child: Text(
                'لسه مفيش صور أو رسائل صوتية في المحادثة دي.',
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: media.length,
              itemBuilder: (context, index) {
                final msg = media[index];
                final isImage = msg.type == MessageType.image;
                return Container(
                  decoration: BoxDecoration(
                    color: AppTheme.softTintFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isImage ? Icons.image : Icons.mic,
                        size: 36,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF80CBC4)
                            : AppTheme.primary,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isImage ? 'صورة' : 'رسالة صوتية',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        store.userName(msg.senderId),
                        style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
