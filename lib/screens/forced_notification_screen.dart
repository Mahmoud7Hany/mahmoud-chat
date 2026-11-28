// forced_notification_screen.dart — إشعار إجباري بملء الشاشة:
// بيوقف أي حاجة مفتوحة (حتى لو المستخدم في شات أو أي صفحة)،
// ولازم يقراه ويضغط تأكيد عشان يكمل استخدام التطبيق.
// بيظهر للإشعارات اللي الأدمن بعتها بعلامة "إجباري" — لشخص
// واحد أو للتطبيق كله.
import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../models/models.dart';

/// إشعار إجباري بملء الشاشة: بيوقف أي حاجة مفتوحة (حتى لو المستخدم
/// في شات أو أي صفحة)، ولازم يقراه ويضغط تأكيد عشان يكمل استخدام
/// التطبيق. بيظهر للإشعارات اللي الأدمن بعتها بعلامة "إجباري" —
/// لشخص واحد أو للتطبيق كله — وبيفضل كمان في قائمة الإشعارات
/// بعد التأكيد. الخلفية البني الغامق والأصفر عشان يبان "تنبيه" مش شاشة عادية.
class ForcedNotificationScreen extends StatelessWidget {
  const ForcedNotificationScreen({
    super.key,
    required this.store,
    required this.notification,
  });

  /// مخزن الشات: منه تأكيد قراءة الإشعار الإجباري.
  final ChatStore store;

  /// الإشعار الإجباري المعروض (العنوان + النص).
  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF3E2723),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.notifications_active,
                  size: 90,
                  color: Color(0xFFFFD54F),
                ),
                const SizedBox(height: 16),
                const Text(
                  '📢 إشعار مهم من إدارة التطبيق',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Text(
                          notification.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          notification.body,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD54F),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () async {
                      // التأكيد بيشيل الإشعار الإجباري من الشاشة بس —
                      // الإشعار نفسه بيفضل في قائمة الإشعارات.
                      await store.dismissForcedNotification(notification.id);
                    },
                    child: const Text(
                      'فهمت ✅',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'الإشعار ده إجباري — مش هتقدر تكمل قبل ما تأكّد إنك قريته، وبيفضل كمان في قائمة الإشعارات.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
