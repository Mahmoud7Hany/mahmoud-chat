// users_wipe_guard_test.dart — حارس مسح المستخدمين (1.5.3+43):
// - بيانات تجريبية من كاش قديم بتتشال من حالة الإنتاج
//   (مستخدمين + محادثاتهم + معرّفاتهم من memberIds).
// - حذف مستخدم إدارياً بيشيله محلياً (الحذف السحابي المباشر
//   بيتعمل لما يكون فيه اتصال — مش في الاختبار).
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('تنظيف البيانات التجريبية من الإنتاج', () {
    test('بيشيل المستخدمين والمحادثات التجريبية ومعرّفاتهم', () {
      final users = <ChatUser>[
        ChatUser(id: 'me', name: 'محمود', username: 'mahmoud'),
        ChatUser(id: 'sara', name: 'سارة', username: 'sara'),
        ChatUser(id: 'u_1795959656726', name: 'Mostafa', username: 'mosta1'),
      ];
      final convs = <Conversation>[
        Conversation(
          id: 'c_global',
          title: 'الشات العالمي',
          memberIds: ['me', 'u_1795959656726', 'sara', 'ahmed'],
          isGroup: true,
          isGlobal: true,
        ),
        Conversation(
          id: 'c_sara',
          title: 'سارة',
          memberIds: ['me', 'sara'],
        ),
        Conversation(
          id: 'd1',
          title: 'Mostafa',
          memberIds: ['me', 'u_1795959656726'],
        ),
      ];
      stripDemoState(users, convs);
      expect(users.map((u) => u.id), ['me', 'u_1795959656726']);
      expect(convs.map((c) => c.id), ['c_global', 'd1']);
      expect(convs.first.memberIds, ['me', 'u_1795959656726']);
    });

    test('مبيمسحش مستخدمين حقيقيين', () {
      final users = <ChatUser>[
        ChatUser(id: 'u_1795959853513', name: 'Nour', username: 'mosta2'),
      ];
      final convs = <Conversation>[
        Conversation(
          id: 'c_global',
          title: 'الشات العالمي',
          memberIds: ['me', 'u_1795959853513'],
          isGroup: true,
          isGlobal: true,
        ),
      ];
      stripDemoState(users, convs);
      expect(users.length, 1);
      expect(convs.first.memberIds, ['me', 'u_1795959853513']);
    });
  });

  group('حذف مستخدم إدارياً', () {
    test('بيشيله من القايمة ومن المحادثات', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'me';
      expect(store.users.any((u) => u.id == 'sara'), isTrue);
      await store.deleteUser('sara');
      expect(store.users.any((u) => u.id == 'sara'), isFalse);
      expect(
        store.conversations.any((c) => c.memberIds.contains('sara')),
        isFalse,
      );
    });
  });
}
