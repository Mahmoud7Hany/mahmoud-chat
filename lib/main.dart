// main.dart — نقطة بداية التطبيق.
// التوجيه كله هنا، وبيسمع تغييرات المخزن لحظياً (AnimatedBuilder):
// أي تغيير الأدمن يعمله — حظر، فك حظر، صيانة، رسالة إجبارية،
// تغيير لون/اسم — بينعكس فوراً على كل الشاشات من غير إعادة تشغيل.
// ترتيب الفحص عند كل فتح للتطبيق وعند كل تغيير:
//  1) حظر جهاز شامل → شاشة حظر الجهاز (التطبيق ما يتفتحش أبداً).
//  2) مفيش جلسة → بوابة الدعوة (لو مطلوبة) ثم شاشة الترحيب/الدخول.
//  3) المستخدم محظور (مؤقت/دائم) → شاشة "تم حظرك" بالسبب والمدة.
//     (الحظر المؤقت بيفك لوحده لما مدته تعدّي ويرجع يدخل عادي).
//  3.5) الإغلاق الكامل (والمستخدم مش معفي ومفيش منحة) →
//     شاشة الإغلاق بالكود — الطرد فوري ولحظي.
//  4) وضع الصيانة (والمستخدم مش أدمن) → شاشة الصيانة بالسبب
//     والوقت المتوقع للرجوع — الأدمن بس اللي بيدخل أثناء الصيانة.
//  5) رسالة أدمن إجبارية معلّقة → شاشة الرسالة بملء الشاشة
//     لحد ما يضغط تأكيد.
//  6) غير كده → الرئيسية (المحادثات).
// ملاحظات ثابتة من مشروع كهرباء المباني:
//  - خط Cairo محلي من assets/fonts، لا google_fonts إطلاقاً.
//  - <html dir="ltr"> في web/index.html، والـ RTL من Flutter بس.
//  - HTML renderer في البناء: flutter build web --web-renderer html.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_theme.dart';
import 'data/chat_store.dart';
import 'models/models.dart';
import 'screens/auth_screen.dart';
import 'screens/banned_screen.dart';
import 'screens/device_banned_screen.dart';
import 'screens/forced_message_screen.dart';
import 'screens/forced_notification_screen.dart';
import 'screens/home_screen.dart';
import 'screens/invite_gate_screen.dart';
import 'screens/lockdown_screen.dart';
import 'screens/maintenance_screen.dart';

/// نقطة دخول التطبيق: بيحمّل البيانات المحفوظة محلياً (أو التجريبية
/// أول مرة)، ويشغّل المؤقّت الدوري للمجدولة والحظر والصيانة،
/// وبعدين بيفتح واجهة التطبيق.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = ChatStore();
  // الواجهة بتترسم فوراً (شاشة تحميل) — من غير ما تستنى Firebase.
  // التهيئة وتحميل البيانات بيحصلوا في الخلفية بمهلة محددة
  // (ChatStore.boot): لو علّقوا، شاشة التحميل بتعرض رسالة
  // وزرار إعادة محاولة بدل الشاشة البيضاء.
  runApp(ChatApp(store: store));
  store.startScheduler(); // المؤقت الدوري (مجدولة/مؤقتة/حظر/صيانة)
  store.startPresenceTracking(); // نبضة الحضور: متصل/غير متصل كل دقيقتين وإنت فاتح
  unawaited(store.boot());
}

/// جذر واجهة التطبيق: MaterialApp عربي RTL بخط Cairo، بيسمع
/// تغييرات المخزن لحظياً (AnimatedBuilder) فأي تغيير من الأدمن
/// — لون، اسم، حظر، صيانة — بينعكس فوراً من غير إعادة تشغيل.
class ChatApp extends StatelessWidget {
  const ChatApp({super.key, required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        return MaterialApp(
          title: store.appName,
          debugShowCheckedModeBanner: false,
          // الثيم بيسمع لون الأدمن/المستخدم والوضع الليلي فوراً.
          theme: AppTheme.light(
            primaryColor: store.effectiveThemeColor,
          ),
          darkTheme: AppTheme.dark(
            primaryColor: store.effectiveThemeColor,
          ),
          themeMode: store.darkMode ? ThemeMode.dark : ThemeMode.light,
          // عربي RTL من Flutter فقط (الـ HTML shell نفسه dir="ltr").
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: _Root(store: store),
        );
      },
    );
  }
}

