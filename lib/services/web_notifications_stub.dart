// web_notifications_stub.dart — نسخة غير الويب: كل الدوال
// no-op وبترجع false، عشان الكود المشترك يشتغل من غير ويب
// (من غير ما يستورد dart:html اللي مش موجود برا الويب).

/// بيطلب إذن إشعارات المتصفح — برا الويب مفيش إذن أصلاً، بيرجع false على طول.
Future<bool> requestWebNotificationPermission() async => false;

/// هل إشعارات المتصفح مدعومة؟ برا الويب دايماً false.
bool get webNotificationsSupported => false;

/// هل المستخدم سمح بإشعارات المتصفح؟ برا الويب دايماً false.
bool get webNotificationPermissionGranted => false;

/// بيعرض إشعار نظام — برا الويب مبيعملش حاجة (no-op).
void showWebNotification(String title, String body) {}
