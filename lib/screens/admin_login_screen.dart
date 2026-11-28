// admin_login_screen.dart — بوابة دخول لوحة التحكم:
// الصفحة مخفية تماماً عن المستخدمين العاديين (مفيش زر ولا رابط
// ليها في واجهتهم). الدخول ليها فقط من:
//  1) زر لوحة التحكم في الرئيسية — بيظهر لحساب أدمن/مشرف مسجّل
//     دخوله بس (المستخدم العادي ما بيشوفوش إطلاقاً)، أو
//  2) رابط «كود أدمن» الصغير في شاشة الدخول — للي معاه كود أدمن
//     لمرة واحدة من المالك (بينشئ حساب أدمن/مشرف جديد).
//  3) تصريح دخول مؤقت (كود GRANT-...): اللي معاه الكود بيدخل
//     اللوحة بالصلاحيات اللي المالك حددها في التصريح — من غير
//     حساب أدمن ومن غير كلمة سر الأدمن.
// زرار «دخول الأدمن» اتشال من شاشة الترحيب خالص: محدش بيشوف
// أي أثر للوحة قبل ما يدخل بحسابه هو.
// أي محاولة دخول من حساب غير أدمن بتترفض فوراً وتظهر "غير مسموح"
// وبتتسجل في سجل النشاط (مين حاول وإمتى).
// كلمة السر الافتراضية: 1234 — والأدمن الرئيسي بس اللي يقدر يغيّرها.
import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../data/chat_store.dart';
import '../models/models.dart';
import 'admin_screen.dart';

/// شاشة دخول لوحة التحكم بكلمة سر الأدمن (الافتراضية: 1234).
/// مخفية عن المستخدمين العاديين: حساب غير أدمن مبيشوفش حتى
/// حقل كلمة السر — بيترفض فوراً والمحاولة بتتسجل في سجل النشاط.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key, required this.store});

  /// مخزن الشات: منه صلاحية دخول اللوحة وكلمة السر والتسجيل.
  final ChatStore store;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final TextEditingController _password = TextEditingController();
  String? _error;
  // عشان محاولة الدخول المرفوضة تتسجل مرة واحدة بس رغم إعادة البناء.
  bool _deniedLogged = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  /// بيقارن كلمة السر المدخلة بكلمة سر الأدمن: صح → بيفتح اللوحة
  /// وبيستبدل الشاشة دي بيها، غلط → رسالة خطأ تحت الحقل.
  void _login() {
    if (_password.text == widget.store.adminPassword) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => AdminScreen(store: widget.store),
        ),
      );
    } else {
      setState(() => _error = 'كلمة السر غلط — حاول تاني');
    }
  }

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
    // ما يشوف حتى حقل كلمة السر. المحاولة بتتسجل في سجل النشاط.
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
    // وسم الدور المعروض في عنوان الشاشة (مالك/أدمن/مشرف).
    final role = store.me.role;
    final roleLabel = role == UserRole.superAdmin
        ? 'الأدمن الرئيسي 👑'
        : role == UserRole.admin
            ? 'أدمن'
            : 'مشرف';
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة التحكم')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.admin_panel_settings,
                  size: 72, color: AppTheme.primary),
              const SizedBox(height: 12),
              Text(
                'دخول لوحة التحكم\nدورك الحالي: $roleLabel',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'كلمة السر الافتراضية: 1234 (الأدمن الرئيسي بس يقدر يغيّرها)',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _password,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'كلمة سر الأدمن',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _login(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _login,
                  child: const Text('دخول'),
                ),
              ),
              const SizedBox(height: 12),
              // سويتش كود الدعوة إجباري/اختياري — مطلوب هنا كمان
              // (زي صفحة الدعوات): الطاقم يقدر يقلبه من صفحة الدخول.
              SwitchListTile(
                title:
                    const Text('كود الدعوة إجباري لإنشاء حساب ✉️'),
                subtitle: Text(store.inviteRequired
                    ? 'إجباري 🔒 — لازم كود دعوة صالح عشان إنشاء الحساب'
                    : 'اختياري 🔓 — أي حد يقدر ينشئ حساب ويدخل'),
                value: store.inviteRequired,
                onChanged: (v) async {
                  await store.setInviteRequired(v);
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
