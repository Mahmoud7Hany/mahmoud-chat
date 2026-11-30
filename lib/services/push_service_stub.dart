// push_service_stub.dart — نسخة فاضية (من غير ويب):
// على الموبايل/سطح المكتب مفيش PushManager فكل دوال
// الـ Web Push بترجع من غير ما تعمل حاجة، ومن غير ما تكسر الإرسال.

/// بيضمن وجود اشتراك Web Push للمستخدم — فاضي برّه الويب.
Future<void> ensurePushSubscription(String userId) async {}

/// بيبعت إشعار Web Push للمستلمين بعد رسالة ناجحة — فاضي برّه الويب.
Future<void> notifyPushRecipients({
  required List<String> recipientIds,
  required String title,
  required String body,
}) async {}
