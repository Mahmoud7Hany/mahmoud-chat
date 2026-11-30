// password_fixes_144_test.dart — إصلاحات الدخول وتغيير الباسورد (1.5.3+44):
// - changeAccountPassword بترجع كود مميز لكل فشل (مش true/false):
//   'wrong-current' | 'same' | 'too-short' | 'empty' | 'ok'.
// - الدخول بباسورد غلط بيرجع 'wrong' (مش 'network').
// - أقل طول للباسورد 4 أوفلاين (6 لما السحابة شغالة — Firebase).
// ملحوظة: مسارات الشبكة ('network' / 'too-many' / 'recent-login')
// بتحتاج Firebase حقيقي فمش بتتغطى هنا — التحقق منها حي.
import 'package:chat_app/data/chat_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _genPw() => DateTime.now().microsecondsSinceEpoch.toString();

String _setTestPw(ChatStore store, String username) {
  final pw = _genPw();
  final u = store.users.firstWhere((x) => x.username == username);
  u.password = pw;
  store.localPasswords[u.id] = pw;
  return pw;
}

void main() {
  group('تغيير كلمة السر: كود مميز لكل فشل', () {
    test('الحالية غلط والجديدة = الحالية والقصيرة والفاضية', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      final pw = _setTestPw(store, 'ahmed');
      expect(await store.login(username: 'ahmed', password: pw), 'ok');
      final newPw = _genPw();
      expect(await store.changeAccountPassword('غلط', newPw),
          'wrong-current');
      expect(await store.changeAccountPassword(pw, pw), 'same');
      expect(await store.changeAccountPassword(pw, 'ab'), 'too-short');
      expect(await store.changeAccountPassword('', newPw), 'empty');
      expect(await store.changeAccountPassword(pw, ''), 'empty');
      // الناجحة بس بتغيّر الباسورد — والفاشلة مبتغيّرش حاجة.
      expect(store.me.password, pw);
      expect(await store.changeAccountPassword(pw, newPw), 'ok');
      expect(store.me.password, newPw);
      expect(store.localPasswords['ahmed'], newPw);
    });

    test('أقل طول 4 أوفلاين (6 مع السحابة)', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      final pw = _setTestPw(store, 'ahmed');
      expect(await store.login(username: 'ahmed', password: pw), 'ok');
      // أوفلاين: الحد 4 — 'abcd' (4) مقبولة، 'abc' (3) مرفوضة.
      expect(await store.changeAccountPassword(pw, 'abc'), 'too-short');
      expect(await store.changeAccountPassword(pw, 'abcd'), 'ok');
      expect(ChatStore.minPasswordLength, 4);
    });
  });

  group('الدخول: الباسورد الغلط بيرجع wrong', () {
    test('دخول بباسورد غلط مش network', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      final pw = _setTestPw(store, 'ahmed');
      expect(await store.login(username: 'ahmed', password: 'غلط'),
          'wrong');
      expect(await store.login(username: 'ahmed', password: pw), 'ok');
    });
  });
}
