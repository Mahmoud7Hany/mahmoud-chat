// statuses_screen.dart — صفحة الحالات:
// المستخدم ينزل حالة (نص بخلفية ملوّنة) وتختفي بعد 24 ساعة تلقائياً،
// وتظهر في صف خاص بالحالات مع اسم صاحبها ووقتها والوقت المتبقي.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';

/// شاشة الحالات (24 ساعة): عرض الحالات النشطة ونشر حالة جديدة
/// (نص بخلفية ملوّنة) — الحالة بتختفي تلقائياً بعد 24 ساعة،
/// وصاحبها بس اللي يقدر يمسحها قبل كده.
class StatusesScreen extends StatefulWidget {
  const StatusesScreen({super.key, required this.store});

  /// مخزن الشات: منه الحالات النشطة والنشر والمسح وصلاحية النشر.
  final ChatStore store;

  @override
  State<StatusesScreen> createState() => _StatusesScreenState();
}

class _StatusesScreenState extends State<StatusesScreen> {
  // لون الخلفية الافتراضي للحالة الجديدة (تركوازي) قبل ما يختار غيره.
  int _color = 0xFF00796B;
  // ألوان الخلفية المتاحة للحالات — نفس لوحة ألوان متجر الثيمات تقريباً.
  static const List<int> _colors = [
    0xFF00796B,
    0xFF1565C0,
    0xFF6A1B9A,
    0xFFE65100,
    0xFFC62828,
    0xFF2E7D32,
    0xFF00838F,
  ];

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final statuses = store.activeStatuses;
        return Scaffold(
          appBar: AppBar(title: const Text('الحالات 📸')),
          body: statuses.isEmpty
              ? const Center(
                  child: Text('مفيش حالات دلوقتي — نزل أول حالة!'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: statuses.length,
                  itemBuilder: (context, index) {
                    final status = statuses[index];
                    // زر المسح بيظهر لصاحب الحالة بس — غيره يشوف الحالة بس.
                    final isMine = status.userId == store.currentUserId;
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Color(status.colorValue),
                              child: Text(
                                status.userName.isNotEmpty
                                    ? String.fromCharCode(
                                        status.userName.runes.first)
                                    : '؟',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(status.userName),
                            // الساعات المتبقية قبل اختفاء الحالة (من expiresAt).
                            subtitle: Text(
                              'من ${AppTheme.timeIsolate('${status.createdAt.hour.toString().padLeft(2, '0')}:${status.createdAt.minute.toString().padLeft(2, '0')}')} • '
                              'تختفي بعد ${status.hoursLeft} ساعة ⏳',
                            ),
                            trailing: isMine
                                ? IconButton(
                                    icon: const Icon(Icons.delete,
                                        color: Colors.red),
                                    onPressed: () async {
                                      await store.deleteStatus(status.id);
                                    },
                                  )
                                : null,
                          ),
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Color(status.colorValue),
                              borderRadius: const BorderRadius.only(
                                bottomLeft: Radius.circular(12),
                                bottomRight: Radius.circular(12),
                              ),
                            ),
                            child: Text(
                              status.text,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
          // زر النشر بيظهر بس لو ميزة الحالات مفعّلة عند المستخدم —
          // لو مقفولة مفيش زر أصلاً (مش زر معطّل).
          floatingActionButton: store.canPostStatus
              ? FloatingActionButton.extended(
                  onPressed: () => _newStatus(context),
                  icon: const Icon(Icons.add),
                  label: const Text('حالة جديدة'),
                )
              : null,
        );
      },
    );
  }

  /// بيفتح نافذة نشر حالة جديدة: نص + اختيار لون الخلفية.
  /// حالة فاضية (مسافات بس) مبتتنشرش، ولو النشر اترفض (الميزة
  /// مقفولة عند المستخدم) بيظهر تنبيه يطلب التفعيل من الأدمن.
  void _newStatus(BuildContext context) {
    final ctrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('حالة جديدة (بتختفي بعد 24 ساعة)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'اكتب حالتك...',
                ),
              ),
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerRight,
                child: Text('لون الخلفية:'),
              ),
              const SizedBox(height: 6),
              // لون الخلفية المختار — الإطار الأسود بيميز اللون الحالي.
              Wrap(
                spacing: 8,
                children: _colors.map((c) {
                  return GestureDetector(
                    onTap: () => setDialog(() => _color = c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: _color == c
                            ? Border.all(color: Colors.black, width: 3)
                            : null,
                      ),
                    ),
                  );
                }).toList(),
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
                if (ctrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop();
                final ok = await widget.store.postStatus(ctrl.text, _color);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content:
                          Text('🔒 ميزة الحالات مقفولة عندك — كلّم الأدمن'),
                    ),
                  );
                }
              },
              child: const Text('نشر الحالة'),
            ),
          ],
        ),
      ),
    );
  }
}
