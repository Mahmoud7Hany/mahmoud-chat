// username_lock_test.dart — قفل اسم المستخدم (1.5.3+40):
// - المستخدم نفسه مبيقدرش يغيّر اسمه؛ المالك بس من اللوحة.
// - الاسم القديم بيتحفظ (محجوز) والدخول بالاسم الجديد شغال.
// - مرآة _canWrite بتمنع تغيير username/previousUsernames لغير المالك.
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/data/cloud_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _genPw() => '${DateTime.now().microsecondsSinceEpoch}';

Future<String> _testLogin(ChatStore store, String username) async {
  final pw = _genPw();
  final u = store.users.firstWhere((e) => e.username == username);
  u.password = pw;
  store.localPasswords[u.id] = pw;
  return store.login(username: username, password: pw);
}

void _setWriter({required String? userId, required bool superAdmin}) {
  CloudSync.writerUserId = userId;
  CloudSync.writerIsStaff = superAdmin;
  CloudSync.writerIsAdmin = superAdmin;
  CloudSync.writerIsSuperAdmin = superAdmin;
  CloudSync.writerRole = superAdmin ? 'superAdmin' : 'user';
  CloudSync.writerFeatures = {};
  CloudSync.writerModPerms = {};
}

void main() {
  group('قفل اسم المستخدم', () {
    Future<ChatStore> ownerStore() async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await _testLogin(store, 'mahmoud'), 'ok');
      return store;
    }

    test('المالك بيغيّر اسم مستخدم والقديم بيتسجل محجوز', () async {
      final store = await ownerStore();
      expect(await store.adminChangeUsername('ahmed', 'ahmed2'), isNull);
      final ahmed = store.users.firstWhere((u) => u.id == 'ahmed');
      expect(ahmed.username, 'ahmed2');
      expect(ahmed.previousUsernames, contains('ahmed'));
      // الاسم القديم محجوز (محدش يسجله) والجديد محجوز برضه.
      expect(store.usernameTaken('ahmed'), isTrue);
      expect(store.usernameTaken('ahmed2'), isTrue);
      // الدخول بالاسم الجديد شغال (الباسورد متغيرش).
      expect(await _testLogin(store, 'ahmed2'), 'ok');
    });

    test('مستخدم عادي مبيقدرش يغيّر اسم حد', () async {
      final store = await ownerStore();
      expect(await _testLogin(store, 'ahmed'), 'ok');
      expect(
        await store.adminChangeUsername('sara', 'sara2'),
        'السوبر أدمن بس اللي يقدر يغيّر اسم مستخدم',
      );
      expect(
        store.users.firstWhere((u) => u.id == 'sara').username,
        'sara',
      );
    });

    test('اسم محجوز أو قصير مرفوض، واسترجاع الاسم القديم مسموح', () async {
      final store = await ownerStore();
      expect(await store.adminChangeUsername('ahmed', 'ahmed2'), isNull);
      // 'sara' محجوزة (اسم حالي)، و'ahmed' محجوزة (اسم قديم).
      expect(
        await store.adminChangeUsername('omar', 'sara'),
        contains('مستخدم قبل كده'),
      );
      expect(
        await store.adminChangeUsername('omar', 'ahmed'),
        contains('مستخدم قبل كده'),
      );
      expect(
        await store.adminChangeUsername('omar', 'ab'),
        contains('3 حروف'),
      );
      // استرجاع الاسم القديم لنفس المستخدم مسموح.
      expect(await store.adminChangeUsername('ahmed', 'ahmed'), isNull);
      expect(
        store.users.firstWhere((u) => u.id == 'ahmed').username,
        'ahmed',
      );
    });

    test('التسجيل مبياخدش اسم قديم محجوز', () async {
      final store = await ownerStore();
      expect(await store.adminChangeUsername('ahmed', 'ahmed2'), isNull);
      final pw = _genPw();
      expect(
        await store.register(
          name: 'واحد جديد',
          username: 'ahmed',
          password: pw,
          confirmPassword: pw,
        ),
        contains('مستخدم قبل كده'),
      );
    });

    test('مرآة _canWrite: تغيير username لغير المالك مرفوض', () {
      // مستخدم عادي بيغيّر اسمه في users → مرفوض.
      _setWriter(userId: 'ahmed', superAdmin: false);
      expect(
        CloudSync.canWriteForTest(
          key: 'users',
          id: 'ahmed',
          isDelete: false,
          isNew: false,
          oldEntity: {'username': 'ahmed', 'name': 'أحمد'},
          newEntity: {'username': 'ahmed2', 'name': 'أحمد'},
        ),
        isFalse,
      );
      // نفس المستخدم بيغيّر اسمه المعروض بس → مسموح.
      expect(
        CloudSync.canWriteForTest(
          key: 'users',
          id: 'ahmed',
          isDelete: false,
          isNew: false,
          oldEntity: {'username': 'ahmed', 'name': 'أحمد'},
          newEntity: {'username': 'ahmed', 'name': 'أحمد محمد'},
        ),
        isTrue,
      );
      // مستخدم عادي بيغيّر previousUsernames → مرفوض.
      expect(
        CloudSync.canWriteForTest(
          key: 'users',
          id: 'ahmed',
          isDelete: false,
          isNew: false,
          oldEntity: {'username': 'ahmed', 'previousUsernames': []},
          newEntity: {'username': 'ahmed', 'previousUsernames': ['x']},
        ),
        isFalse,
      );
      // مستخدم عادي بيغيّر اسمه في publicProfiles → مرفوض.
      expect(
        CloudSync.canWriteForTest(
          key: 'publicProfiles',
          id: 'ahmed',
          isDelete: false,
          isNew: false,
          oldEntity: {'username': 'ahmed', 'name': 'أحمد'},
          newEntity: {'username': 'ahmed2', 'name': 'أحمد'},
        ),
        isFalse,
      );
      // نفس المستخدم بيغيّر اسمه المعروض في البروفايل → مسموح.
      expect(
        CloudSync.canWriteForTest(
          key: 'publicProfiles',
          id: 'ahmed',
          isDelete: false,
          isNew: false,
          oldEntity: {'username': 'ahmed', 'name': 'أحمد'},
          newEntity: {'username': 'ahmed', 'name': 'أحمد محمد'},
        ),
        isTrue,
      );
      // المالك بيغيّر اسم مستخدم (users + بروفايل) → مسموح.
      _setWriter(userId: 'me', superAdmin: true);
      expect(
        CloudSync.canWriteForTest(
          key: 'users',
          id: 'ahmed',
          isDelete: false,
          isNew: false,
          oldEntity: {'username': 'ahmed'},
          newEntity: {'username': 'ahmed2'},
        ),
        isTrue,
      );
      expect(
        CloudSync.canWriteForTest(
          key: 'publicProfiles',
          id: 'ahmed',
          isDelete: false,
          isNew: false,
          oldEntity: {'username': 'ahmed'},
          newEntity: {'username': 'ahmed2'},
        ),
        isTrue,
      );
      // إنشاء مستخدم جديد باسمه (التسجيل) لسه مسموح.
      _setWriter(userId: 'u_new', superAdmin: false);
      expect(
        CloudSync.canWriteForTest(
          key: 'users',
          id: 'u_new',
          isDelete: false,
          isNew: true,
          oldEntity: null,
          newEntity: {'id': 'u_new', 'username': 'newone', 'name': 'جديد'},
        ),
        isTrue,
      );
    });
  });
}
