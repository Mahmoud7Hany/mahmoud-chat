// read_reduction_152_test.dart — اختبارات v1.5.2:
// تقليل قراءات Firestore + إصلاحات (تباين فقاعة المالك، جمع الأعضاء،
// مسح إشعارات testuser18/19).
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';
import 'package:chat_app/widgets/badge_chip.dart';
import 'package:chat_app/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  group('جمع الأعضاء بالعربي', () {
    test('membersCountLabel بصيغ سليمة', () {
      expect(membersCountLabel(1), 'عضو واحد');
      expect(membersCountLabel(2), 'عضوان');
      expect(membersCountLabel(3), '3 أعضاء');
      expect(membersCountLabel(10), '10 أعضاء');
      expect(membersCountLabel(11), '11 عضواً');
      expect(membersCountLabel(25), '25 عضواً');
    });
  });

  group('وسم الدور على فقاعة ذهبية', () {
    testWidgets('RoleTag onGold: نص ذهبي على شريحة بني غامق',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RoleTag(
                role: UserRole.superAdmin, small: true, onGold: true),
          ),
        ),
      );
      final tagText = tester.widget<Text>(
        find.text('👑 الأدمن الرئيسي'),
      );
      expect(tagText.style?.color, const Color(0xFFFFD54F));
      final darkChip = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == const Color(0xFF3E2723),
      );
      expect(darkChip, findsOneWidget);
    });

    testWidgets('RoleTag العادي: من غير onGold لون الدور نفسه',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: RoleTag(role: UserRole.superAdmin, small: true),
          ),
        ),
      );
      final tagText = tester.widget<Text>(
        find.text('👑 الأدمن الرئيسي'),
      );
      // في الفاتح لون المالك الذهبي الغامق (مش الفاتح اللي على الذهبي).
      expect(tagText.style?.color, const Color(0xFFB8860B));
    });
  });

  group('فقاعة المالك: الوقت والليبل مقروءين على الذهبي', () {
    testWidgets('الوقت أسود شفاف (مش رمادي) على فقاعة المالك',
        (tester) async {
      final owner = ChatUser(
        id: 'me',
        name: 'محمود',
        role: UserRole.superAdmin,
      );
      final msg = ChatMessage(
        id: 'm1',
        senderId: 'me',
        text: 'اختبار',
        time: DateTime(2026, 11, 30, 3, 5),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              message: msg,
              isMine: false,
              sender: owner,
              showSender: true,
            ),
          ),
        ),
      );
      // الوقت «03:05 ص» لازم يبقى أسود شفاف على الذهبي.
      final timeText = tester.widget<Text>(find.text('03:05 ص'));
      expect(timeText.style?.color, Colors.black54);
      // الليبل الذهبي الغامق مش باين على الذهبي — لازم يبقى
      // نص ذهبي فاتح على شريحة بني غامق.
      final tagText = tester.widget<Text>(
        find.text('👑 الأدمن الرئيسي'),
      );
      expect(tagText.style?.color, const Color(0xFFFFD54F));
    });
  });

  group('مسح إشعارات testuser18/19', () {
    testWidgets('purge بيمسح القديمة وبيسيب الباقي', (tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      // الدخول بحساب المالك (محمود) — المسح للطاقم بس.
      expect(await _testLogin(store, 'mahmoud'),
          'ok');
      expect(store.me.role, UserRole.superAdmin);
      store.notifications.add(AppNotification(
        id: 'n_old1',
        title: 'مستخدم جديد سجّل',
        body: 'testuser18@ انضم للتطبيق',
        time: DateTime.now(),
      ));
      store.notifications.add(AppNotification(
        id: 'n_old2',
        title: 'مستخدم جديد سجّل',
        body: 'testuser19@ انضم للتطبيق',
        time: DateTime.now(),
      ));
      store.notifications.add(AppNotification(
        id: 'n_keep',
        title: 'تذكرة جديدة',
        body: 'مشكلة في الدخول',
        time: DateTime.now(),
      ));
      await store.purgeStaleTestNotifications();
      expect(
          store.notifications.any((n) => n.id == 'n_old1'), isFalse);
      expect(
          store.notifications.any((n) => n.id == 'n_old2'), isFalse);
      expect(store.notifications.any((n) => n.id == 'n_keep'), isTrue);
    });

    testWidgets('purge بيمسح «زائر19» حتى من غير الـ handle',
        (tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await _testLogin(store, 'mahmoud'),
          'ok');
      // النص الحي الفعلي: «زائر19 (@testuser19) أنشأ حساب جديد» —
      // وهنا من غير الـ handle خالص عشان المطابقة متعتمدش عليه.
      store.notifications.add(AppNotification(
        id: 'n_zaer19',
        title: 'مستخدم جديد سجّل في التطبيق',
        body: 'زائر19 أنشأ حساب جديد',
        time: DateTime.now(),
      ));
      store.notifications.add(AppNotification(
        id: 'n_zaer18',
        title: 'مستخدم جديد سجّل في التطبيق',
        body: 'زائر18 أنشأ حساب جديد',
        time: DateTime.now(),
      ));
      // إشعار تسجيل حقيقي (mosta1) لازم يفضل — المسح للقديمة بس.
      store.notifications.add(AppNotification(
        id: 'n_mosta1',
        title: 'مستخدم جديد سجّل في التطبيق',
        body: 'Mostafa Test (@mosta1) أنشأ حساب جديد',
        time: DateTime.now(),
      ));
      await store.purgeStaleTestNotifications();
      expect(
          store.notifications.any((n) => n.id == 'n_zaer19'), isFalse);
      expect(
          store.notifications.any((n) => n.id == 'n_zaer18'), isFalse);
      expect(
          store.notifications.any((n) => n.id == 'n_mosta1'), isTrue);
    });
  });
}