/// الشاشة الجذر: بتتبدل فوراً مع أي تغيير في المخزن.
class _Root extends StatelessWidget {
  const _Root({required this.store});

  final ChatStore store;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        if (store.isLoading) {
          // شاشة تحميل فورية (من غير Firebase): اسم التطبيق + مؤشر،
          // ولو التشغيل علّق (bootError) رسالة واضحة وزرار إعادة
          // محاولة وزرار متابعة من غير اتصال.
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      store.appName,
                      style: const TextStyle(
                          fontSize: 28, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 24),
                    if (store.bootError == null) ...[
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      const Text('جاري تحميل التطبيق...'),
                    ] else ...[
                      const Icon(Icons.cloud_off,
                          size: 48, color: Colors.orange),
                      const SizedBox(height: 12),
                      const Text(
                        'الاتصال بالسيرفر بطيء أو مقطوع',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        store.bootError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => store.boot(),
                          child: const Text('إعادة المحاولة 🔄'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => store.continueOffline(),
                        child: const Text('المتابعة من غير اتصال'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }
        // 1) حظر جهاز شامل: التطبيق نفسه ما يتفتحش — قبل أي حاجة.
        if (store.isDeviceCurrentlyBanned) {
          return DeviceBannedScreen(
            reason: store.deviceBanReason ?? 'حظر جهاز من إدارة التطبيق',
            until: store.deviceBanUntil,
            userName: store.deviceBanUserName,
          );
        }
        // 2) مفيش جلسة محفوظة → الدخول.
        if (!store.hasSession) {
          if (!store.hasJoined && store.inviteRequired) {
            return InviteGateScreen(store: store);
          }
          return WelcomeScreen(store: store);
        }
        final me = store.me;
        // 3) محظور (حظر مؤقت بمدة أو حظر نهائي على الحساب):
        // التطبيق يتقفل قدامه فوراً وتظهر شاشة الحظر بالسبب والمدة،
        // حتى لو كان في محادثة — وكل مرة يفتح التطبيق وهو محظور
        // يشوف شاشة الحظر بس لحد ما الأدمن يفك الحظر.
        // استثناء: من شاشة الحظر يقدر يتواصل مع الدعم للاعتراض
        // (إلا لو الأدمن قفل عليه الدعم).
        if (me.isCurrentlyBanned) {
          return BannedScreen(store: store);
        }
        // 3.5) الإغلاق الكامل: المستخدم العادي من غير كود صالح
        // بيتطرد لشاشة الإغلاق فوراً (حتى لو في جلسة شغالة) —
        // والمالك/الأدمن/المودريتور معفيين ومبيشوفوهاش.
        if (store.isLockedOut) {
          return LockdownScreen(store: store);
        }
        // 4) وضع الصيانة: كل المستخدمين العاديين يشوفوا شاشة صيانة
        // كاملة (السبب + الوقت المتوقع للرجوع) وما يقدروش يعملوا
        // أي حاجة — الأدمن بس اللي بيدخل ويشتغل أثناء الصيانة.
        final isAdmin =
            me.role == UserRole.superAdmin || me.role == UserRole.admin;
        if (store.maintenanceMode && !isAdmin) {
          return MaintenanceScreen(store: store);
        }
        // 5) رسالة أدمن إجبارية معلّقة: توقف الشاشة بملء الشاشة
        // لحد ما يقراها ويضغط تأكيد.
        final forced = store.pendingForcedMessage;
        if (forced != null) {
          return ForcedMessageScreen(store: store, message: forced);
        }
        // 5.5) إشعار إجباري معلّق: يطلع في نص الشاشة بملء الشاشة
        // فوق أي حاجة مفتوحة لحد ما يقراه ويضغط "فهمت".
        final forcedNotif = store.pendingForcedNotification;
        if (forcedNotif != null) {
          return ForcedNotificationScreen(
              store: store, notification: forcedNotif);
        }
        // 6) الرئيسية.
        return HomeScreen(store: store);
      },
    );
  }
}
