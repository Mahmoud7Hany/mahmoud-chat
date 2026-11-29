// اختبارات إصلاحات 1.4.10 — الثغرات الأربع اللي لقاها المستخدم على 1.4.9:
// - hash كلمة مرور الجروب (مش نص صريح) + ترحيل القديم.
// - كود الدعوة معرّفه هو الكود نفسه (عشان القواعد تسمح بقراءة
//   مستند واحد بالـ id مش الـ list).
import 'package:chat_app/core/constants.dart';
import 'package:chat_app/core/password_hash.dart';
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('hash كلمة مرور الجروب', () {
    test('hash حتمي: 64 خانة hex، ونفس المدخلات = نفس الناتج', () {
      final h1 = hashGroupPassword('c1', 'group123');
      final h2 = hashGroupPassword('c1', 'group123');
      expect(h1, equals(h2));
      expect(h1.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(h1), isTrue);
    });

    test('كلمة مختلفة = hash مختلف، وجروب مختلف = hash مختلف', () {
      final base = hashGroupPassword('c1', 'group123');
      expect(hashGroupPassword('c1', 'group124'), isNot(base));
      expect(hashGroupPassword('c2', 'group123'), isNot(base));
    });

    test('isPasswordHash بيميز الـ hash عن النص الصريح', () {
      expect(isPasswordHash(hashGroupPassword('c1', 'group123')), isTrue);
      expect(isPasswordHash('group123'), isFalse);
      expect(isPasswordHash(null), isFalse);
      expect(isPasswordHash(''), isFalse);
    });
  });

  group('محادثة: حقل الباسورد', () {
    test('toJson بيكتب groupPasswordHash ومش بيكتب نص صريح', () {
      final conv = Conversation(
        id: 'c1',
        title: 'جروب',
        memberIds: const ['me'],
        isGroup: true,
        groupPasswordHash: hashGroupPassword('c1', 'group123'),
      );
      final json = conv.toJson();
      expect(json.containsKey('groupPassword'), isFalse);
      expect(isPasswordHash(json['groupPasswordHash'] as String?), isTrue);
    });

    test('fromJson بيقبل الـ hash الجديد والقديم (نص صريح — للترحيل)', () {
      final fresh = Conversation.fromJson({
        'id': 'c1',
        'title': 'جروب',
        'memberIds': ['me'],
        'groupPasswordHash': hashGroupPassword('c1', 'group123'),
      });
      expect(isPasswordHash(fresh.groupPasswordHash), isTrue);
      final legacy = Conversation.fromJson({
        'id': 'c1',
        'title': 'جروب',
        'memberIds': ['me'],
        'groupPassword': 'group123',
      });
      expect(legacy.groupPasswordHash, 'group123');
      expect(isPasswordHash(legacy.groupPasswordHash), isFalse);
    });
  });

  group('كود الدعوة', () {
    test('generateInviteCode: معرّف المستند هو الكود نفسه', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = AppConstants.meId;
      final invite = await store.generateInviteCode(maxUses: 5);
      expect(invite, isNotNull);
      expect(invite!.id, invite.code);
      expect(invite.code.startsWith('CHAT-'), isTrue);
    });
  });
}
