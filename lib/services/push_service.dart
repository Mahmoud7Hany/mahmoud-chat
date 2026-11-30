// push_service.dart — إشعارات Web Push عبر Cloudflare Worker (v1.5.3+48):
// اشتراك PushManager + حفظه في pushSubs/{uid} + إرسال إشعار
// للمستلمين بعد كل رسالة DM/مجموعة ناجحة (الـ Worker هو اللي
// بيبعت فعلياً بمفتاح VAPID؛ التطبيق بيجيب الاشتراكات بس).
// الملف ده مجرد موزّع: بيصدّر نسخة الويب لو التطبيق شغال
// على الويب، ونسخة الـ stub الفاضية (من غير أي عمل) لو شغال
// موبايل/ديسكتوب — الـ Web Push تصميمه للـ PWA على الويب بس.
export 'push_service_stub.dart'
    if (dart.library.html) 'push_service_web.dart';
