// admin_login_screen.dart — بوابة دخول لوحة التحكم:
// الدخول للوحة مربوط بدور الحساب (مالك/أدمن/مشرف — الدور جاي من
// السيرفر ومتطبّق في قواعد Firestore) أو بتصريح دخول مؤقت
// (كود GRANT-...) أنشأه المالك. مفيش أي كلمة سر ثابتة للوحة
// (مفيش أي كلمة سر ثابتة للوحة — اتلغت نهائياً):
// اللي معهوش دور ولا تصريح مبيشوفش اللوحة أصلاً، وأي محاولة
// بتترفض وتتسجل في سجل النشاط.
// الدخول ليها فقط من:
//  1) زر لوحة التحكم في الرئيسية — بيظهر لحساب أدمن/مشرف مسجّل
//     دخوله بس (المستخدم العادي ما بيشوفوش إطلاقاً)، أو
//  2) رابط «كود أدمن» الصغير في شاشة الدخول — للي معاه كود أدمن
//     لمرة واحدة من المالك (بينشئ حساب أدمن/مشرف جديد).
//  3) تصريح دخول مؤقت (كود GRANT-...): اللي معاه الكود بيدخل
//     اللوحة بالصلاحيات اللي المالك حددها في التصريح — من غير
//     حساب أدمن ومن غير كلمة سر الأدمن.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import 'admin_screen.dart';

/// بوابة لوحة التحكم: الطاقم (دوره من السيرفر) بيدخل اللوحة
/// مباشرة من غير أي كلمة سر، وصاحب التصريح المؤقت بيشوف شاشة
/// التصريح. حساب غير أدمن مبيشوفش اللوحة — بيترفض فوراً
/// والمحاولة بتتسجل في سجل النشاط.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key, required this.store});

  /// مخزن الشات: منه صلاحية دخول اللوحة والتسجيل.
  final ChatStore store;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  // عشان محاولة الدخول المرفوضة تتسجل مرة واحدة بس رغم إعادة البناء.
  bool _deniedLogged = false;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    // جلسة تصريح مؤقت نشطة: دخول مباشر للوحة من غير كلمة
    // سر الأدمن — التصريح نفسه هو الإذن.
    if (store.isGrantSession) {
      final grant = store.activeGrant!;
      return Scaffold(
        appBar: AppBar(title: const Text('لوحة التحكم')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.key,
                    size: 72, color: AppTheme.primary),
                const SizedBox(height: 12),
                const Text(
                  'أنت داخل بتصريح مؤقت 🔑',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'صلاحياتك محدودة حسب التصريح.\nالاستخدام: ${grant.maxUses == 0 ? 'مرات غير محدودة' : '${grant.usesCount}/${grant.maxUses}'} • الصلاحية: ${grant.validityLabel}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => AdminScreen(store: store),
                        ),
                      );
                    },
                    child: const Text('دخول اللوحة'),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () async {
                    await store.endGrantSession();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: const Text('إنهاء الدخول 🚪'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    // ⛔ حماية: حساب غير أدمن (مستخدم عادي) مرفوض فوراً — من غير
    // ما يشوف أي حاجة من اللوحة. المحاولة بتتسجل في سجل النشاط.
    if (!store.canAccessAdminPanel) {
      if (!_deniedLogged) {
        _deniedLogged = true;
        // التسجيل بعد أول إطار عشان ميتعملش أثناء البناء نفسه.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => store.logUnauthorizedAdminAttempt(),
        );
      }
      return Scaffold(
        appBar: AppBar(title: const Text('لوحة التحكم')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.no_encryption, size: 80, color: Colors.red),
                SizedBox(height: 16),
                Text(
                  'غير مسموح ⛔',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'لوحة التحكم للأدمن والمشرفين بس.\n'
                  'محاولتك دي اتسجلت في سجل النشاط.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
    }
    // الطاقم: الدور جاي من السيرفر (قواعد Firestore هي اللي
    // بتطبّقه فعلاً — أي تعديل محلي للدور مبيفتحش أي صلاحية
    // حقيقية، لأن كل قراءة/كتابة حساسة بتتفحص من دور السحابة)
    // — فالدخول مباشر من غير كلمة سر.
    return AdminScreen(store: store);
  }
}
