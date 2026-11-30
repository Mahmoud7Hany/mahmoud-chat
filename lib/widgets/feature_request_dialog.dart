// feature_request_dialog.dart — نافذة قرار الأدمن على طلب تفعيل ميزة:
// موافقة ومنح ✅ / رفض مع سبب ❌ / تجاهل ⏭️، مع حقل سبب بيظهر
// للمستخدم في الإشعار وفي «المزايا 🔓» وفي التذكرة المرتبطة.
// بتتفتح من لوحة الأدمن ← المزايا ومن التذكرة نفسها.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../core/constants.dart';
import '../data/chat_store.dart';
import '../models/models.dart';

/// يفتح نافذة القرار ويرجع true لو اتاخد قرار (عشان الشاشة
/// اللي فتحتها تعمل تحديث لو محتاجة).
Future<bool> showFeatureRequestDecisionDialog(
  BuildContext context,
  ChatStore store,
  FeatureRequest req,
) async {
  final reasonCtrl = TextEditingController();
  final featureName = AppConstants.featureNames[req.feature] ?? req.feature;
  final featureDesc = AppConstants.featureDescriptions[req.feature] ?? '';
  // تنبيه: لو الميزة مقفولة على مستوى التطبيق كله، الموافقة
  // لوحدها مش هتفتحها للشخص ده — لازم المفتاح العام يتفتح.
  final globalOff = store.globalFeatures[req.feature] == false;
  // اتاخد قرار فعلاً ولا النافذة اتقفلت من غير قرار (بيتحدد قيمة الرجوع).
  var decided = false;

  /// بينفّذ القرار (موافقة/رفض/تجاهل) مع السبب المكتوب، ولو نجح
  /// بيقفل النافذة وبيظهر تأكيد. لو فشل (ok == false) النافذة
  /// بتفضل مفتوحة عشان الأدمن يحاول تاني.
  Future<void> decide({required bool approve, required bool ignore}) async {
    final ok = await store.decideFeatureRequest(
      req.id,
      approve: approve,
      ignore: ignore,
      reason: reasonCtrl.text,
    );
    if (!ok) return;
    decided = true;
    if (context.mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(approve
              ? '✅ اتوافق على الطلب واتفتحت الميزة لـ ${req.userName}'
              : ignore
                  ? '⏭️ تم تجاهل الطلب'
                  : '❌ تم رفض الطلب — ووصله إشعار بالسبب'),
        ),
      );
    }
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('طلب تفعيل ميزة: $featureName'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${req.userName} طلب تفعيل ميزة "$featureName"'
                '${featureDesc.isNotEmpty ? ' — $featureDesc' : ''}.'),
            Text(
              'من ${req.createdAt.day}/${req.createdAt.month}/${req.createdAt.year}',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            if (globalOff) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.amberSoftFor(
                      Theme.of(context).brightness),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber),
                ),
                child: const Text(
                  '⚠️ الميزة دي مقفولة على مستوى التطبيق كله — الموافقة لوحدها مش هتفتحها للشخص ده غير لما المفتاح العام يتفتح من فوق (قسم المزايا).',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(
                labelText: 'سبب القرار (بيظهر للمستخدم)',
                hintText: 'مثال: الميزة دي للمشتركين بس دلوقتي',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => decide(approve: true, ignore: false),
          icon: const Icon(Icons.check_circle, color: Colors.green),
          label: const Text('موافقة ومنح ✅',
              style: TextStyle(color: Colors.green)),
        ),
        TextButton.icon(
          onPressed: () => decide(approve: false, ignore: false),
          icon: const Icon(Icons.cancel, color: Colors.red),
          label: const Text('رفض مع السبب ❌',
              style: TextStyle(color: Colors.red)),
        ),
        TextButton.icon(
          onPressed: () => decide(approve: false, ignore: true),
          icon: const Icon(Icons.skip_next, color: Colors.grey),
          label: const Text('تجاهل ⏭️'),
        ),
      ],
    ),
  );
  // الكنترولر بيتعمل dispose بعد ما النافذة تتقفل (مش قبلها،
  // عشان حقل السبب بيقراه decide أثناء ما النافذة مفتوحة).
  reasonCtrl.dispose();
  return decided;
}
