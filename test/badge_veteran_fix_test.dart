import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('شارة «قديم العضوية» للحسابات الجديدة (عطل حي 1.5.2: mosta9)', () {
    test('تاريخ الانضمام الافتراضي 2026-01-01 معناه «مش معروف» مش «قديم»',
        () {
      final veteran = BadgeDef(
        id: 'b_veteran',
        name: 'قديم العضوية 🎖️',
        icon: '🎖️',
        colorValue: 0xFF7E57C2,
        shape: 'flame',
        conditionType: 'days',
        conditionValue: 30,
        nameStyle: 'normal',
        perks: {},
      );
      // الافتراضي (نسخة مبنية من البروفايل العام من غير مستند users)
      // حتى لو عدى عليه 300 يوم — مش مؤهل.
      expect(
        badgeEligible(
          badge: veteran,
          messageCount: 0,
          joinedAt: DateTime(2026, 1, 1),
          now: DateTime(2026, 11, 30),
        ),
        isFalse,
      );
      // تاريخ حقيقي من 40 يوم — مؤهل.
      expect(
        badgeEligible(
          badge: veteran,
          messageCount: 0,
          joinedAt: DateTime(2026, 10, 21),
          now: DateTime(2026, 11, 30),
        ),
        isTrue,
      );
      // تاريخ حقيقي من 10 أيام — مش مؤهل لسه.
      expect(
        badgeEligible(
          badge: veteran,
          messageCount: 0,
          joinedAt: DateTime(2026, 11, 20),
          now: DateTime(2026, 11, 30),
        ),
        isFalse,
      );
    });

    test('رقم العضوية التالي من أعلى رقم موجود مش من عدد المستخدمين', () {
      // mosta9 خد #1006 بتاع mosta3 لأن العدد المحلي كان ناقص.
      expect(
        nextMemberNumber(['#1001', '#1004', '#1005', '#1006', '#1007']),
        '#1008',
      );
      expect(nextMemberNumber([]), '#1001');
      expect(nextMemberNumber(['#1006', '#1006']), '#1007');
      expect(nextMemberNumber(['#1002']), '#1003');
    });

    testWidgets('checkAndAwardBadges مش بيمنح «قديم العضوية» لحساب جديد',
        (tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      // حساب جديد بتاريخ الانضمام الافتراضي (زي mosta9 في نسخة البروفايل).
      final fresh = ChatUser(
        id: 'u_fresh',
        name: 'Fresh Test',
        username: 'fresh',
        password: 'x',
        role: UserRole.user,
      );
      expect(fresh.joinedAt, DateTime(2026, 1, 1));
      store.users.add(fresh);
      // حساب قديم فعلاً (40 يوم) — لازم ياخدها.
      final old = ChatUser(
        id: 'u_old',
        name: 'Old Test',
        username: 'old',
        password: 'x',
        role: UserRole.user,
        joinedAt: DateTime.now().subtract(const Duration(days: 40)),
      );
      store.users.add(old);
      store.checkAndAwardBadges();
      expect(fresh.badgeIds.contains('b_veteran'), isFalse);
      expect(old.badgeIds.contains('b_veteran'), isTrue);
      // والبروفايل العام بقى فيه joinedAt الحقيقي (عشان النسخ
      // المبنية من البروفايل متاخدش الافتراضي تاني).
      expect(
        (fresh.toProfileJson()['joinedAt'] as String).startsWith('2026-01-01'),
        isTrue,
      );
      expect(
        (old.toProfileJson()['joinedAt'] as String).isNotEmpty,
        isTrue,
      );
    });
  });
}
