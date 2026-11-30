// push_service_test.dart — اختبارات إشعارات Web Push (v1.5.3+48).
// بتغطي الأدوات الخالصة (نص الإشعار + base64url + جسم طلب الـ Worker
// + تحويل الاشتراك) وسلوك الـ stub (no-op من غير ما يرمي).
// تنفيذ الويب نفسه (PushManager + Firestore + POST) مبيتختبرش
// هنا — محتاج متصفح وسيرفر حقيقي.

import 'package:chat_app/services/push_payload.dart';
import 'package:chat_app/services/push_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('pushBodyForMessage', () {
    test('النص العادي بيرجع زي ما هو', () {
      expect(
        pushBodyForMessage(text: 'أهلاً بيك', isImage: false, isVoice: false),
        'أهلاً بيك',
      );
    });

    test('النص الطويل بيتقصّر لـ 100 حرف + …', () {
      final long = 'x' * 150;
      final body = pushBodyForMessage(text: long, isImage: false, isVoice: false);
      expect(body.length, pushBodyMaxLength + 1);
      expect(body.endsWith('…'), isTrue);
    });

    test('الصورة والصوت ليهم نص ثابت', () {
      expect(
        pushBodyForMessage(text: 'ignored', isImage: true, isVoice: false),
        '📷 صورة',
      );
      expect(
        pushBodyForMessage(text: 'ignored', isImage: false, isVoice: true),
        '🎤 رسالة صوتية',
      );
    });

    test('النص الفاضي بيرجع «رسالة جديدة»', () {
      expect(
        pushBodyForMessage(text: '   ', isImage: false, isVoice: false),
        'رسالة جديدة 💬',
      );
    });
  });

  group('base64url', () {
    test('تشفير وفك من غير padding — ذهاب وعودة', () {
      final bytes = [0, 1, 2, 250, 251, 252, 255];
      final encoded = pushBase64UrlEncode(bytes);
      expect(encoded.contains('='), isFalse);
      expect(pushBase64UrlDecode(encoded), bytes);
    });

    test('الفك بيقبل المفتاح بـ padding ومن غيره', () {
      // 'Hello' بالـ base64url: 'SGVsbG8' (من غير padding).
      expect(pushBase64UrlDecode('SGVsbG8'), [72, 101, 108, 108, 111]);
      expect(pushBase64UrlDecode('SGVsbG8='), [72, 101, 108, 108, 111]);
    });
  });

  group('buildWorkerRequest', () {
    test('بيبني الجسم بالاشتراكات والعنوان والنص', () {
      final req = buildWorkerRequest(
        subscriptions: [
          {
            'endpoint': 'https://example.com/push/abc',
            'keys': {'p256dh': 'AAA', 'auth': 'BBB'},
          },
        ],
        title: 'محمود',
        body: 'أهلاً',
      );
      expect(req['title'], 'محمود');
      expect(req['body'], 'أهلاً');
      expect((req['subscriptions'] as List).length, 1);
    });
  });

  group('pushSubscriptionForWorker', () {
    test('الاشتراك الكامل بيتحوّل لشكل web-push', () {
      final sub = pushSubscriptionForWorker({
        'endpoint': 'https://example.com/push/abc',
        'keys': {'p256dh': 'AAA', 'auth': 'BBB'},
        'updatedAt': '2026-11-30T00:00:00.000',
      });
      expect(sub, isNotNull);
      expect(sub!['endpoint'], 'https://example.com/push/abc');
      expect(sub['keys'], {'p256dh': 'AAA', 'auth': 'BBB'});
    });

    test('الناقص بيرجع null (endpoint فاضي / مفاتيح ناقصة)', () {
      expect(pushSubscriptionForWorker({'keys': {'p256dh': 'A', 'auth': 'B'}}), isNull);
      expect(
        pushSubscriptionForWorker({
          'endpoint': 'https://example.com/push/abc',
          'keys': {'p256dh': 'A'},
        }),
        isNull,
      );
      expect(pushSubscriptionForWorker({}), isNull);
    });
  });

  group('stub (من غير ويب)', () {
    test('ensurePushSubscription و notifyPushRecipients بيعملوا no-op من غير ما يرموا', () async {
      await ensurePushSubscription('u_test');
      await notifyPushRecipients(
        recipientIds: ['u_a', 'u_b'],
        title: 'محمود',
        body: 'أهلاً',
      );
    });
  });
}
