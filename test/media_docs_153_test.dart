// الوسائط في مستندات Firestore منفصلة (v1.5.3):
// - مستند الميديا (ChatMediaDoc): حدود الحجم، round-trip، رابط data:.
// - الرسالة بتشاور على المستند بـ mediaId، والرسايل القديمة
//   (mediaUrl بس) بتفضل شغالة.
// - الإرسال: المسار الأوفلاين/التجريبي بيرجع لـ base64 جوه
//   الرسالة، والصوت أطول من دقيقتين بيترفض.
// - الفقاعة: بتجيب مستند الميديا كسولاً وتعرضه، ولو مش
//   موجود بتظهر بديل واضح.
import 'dart:convert';
import 'dart:typed_data';

import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/models/models.dart';
import 'package:chat_app/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// PNG شفاف 1×1 (صالح للفك في الاختبارات).
const String _tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=';

/// باسورد مولّد وقت التشغيل للاختبارات — مفيش أي باسورد حرفي في الكود.
String _genPw() => '${DateTime.now().microsecondsSinceEpoch}';

/// دخول اختباري: يعيّن باسورد مولّد للمستخدم ثم يدخل بيه.
Future<String> _testLogin(ChatStore store, String username) async {
  final pw = _genPw();
  final u = store.users.firstWhere((e) => e.username == username);
  u.password = pw;
  store.localPasswords[u.id] = pw;
  return store.login(username: username, password: pw);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('مستند الميديا ChatMediaDoc', () {
    test('round-trip + رابط data: + البايتات', () {
      final raw = Uint8List.fromList(List<int>.generate(100, (i) => i % 256));
      final doc = ChatMediaDoc(
        id: 'm_1',
        convId: 'c_global',
        messageId: 'm_1',
        senderId: 'ahmed',
        kind: 'image',
        contentType: 'image/jpeg',
        data: base64Encode(raw),
        sizeBytes: raw.length,
      );
      expect(doc.dataUrl, startsWith('data:image/jpeg;base64,'));
      expect(doc.bytes, raw);
      final back = ChatMediaDoc.fromJson(doc.toJson());
      expect(back.id, 'm_1');
      expect(back.convId, 'c_global');
      expect(back.kind, 'image');
      expect(back.sizeBytes, 100);
      expect(back.bytes, raw);
    });

    test('حدود الحجم: 1MB مسموح، أكبر منه مرفوض', () {
      expect(ChatMediaDoc.fitsBytes(0), isFalse);
      expect(ChatMediaDoc.fitsBytes(1), isTrue);
      expect(ChatMediaDoc.fitsBytes(ChatMediaDoc.maxDocBytes), isTrue);
      expect(ChatMediaDoc.fitsBytes(ChatMediaDoc.maxDocBytes + 1), isFalse);
      // base64 بتاع 1MB كامل لازم يعدّي من حد الحروف.
      expect(base64Encode(Uint8List(ChatMediaDoc.maxDocBytes)).length,
          lessThanOrEqualTo(ChatMediaDoc.maxBase64Chars));
    });

    test('رسالة قديمة من غير mediaId: الحقل null و mediaUrl شغال', () {
      final msg = ChatMessage(
        id: 'm1',
        senderId: 'ahmed',
        text: 'صورة',
        time: DateTime(2026, 11, 29, 14, 0),
        type: MessageType.image,
        mediaUrl: 'data:image/jpeg;base64,AAAA',
      );
      final back = ChatMessage.fromJson(msg.toJson());
      expect(back.mediaUrl, 'data:image/jpeg;base64,AAAA');
      expect(back.mediaId, isNull);
      // رسالة جديدة بمستند ميديا: mediaId بيتحفظ ويرجع.
      final withDoc = ChatMessage(
        id: 'm2',
        senderId: 'ahmed',
        text: 'صورة',
        time: DateTime(2026, 11, 29, 14, 0),
        type: MessageType.image,
        mediaId: 'm2',
      );
      expect(ChatMessage.fromJson(withDoc.toJson()).mediaId, 'm2');
    });
  });

  group('إرسال الميديا (المسار الأوفلاين/التجريبي)', () {
    Future<ChatStore> loggedInStore(String username) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await _testLogin(store, username), 'ok');
      return store;
    }

    test('إرسال صورة: بيرجع لـ base64 جوه الرسالة و mediaId null', () async {
      final store = await loggedInStore('ahmed');
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      final result = await store.sendMessage(
        conversationId: global.id,
        text: 'صورة',
        type: MessageType.image,
        mediaBytes: Uint8List.fromList(List<int>.generate(100, (i) => i % 256)),
        mediaContentType: 'image/jpeg',
      );
      expect(result, SendResult.ok);
      final sent = global.messages.last;
      expect(sent.mediaUrl, startsWith('data:image/jpeg;base64,'));
      expect(sent.mediaId, isNull);
    });

    test('صوت 120 ثانية بيتقبل، و 121 ثانية بيترفض', () async {
      final store = await loggedInStore('mahmoud');
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      final before = global.messages.length;
      final ok = await store.sendMessage(
        conversationId: global.id,
        text: 'رسالة صوتية',
        type: MessageType.voice,
        mediaBytes: Uint8List.fromList(List<int>.generate(50, (i) => i % 256)),
        mediaContentType: 'audio/webm',
        mediaDurationSec: 120,
      );
      expect(ok, SendResult.ok);
      expect(global.messages.length, before + 1);
      final tooLong = await store.sendMessage(
        conversationId: global.id,
        text: 'رسالة صوتية',
        type: MessageType.voice,
        mediaBytes: Uint8List.fromList(List<int>.generate(50, (i) => i % 256)),
        mediaContentType: 'audio/webm',
        mediaDurationSec: 121,
      );
      expect(tooLong, SendResult.mediaTooBig);
      expect(global.messages.length, before + 1);
    });
  });

  group('فقاعة الميديا المنفصلة (جلب كسول)', () {
    ChatUser sender() => ChatUser(id: 'ahmed', name: 'أحمد', role: UserRole.user);

    testWidgets('صورة بمستند ميديا: بتتعرض بعد الجلب', (tester) async {
      final doc = ChatMediaDoc(
        id: 'm1',
        convId: 'c_global',
        messageId: 'm1',
        senderId: 'ahmed',
        kind: 'image',
        contentType: 'image/png',
        data: _tinyPngBase64,
        sizeBytes: 70,
      );
      final msg = ChatMessage(
        id: 'm1',
        senderId: 'ahmed',
        text: 'صورة',
        time: DateTime(2026, 11, 30, 4, 0),
        type: MessageType.image,
        mediaId: 'm1',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              message: msg,
              isMine: false,
              sender: sender(),
              showSender: true,
              convId: 'c_global',
              mediaLoader: (_, __) async => doc,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('مستند ميديا مش موجود: بديل واضح مش شاشة فاضية',
        (tester) async {
      final imgMsg = ChatMessage(
        id: 'm1',
        senderId: 'ahmed',
        text: 'صورة',
        time: DateTime(2026, 11, 30, 4, 0),
        type: MessageType.image,
        mediaId: 'm1',
      );
      final voiceMsg = ChatMessage(
        id: 'm2',
        senderId: 'ahmed',
        text: 'رسالة صوتية',
        time: DateTime(2026, 11, 30, 4, 0),
        type: MessageType.voice,
        mediaId: 'm2',
        mediaDurationSec: 12,
      );
      Future<ChatMediaDoc?> missing(String _, String __) async => null;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                MessageBubble(
                  message: imgMsg,
                  isMine: false,
                  sender: sender(),
                  showSender: true,
                  convId: 'c_global',
                  mediaLoader: missing,
                ),
                MessageBubble(
                  message: voiceMsg,
                  isMine: false,
                  sender: sender(),
                  showSender: true,
                  convId: 'c_global',
                  mediaLoader: missing,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.broken_image), findsOneWidget);
      expect(find.text('🎤 رسالة صوتية'), findsOneWidget);
    });

    testWidgets('صوت بمستند ميديا: زرار التشغيل بيظهر بالمدة',
        (tester) async {
      final doc = ChatMediaDoc(
        id: 'm2',
        convId: 'c_global',
        messageId: 'm2',
        senderId: 'ahmed',
        kind: 'audio',
        contentType: 'audio/webm',
        data: base64Encode(Uint8List.fromList([1, 2, 3])),
        sizeBytes: 3,
        durationSec: 12,
      );
      final msg = ChatMessage(
        id: 'm2',
        senderId: 'ahmed',
        text: 'رسالة صوتية',
        time: DateTime(2026, 11, 30, 4, 0),
        type: MessageType.voice,
        mediaId: 'm2',
        mediaDurationSec: 12,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              message: msg,
              isMine: false,
              sender: sender(),
              showSender: true,
              convId: 'c_global',
              mediaLoader: (_, __) async => doc,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('0:12'), findsOneWidget);
    });
  });
}
