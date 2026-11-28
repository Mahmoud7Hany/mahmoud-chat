// report_dialog.dart — نموذج بلاغ موحّد: السبب (فئة مختارة) + إيه المشكلة
// (شرح بالتفصيل). بيستخدم للإبلاغ عن مستخدم أو رسالة أو مشكلة عامة،
// والبلاغ بيروح للدعم (إشعارات الإدارة) والرد بيظهر للمُبلِّغ هو بس.
import 'package:flutter/material.dart';

/// فئات سبب البلاغ.
const List<String> reportReasons = [
  'إساءة أو شتيمة',
  'محتوى غير لائق',
  'احتيال أو نصب',
  'مضايقة',
  'مشكلة تقنية',
  'أخرى',
];

/// بيفتح نموذج البلاغ ويرجع (السبب، وصف المشكلة) — أو null لو اتلغى.
Future<({String reason, String description})?> showReportForm(
  BuildContext context, {
  required String title,
}) async {
  // السبب الافتراضي هو أول فئة في القائمة ('إساءة أو شتيمة').
  var reason = reportReasons.first;
  final descCtrl = TextEditingController();
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('السبب',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: reason,
                isExpanded: true,
                items: reportReasons
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => reason = v);
                },
              ),
              const SizedBox(height: 16),
              const Text('إيه المشكلة؟',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  hintText: 'اشرح اللي حصل بالتفصيل...',
                  border: OutlineInputBorder(),
                ),
                maxLines: 4,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('إرسال البلاغ'),
          ),
        ],
      ),
    ),
  );
  // إلغاء (أو قفل النافذة من برا) → null، يعني مفيش بلاغ.
  if (result != true) return null;
  // الوصف بيرجع من غير مسافات زيادة في الأول والآخر.
  return (reason: reason, description: descCtrl.text.trim());
}
