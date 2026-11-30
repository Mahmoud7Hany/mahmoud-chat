// dm_fix_test.dart — إصلاح المحادثة الخاصة (1.5.3+41):
// - sendChatRequest بيرجع 'ok'/'alreadySent' (الواجهة كانت
//   بتستنى 'sent' فبتطلع «حصلت مشكلة» رغم نجاح الطلب).
// - قبول الطلب بينشئ محادثة بعضوية الطرفين.
// - بوابة إنشاء محادثة جديدة بتسمح للعضو (المنشئ في memberIds).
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
  group('إصلاح المحادثة الخاصة', () {
    Future<ChatStore> ownerStore() async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await _testLogin(store, 'mahmoud'), 'ok');
      return store;
    }

    test('sendChatRequest بيرجع ok ثم alreadySent', () async {
      final store = await ownerStore();
      expect(await store.sendChatRequest('laila'), 'ok');
      expect(store.pendingRequestTo('laila'), isNotNull);
      expect(await store.sendChatRequest('laila'), 'alreadySent');
    });

    test('قبول الطلب بينشئ محادثة بعضوية الطرفين', () async {
      final store = await ownerStore();
      expect(await store.sendChatRequest('laila'), 'ok');
      final req = store.pendingRequestTo('laila')!;
      // ليلى تقبل من حسابها.
      expect(await _testLogin(store, 'laila'), 'ok');
      expect(await store.respondChatRequest(req.id, accept: true), isTrue);
      final dm = store.dmWith('me');
      expect(dm, isNotNull);
      expect(dm!.memberIds, containsAll(['me', 'laila']));
      expect(dm.isGroup, isFalse);
      expect(dm.isGlobal, isFalse);
      // محمود يبعت تاني لنفس الشخص → 'exists' (في محادثة).
      expect(await _testLogin(store, 'mahmoud'), 'ok');
      expect(await store.sendChatRequest('laila'), 'exists');
    });

    test('بوابة إنشاء محادثة: العضو المنشئ مسموح، غير العضو مرفوض',
        () {
      // لayla (مستخدمة عادية) بتنشئ محادثة وهي فيها → مسموح.
      _setWriter(userId: 'layla', superAdmin: false);
      expect(
        CloudSync.canWriteForTest(
          key: 'conversations',
          id: 'c_dm_layla_nour',
          isDelete: false,
          isNew: true,
          oldEntity: null,
          newEntity: {
            'id': 'c_dm_layla_nour',
            'memberIds': ['layla', 'nour'],
            'isGlobal': false,
            'isArchived': false,
          },
        ),
        isTrue,
      );
      // نفس المحادثة من غير ما تكون المنشئة فيها → مرفوض.
      expect(
        CloudSync.canWriteForTest(
          key: 'conversations',
          id: 'c_dm_layla_nour',
          isDelete: false,
          isNew: true,
          oldEntity: null,
          newEntity: {
            'id': 'c_dm_layla_nour',
            'memberIds': ['nour', 'laila'],
            'isGlobal': false,
            'isArchived': false,
          },
        ),
        isFalse,
      );
      // شات عالمي جديد من مستخدم عادي → مرفوض.
      expect(
        CloudSync.canWriteForTest(
          key: 'conversations',
          id: 'c_global2',
          isDelete: false,
          isNew: true,
          oldEntity: null,
          newEntity: {
            'id': 'c_global2',
            'memberIds': ['layla'],
            'isGlobal': true,
            'isArchived': false,
          },
        ),
        isFalse,
      );
    });
  });
}
