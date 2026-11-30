// اختبار تشخيصي: هل نموذج البلاغ بيفتح من قايمة الرسالة فعلاً؟
// (probe12 الحي: الكليك على «إبلاغ عن الرسالة» بيقفل الشيت من غير ما يفتح النموذج)
// بنضخ ChatScreen مباشرة (من غير HomeScreen اللي pumpAndSettle بيعلّق عليها).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/screens/chat_screen.dart';
import 'package:chat_app/widgets/message_bubble.dart';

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
  testWidgets('تقرير من قايمة الرسالة: النموذج بيفتح', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ChatStore(demoSeed: true);
    await store.load();
    expect(await _testLogin(store, 'ahmed'), 'ok');
    final conv = store.conversations.firstWhere((c) => c.isGlobal);
    await tester.pumpWidget(
      MaterialApp(home: ChatScreen(store: store, conversation: conv)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    // ضغطة مطوّلة على أول فقاعة رسالة (أي رسالة في العالمي مش رسالتي → فيها «إبلاغ عن الرسالة»)
    final bubble = find.byType(MessageBubble).first;
    await tester.ensureVisible(bubble);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.longPress(bubble);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('إبلاغ عن الرسالة'), findsOneWidget);
    // دوس «إبلاغ عن الرسالة»
    await tester.tap(find.text('إبلاغ عن الرسالة'));
    await tester.pump(const Duration(milliseconds: 500));
    // النموذج لازم يفتح
    expect(find.text('الإبلاغ عن الرسالة'), findsOneWidget,
        reason: 'نموذج البلاغ مفتحش بعد دوسة «إبلاغ عن الرسالة»');
    expect(find.text('إرسال البلاغ'), findsOneWidget);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
