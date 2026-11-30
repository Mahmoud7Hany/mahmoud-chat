// push_payload.dart — أدوات خالصة (من غير أي اعتماد على المنصة)
// لإشعارات Web Push عبر Cloudflare Worker (v1.5.3+48).
// كل الدوال هنا Pure Dart فممكن اختبارها في `flutter test`
// من غير متصفح؛ التنفيذ الخاص بالويب في push_service_web.dart.

import 'dart:convert';

/// أقصى طول لنص الإشعار اللي بيتبعت للـ Worker.
const int pushBodyMaxLength = 100;

/// نص الإشعار المختصر لرسالة — حسب نوعها:
/// نص → النص نفسه (متقصّر لـ 100 حرف)، صورة → «📷 صورة»،
/// صوت → «🎤 رسالة صوتية»، أي نوع تاني → النص أو «رسالة جديدة».
String pushBodyForMessage({
  required String text,
  required bool isImage,
  required bool isVoice,
}) {
  if (isVoice) return '🎤 رسالة صوتية';
  if (isImage) return '📷 صورة';
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 'رسالة جديدة 💬';
  if (trimmed.length <= pushBodyMaxLength) return trimmed;
  return '${trimmed.substring(0, pushBodyMaxLength)}…';
}

/// بيشيل الـ padding («=») من base64url — الصيغة القياسية
/// لمفاتيح Web Push من غير padding.
String pushBase64UrlEncode(List<int> bytes) {
  return base64Url.encode(bytes).replaceAll('=', '');
}

/// بيفك base64url (بـ padding أو من غيره) لبايتات —
/// بيكمّل الـ padding الناقص الأول عشان `base64Url.decode`
/// ميرميش استثناء على المفاتيح اللي من غير padding.
List<int> pushBase64UrlDecode(String input) {
  final clean = input.replaceAll('=', '');
  final pad = (4 - clean.length % 4) % 4;
  return base64Url.decode(clean + ('=' * pad));
}

/// بيبني جسم طلب الـ POST اللي بيتبعت للـ Worker:
/// الاشتراكات (endpoint + keys) + العنوان + النص القصير.
/// الاشتراك الواحد شكله: {'endpoint': ..., 'keys': {'p256dh': ..., 'auth': ...}}.
Map<String, dynamic> buildWorkerRequest({
  required List<Map<String, dynamic>> subscriptions,
  required String title,
  required String body,
}) {
  return {
    'subscriptions': subscriptions,
    'title': title,
    'body': body,
  };
}

/// بيحوّل اشتراك pushSubs (زي ما متخزن في Firestore)
/// لشكل اشتراك Web Push اللي الـ Worker (مكتبة web-push)
/// بيستقبله — بيرجع null لو الـ endpoint أو المفاتيح ناقصة.
Map<String, dynamic>? pushSubscriptionForWorker(Map<String, dynamic> doc) {
  final endpoint = doc['endpoint'];
  final keys = doc['keys'];
  if (endpoint is! String || endpoint.isEmpty) return null;
  if (keys is! Map) return null;
  final p256dh = keys['p256dh'];
  final auth = keys['auth'];
  if (p256dh is! String || p256dh.isEmpty) return null;
  if (auth is! String || auth.isEmpty) return null;
  return {
    'endpoint': endpoint,
    'keys': {'p256dh': p256dh, 'auth': auth},
  };
}
