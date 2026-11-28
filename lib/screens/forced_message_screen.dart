// forced_message_screen.dart — رسالة الأدمن الإجبارية بملء الشاشة:
// بتوقف أي حاجة مفتوحة، ولازم المستخدم يقراها ويضغط تأكيد
// عشان يكمل استخدام التطبيق.
import 'package:flutter/material.dart';

import '../data/chat_store.dart';
import '../models/models.dart';

/// رسالة الأدمن الإجبارية بملء الشاشة: بتوقف أي حاجة مفتوحة،
/// ولازم المستخدم يقراها ويضغط تأكيد عشان يكمل استخدام التطبيق.
/// غير الإشعار الإجباري: دي رسالة مباشرة من الأدمن لشخص (أو للكل)
/// وبتظهر اسم اللي بعتها، والخلفية الحمرا عشان تبان أخطر/أهم.
class ForcedMessageScreen extends StatelessWidget {
  const ForcedMessageScreen({
    super.key,
    required this.store,
    required this.message,
  });

  /// مخزن الشات: منه تأكيد قراءة الرسالة الإجبارية.
  final ChatStore store;

  /// الرسالة الإجبارية المعروضة (النص + مين بعتها).
  final ForcedMessage message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.red.shade700,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.announcement,
                  size: 90,
                  color: Colors.white,
                ),
                const SizedBox(height: 16),
                const Text(
                  'رسالة مهمة من إدارة التطبيق',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'من: ${message.createdBy}',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      message.text,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.red.shade700,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: () async {
                      // التأكيد بيسجّل إن المستخدم قرا الرسالة وبيفتح التطبيق تاني.
                      await store.acknowledgeForcedMessage(message.id);
                    },
                    child: const Text(
                      'قرأت الرسالة وفهمتها — تأكيد ✓',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'مش هتقدر تكمل استخدام التطبيق قبل ما تأكّد قراءة الرسالة.',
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
