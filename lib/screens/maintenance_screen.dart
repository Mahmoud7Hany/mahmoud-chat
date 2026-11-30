// maintenance_screen.dart — شاشة وضع الصيانة: التطبيق مقفول مؤقتاً
// برسالة من الأدمن. الأدمن الرئيسي بس اللي يقدر يدخل رغم الصيانة.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';

/// شاشة وضع الصيانة: التطبيق مقفول مؤقتاً برسالة من الأدمن
/// (وبتاريخ رجوع متوقع لو الأدمن حدده، أو نهاية صيانة مجدولة).
/// مفيش أي تفاعل من هنا — الأدمن الرئيسي بس اللي يقدر يدخل
/// رغم الصيانة (من مكان تاني مش من الشاشة دي).
class MaintenanceScreen extends StatelessWidget {
  const MaintenanceScreen({super.key, required this.store});

  /// مخزن الشات: منه رسالة الصيانة وتواريخ الرجوع المتوقعة.
  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.build, size: 90, color: AppTheme.primary),
              const SizedBox(height: 16),
              const Text(
                'التطبيق تحت الصيانة',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                store.maintenanceMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              // الوقت المتوقع لرجوع التطبيق (لو الأدمن حدده).
              if (store.maintenanceReturnAt != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.softTintFor(
                        Theme.of(context).brightness),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '⏰ الوقت المتوقع للرجوع: '
                    '${store.maintenanceReturnAt!.day}/${store.maintenanceReturnAt!.month}/${store.maintenanceReturnAt!.year} '
                    'الساعة ${AppTheme.timeIsolate('${store.maintenanceReturnAt!.hour.toString().padLeft(2, '0')}:${store.maintenanceReturnAt!.minute.toString().padLeft(2, '0')}')}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF80CBC4)
                          : AppTheme.primary,
                    ),
                  ),
                ),
              ],
              // صيانة مجدولة بوقت نهاية (لو فيه).
              if (store.scheduledMaintenanceEnd != null) ...[
                const SizedBox(height: 8),
                Text(
                  'تنتهي الصيانة يوم ${store.scheduledMaintenanceEnd!.day}/${store.scheduledMaintenanceEnd!.month} '
                  'الساعة ${AppTheme.timeIsolate('${store.scheduledMaintenanceEnd!.hour.toString().padLeft(2, '0')}:${store.scheduledMaintenanceEnd!.minute.toString().padLeft(2, '0')}')}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
              const SizedBox(height: 24),
              const Text(
                'ارجع بعد شوية — هنرجع قريب إن شاء الله 🔧',
                style: TextStyle(color: AppTheme.primary),
              ),
              const SizedBox(height: 12),
              const Text(
                'أثناء الصيانة مفيش أي حاجة تقدر تعملها غير قراءة الرسالة دي — '
                'الأدمن بس هو اللي يقدر يدخل التطبيق دلوقتي.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
