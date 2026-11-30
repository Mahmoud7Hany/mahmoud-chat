// no_seeded_password_test.dart — إزالة كلمة سر المالك الافتراضية (1.5.3+39):
// - مفيش أي باسورد مزروع في demo_data (المالك + التجريبيين).
// - الدخول بباسورد فاضي مرفوض دايماً.
// - الدخول بأي باسورد على بذرة فريش بيفشل (مفيش باسورد افتراضي يطابق).
// - الدخول بكود دعوة بينشئ مستخدم بباسورد مولّد مش معروف.
// - الإنشاء التلقائي لحساب Auth من الباسورد المحلي اتشال من _authCheck
//   (مبيتختبرش هنا مباشرة — محتاج Firebase — لكن البذرة الفاضية
//   والدخول الفاشل فوق بيغطّوا سلوكه المرئي).
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _genPw() => '${DateTime.now().microsecondsSinceEpoch}';

void main() {
  group('إزالة كلمة السر الافتراضية', () {
    test('بذرة المالك والتجريبيين من غير أي باسورد مزروع', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(store.users.map((u) => u.password), everyElement(''));
      expect(store.localPasswords.values, everyElement(''));
    });

    test('الدخول بباسورد فاضي مرفوض حتى للمالك', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: ''), 'wrong');
    });

    test('الدخول بأي باسورد على بذرة فريش بيفشل', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: _genPw()), 'wrong');
      expect(
          await store.login(username: 'ahmed', password: _genPw()), 'wrong');
    });

    test('الدخول بكود دعوة: باسورد مولّد مش معروف', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.inviteCodes.insert(
        0,
        InviteCode(
          id: 'inv_t1',
          code: 'CHAT-TEST',
          createdBy: 'محمود',
          createdAt: DateTime.now(),
          maxUses: 5,
          features: {'sendImages': true},
        ),
      );
      expect(await store.joinViaInvite('CHAT-TEST', 'ضيف'), isTrue);
      final u = store.users.firstWhere((x) => x.joinedViaInvite);
      expect(u.password.isNotEmpty, isTrue);
      expect(u.password.startsWith('inv-'), isTrue);
    });
  });
}
