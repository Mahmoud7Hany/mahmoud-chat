// message_bubble_test.dart — فقاعة الرسالة (1.5.3+41):
// جهة الفقاعة حسب الملكية بس (مش الدور): رسايلي شمال لأي دور،
// ورسايل غيري يمين (حتى رسايل المالك والأدمن). الرسالة القصيرة
// بتنكمش على محتواها (عرضها أقل من 0.75 من الشاشة)، والذهبي
// بتاع المالك محفوظ على الجهتين.
import 'package:chat_app/models/models.dart';
import 'package:chat_app/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ChatUser _owner() => ChatUser(
      id: 'me',
      name: 'محمود',
      username: 'mahmoud',
      role: UserRole.superAdmin,
    );

ChatUser _regular() => ChatUser(
      id: 'layla',
      name: 'ليلى',
      username: 'layla',
      role: UserRole.user,
    );

ChatMessage _msg(String senderId, String text) => ChatMessage(
      id: 'm1',
      senderId: senderId,
      text: text,
      time: DateTime(2026, 11, 30, 18, 0),
      status: MessageStatus.read,
    );

Future<void> _pump(WidgetTester tester, Widget bubble) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 800, child: bubble),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('جهة الفقاعة', () {
    testWidgets('رسايلي أنا (مالك) شمال', (tester) async {
      await _pump(
        tester,
        MessageBubble(
          message: _msg('me', 'أهلاً'),
          isMine: true,
          sender: _owner(),
          showSender: false,
        ),
      );
      expect(tester.widget<Align>(find.byType(Align)).alignment,
          Alignment.centerLeft);
    });

    testWidgets('رسايل المالك من غيري يمين', (tester) async {
      await _pump(
        tester,
        MessageBubble(
          message: _msg('me', 'أهلاً'),
          isMine: false,
          sender: _owner(),
          showSender: true,
        ),
      );
      expect(tester.widget<Align>(find.byType(Align)).alignment,
          Alignment.centerRight);
    });

    testWidgets('رسايلي أنا (مستخدم عادي) شمال', (tester) async {
      await _pump(
        tester,
        MessageBubble(
          message: _msg('layla', 'أهلاً'),
          isMine: true,
          sender: _regular(),
          showSender: false,
        ),
      );
      expect(tester.widget<Align>(find.byType(Align)).alignment,
          Alignment.centerLeft);
    });

    testWidgets('رسالة قصيرة بتنكمش على محتواها', (tester) async {
      await _pump(
        tester,
        MessageBubble(
          message: _msg('me', 'أهلاً'),
          isMine: true,
          sender: _owner(),
          showSender: false,
        ),
      );
      final bubbleBox = tester.getSize(
        find
            .descendant(
              of: find.byType(Align),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(bubbleBox.width, lessThan(800 * 0.75));
      expect(bubbleBox.width, lessThan(300));
      expect(bubbleBox.width, greaterThan(0));
    });

    testWidgets('فقاعة المالك ذهبية على الجهتين', (tester) async {
      for (final mine in [true, false]) {
        await _pump(
          tester,
          MessageBubble(
            message: _msg('me', 'أهلاً'),
            isMine: mine,
            sender: _owner(),
            showSender: true,
          ),
        );
        final container = tester.widget<Container>(
          find
              .descendant(
                of: find.byType(Align),
                matching: find.byType(Container),
              )
              .first,
        );
        final deco = container.decoration as BoxDecoration?;
        expect(deco, isNotNull);
        expect(deco!.gradient, isA<LinearGradient>());
      }
    });
  });
}
