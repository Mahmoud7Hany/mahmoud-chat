// device_banned_screen.dart — شاشة "حظر الجهاز":
// النوع التالت من الحظر (حظر شامل): التطبيق نفسه ما يتفتحش عند
// المستخدم أبداً — كل مرة يفتح يظهر له رسالة الحظر دي والتطبيق
// يتقفل قدامه، وما يقدرش يعمل حساب جديد من نفس الجهاز.
// الحظر ده على الجهاز (معرّف جهاز محلي محفوظ) مش على الحساب بس.
// ملاحظة: في النسخة المحلية معرّف الجهاز محفوظ في SharedPreferences،
// فإعادة تثبيت التطبيق هتمسحه — الحظر الشامل الحقيقي عبر إعادة
// التثبيت أو جهاز جديد هيحتاج سيرفر بعدين.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
/// شاشة بتظهر بدل التطبيق كله لما الجهاز يتحظر — مفيش أي
/// تفاعل منها، والمستخدم لازم يتواصل مع الإدارة من جهاز تاني.
class DeviceBannedScreen extends StatelessWidget {
  const DeviceBannedScreen({
    super.key,
    required this.reason,
    this.until,
    this.userName,
  });

  /// سبب الحظر اللي كتبه الأدمن.
  final String reason;

  /// نهاية الحظر المؤقت — null يعني حظر جهاز دائم.
  final DateTime? until; // null = حظر جهاز دائم

  /// المستخدم اللي اتحظر جهازه (لو معروف).
  final String? userName; // المستخدم اللي اتحظر جهازه (لو معروف)

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF2A1210)
          : Colors.red.shade50,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.phonelink_erase, size: 90, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'تم حظر هذا الجهاز',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'التطبيق مقفول تماماً على الجهاز ده — مش هتقدر تفتحه '
                'ولا تعمل حساب جديد من نفس الجهاز.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (userName != null) ...[
                        Text('👤 المستخدم المحظور جهازه: $userName'),
                        const SizedBox(height: 8),
                      ],
                      Text('📌 سبب الحظر: $reason'),
                      const SizedBox(height: 8),
                      Text(
                        until == null
                            ? '⏱️ نوع الحظر: حظر جهاز دائم'
                            : '⏱️ حظر جهاز مؤقت — ينتهي يوم '
                                '${until!.day}/${until!.month}/${until!.year} '
                                'الساعة ${AppTheme.timeIsolate('${until!.hour.toString().padLeft(2, '0')}:${until!.minute.toString().padLeft(2, '0')}')}',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'الحظر ده شامل على الجهاز مش على الحساب بس. '
                'لو شايف إنه غلط، لازم تتواصل مع إدارة التطبيق من جهاز تاني.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
