// push_service_web.dart — تنفيذ الويب لإشعارات Web Push
// عبر Cloudflare Worker (v1.5.3+48).
// التدفق: بعد الدخول بنطلب إذن الإشعارات مرة واحدة (المتصفح
// نفسه مبيسألش غير مرة — لو الإذن متاخد أو مرفوض بيرجع
// الحالة من غير سؤال)، وبنشترك في PushManager بمفتاح VAPID
// العام بتاع الـ Worker، وبنحفظ الاشتراك في pushSubs/{uid}.
// وبعد كل رسالة DM/مجموعة ناجحة بنقرأ اشتراكات المستلمين
// (قراءات لمرة واحدة، من غير listeners) وبنبعتها للـ Worker
// مع توكن ID بتاع المُرسل — والـ Worker هو اللي بيبعت فعلياً.
// ملحوظة أمان: مفيش أي سرّ هنا — المفتاح العام والـ URL
// مش أسرار؛ المفتاح الخاص (VAPID) موجود في الـ Worker بس.

// ignore: avoid_web_libraries_in_flutter
import 'dart:convert';
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase_backend.dart';
import 'push_payload.dart';
import 'web_notifications.dart';

/// رابط الـ Worker اللي بيبعت إشعارات Web Push.
/// ⚠️ placeholder فاضي لحد ما محمود ينشئ الـ Worker ويدّينا
/// الـ URL بالظبط بعد ما ينشره بنفسه — طول ما هو فاضي
/// الإرسال بيعمل no-op من غير أي طلب شبكة.
const String pushWorkerUrl =
    'https://mahmoud-chat-push.rh2811100.workers.dev';

/// المفتاح العام VAPID بتاع الـ Worker (مش سرّي — ممكن يتدفع).
/// ⚠️ placeholder فاضي لحد ما محمود يولّد زوج مفاتيح VAPID
/// ويدّينا المفتاح العام بس (الخاص بيتضبط secret في الـ Worker).
/// طول ما هو فاضي مفيش اشتراك بيتعمل ومفيش إذن بيتطلب.
const String pushWorkerVapidPublicKey =
    'BFwymRzTPTwkBW3ynCItOJfo-4kTShavPGFj66_dnkbtj3jTagZw3Ju8lIgxIkPI75xprKUt2Xdbl_a2JUcZLoE';

/// بيضمن وجود اشتراك Web Push للمستخدم: إذن (مرة واحدة) +
/// اشتراك PushManager + حفظه في pushSubs/{uid}.
/// بيرجع بصمت لو المفتاح العام لسه فاضي، أو المتصفح مش بيدعم
/// الإشعارات، أو المستخدم رفض الإذن، أو حصل أي خطأ —
// الاشتراك تحسين مش أساسي فعمره ما يكسر الدخول.
Future<void> ensurePushSubscription(String userId) async {
  if (pushWorkerVapidPublicKey.isEmpty) return;
  if (!webNotificationsSupported) return;
  try {
    final granted = await requestWebNotificationPermission();
    if (!granted) return;
    // الـ subscribe في dart:html بياخد Map مش PushSubscriptionOptions
    // (الكلاس ده مالوش constructor عام) — والمفتاح بيتبعت Uint8List
    // فبيتحوّل لـ Uint8Array في JS.
    final container = html.window.navigator.serviceWorker;
    if (container == null) return;
    final registration = await container.ready;
    final pushManager = registration.pushManager;
    if (pushManager == null) return;
    // ملحوظة: الربط بتاع dart:html بيقول إن getSubscription بترجع
    // PushSubscription مش nullable، بس JS فعلياً بترجع null لما
    // مفيش اشتراك — فبنعدّي على dynamic عشان الـ null يوصل صح.
    final dynamic existingSub = await pushManager.getSubscription();
    html.PushSubscription? subscription =
        existingSub as html.PushSubscription?;
    subscription ??= await pushManager.subscribe({
      'userVisibleOnly': true,
      'applicationServerKey': Uint8List.fromList(
        pushBase64UrlDecode(pushWorkerVapidPublicKey),
      ),
    });
    final endpoint = subscription.endpoint;
    if (endpoint == null || endpoint.isEmpty) return;
    final p256dh = subscription.getKey('p256dh');
    final auth = subscription.getKey('auth');
    if (p256dh == null || auth == null) return;
    final now = DateTime.now().toIso8601String();
    await FirebaseBackend.firestore.collection('pushSubs').doc(userId).set(
      {
        'endpoint': endpoint,
        'keys': {
          'p256dh': pushBase64UrlEncode(p256dh.asUint8List()),
          'auth': pushBase64UrlEncode(auth.asUint8List()),
        },
        'createdAt': now,
        'updatedAt': now,
      },
      SetOptions(merge: true),
    );
  } catch (_) {
    // الاشتراك تحسين مش أساسي — أي فشل بيتسكت عليه.
    return;
  }
}

/// بيبعت إشعار Web Push للمستلمين بعد رسالة ناجحة:
/// بيقرأ اشتراك كل مستلم من pushSubs (قراءة لمرة واحدة)،
/// وبيبعت الاشتراكات + العنوان + النص للـ Worker مع توكن ID
/// بتاع المُرسل. بيرجع بصمت لو الـ URL فاضي، أو مفيش
/// مستلمين، أو مفيش اشتراكات، أو مفيش توكن، أو حصل أي خطأ —
// الإرسال نفسه خلص خلاص فالإشعار عمره ما يكسره.
Future<void> notifyPushRecipients({
  required List<String> recipientIds,
  required String title,
  required String body,
}) async {
  if (pushWorkerUrl.isEmpty) return;
  final recipients = recipientIds.where((id) => id.isNotEmpty).toSet();
  if (recipients.isEmpty) return;
  try {
    final subscriptions = <Map<String, dynamic>>[];
    for (final id in recipients) {
      final snap = await FirebaseBackend.firestore
          .collection('pushSubs')
          .doc(id)
          .get();
      final data = snap.data();
      if (data == null) continue;
      final sub = pushSubscriptionForWorker(data);
      if (sub != null) subscriptions.add(sub);
    }
    if (subscriptions.isEmpty) return;
    final token =
        await FirebaseBackend.auth.currentUser?.getIdToken();
    if (token == null || token.isEmpty) return;
    await html.HttpRequest.request(
      pushWorkerUrl,
      method: 'POST',
      requestHeaders: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      sendData: jsonEncode(
        buildWorkerRequest(
          subscriptions: subscriptions,
          title: title,
          body: body,
        ),
      ),
    );
  } catch (_) {
    // الإشعار تحسين مش أساسي — أي فشل بيتسكت عليه.
    return;
  }
}
