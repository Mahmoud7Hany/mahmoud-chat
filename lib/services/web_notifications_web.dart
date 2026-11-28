// web_notifications_web.dart — نسخة الويب (dart:html):
// طلب إذن إشعارات المتصفح وعرض إشعار نظام؛ الضغط على الإشعار
// بيقفله (والتبويب نفسه مفتوح أصلاً في المتصفح).
// ملاحظة: إشعارات المتصفح بتشتغل على الويب بس، وبتحتاج إذن
// صريح من المستخدم أول مرة — من غير الإذن مبيظهرش أي إشعار.
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// هل المتصفح ده بيدعم إشعارات النظام أصلاً؟
bool get webNotificationsSupported => html.Notification.supported;

/// هل المستخدم سمح فعلاً بإشعارات المتصفح؟ (من غيرها مفيش إشعار بيظهر).
bool get webNotificationPermissionGranted =>
    html.Notification.permission == 'granted';

/// بيطلب إذن إشعارات المتصفح من المستخدم — بيرجع true لو وافق.
/// لو المتصفح مش بيدعم الإشعارات بيرجع false من غير ما يسأل.
Future<bool> requestWebNotificationPermission() async {
  if (!html.Notification.supported) return false;
  final permission = await html.Notification.requestPermission();
  return permission == 'granted';
}

/// بيعرض إشعار نظام (عنوان + نص) — لو الإذن مش متاخد مبيعملش
/// حاجة. الضغط على الإشعار بيقفله بس، والتبويب مفتوح أصلاً.
void showWebNotification(String title, String body) {
  if (!webNotificationPermissionGranted) return;
  final notification = html.Notification(title, body: body);
  notification.onClick.listen((_) => notification.close());
}
