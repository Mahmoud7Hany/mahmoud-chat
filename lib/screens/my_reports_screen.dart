// my_reports_screen.dart — "بلاغاتي": كل البلاغات اللي بعتها
// (عن مستخدم أو رسالة أو مشكلة عامة) مع حالتها (معلّق/تمت المراجعة)
// ورد الأدمن — الصفحة دي بتظهر ليا أنا بس، ورد الأدمن بيوصلني
// في إشعار خاص بيا وبيظهر هنا.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';

/// شاشة "بلاغاتي": كل البلاغات اللي بعتها (عن مستخدم أو رسالة
/// أو مشكلة عامة) مع حالتها (معلّق/تمت المراجعة) ورد الأدمن.
/// بتظهر بلاغاتي أنا بس — رد الأدمن بيوصلني في إشعار خاص بيا
/// وبيظهر هنا، ومحدش غيري يشوف بلاغاتي.
class MyReportsScreen extends StatelessWidget {
  const MyReportsScreen({super.key, required this.store});

  /// مخزن الشات: منه كل البلاغات ومعرّف المستخدم الحالي.
  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    // فلترة: بلاغاتي أنا بس (reporterId == المستخدم الحالي).
    final mine = store.reports
        .where((r) => r.reporterId == store.currentUserId)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('🚩 بلاغاتي')),
      body: mine.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'لسه مفيش بلاغات منك — البلاغات اللي تبعتها هتظهر هنا مع رد الأدمن.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: mine.length,
              itemBuilder: (context, index) {
                final r = mine[index];
                // أي حالة غير 'pending' تعتبر مراجعة تمت (تم الحل/الرفض...).
                final resolved = r.status != 'pending';
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '🚩 ${r.reason} — على ${r.targetUserName}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                            ),
                            Chip(
                              label:
                                  Text(resolved ? 'تمت المراجعة ✅' : 'معلّق ⏳'),
                              backgroundColor: resolved
                                  ? AppTheme.greenSoftFor(
                                      Theme.of(context).brightness)
                                  : AppTheme.amberChipFor(
                                      Theme.of(context).brightness),
                            ),
                          ],
                        ),
                        if (r.description != null &&
                            r.description!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text('المشكلة: ${r.description}'),
                        ],
                        if (r.messageText != null &&
                            r.messageText!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'الرسالة المُبلَّغ عنها: "${r.messageText}"',
                            style: const TextStyle(color: Colors.grey),
                          ),
                        ],
                        if (resolved) ...[
                          const SizedBox(height: 8),
                          Text(
                            // القرار لو مفيش إجراء مسجّل: "تمت المراجعة" بس.
                            'القرار: ${r.actionTaken ?? 'تمت المراجعة'}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (r.adminReply != null &&
                              r.adminReply!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.blueSoftFor(
                                    Theme.of(context).brightness),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.blue.shade200),
                              ),
                              child: Text(
                                '💬 رد الأدمن: ${r.adminReply}',
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
