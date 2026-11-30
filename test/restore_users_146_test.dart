// restore_users_146_test.dart — استعادة قائمة المستخدمين (1.5.3+46):
// - اللوحة بتبني القايمة من كل المصادر (بروفايلات + سجلات وصول +
//   عضويات محادثات): الحسابات اللي بروفايلها مفقود بتظهر كسطر
//   «بروفايل مفقود» (محلي بس — مش في `users` عشان الـ push
//   مبيحاولش ينشئ مستندات لحد تاني).
// - المعرّفات التجريبية مستثناة (مش حسابات حقيقية).
// - restoreUsersList بيرجع تقرير بالأعداد والمعرّفات المفقودة.
import 'dart:convert';

import 'package:chat_app/core/constants.dart';
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _genPw() => DateTime.now().microsecondsSinceEpoch.toString();

Future<String> _testLogin(ChatStore store, String username) async {
  final pw = _genPw();
  final u = store.users.firstWhere((e) => e.username == username);
  u.password = pw;
  store.localPasswords[u.id] = pw;
  return store.login(username: username, password: pw);
}

void main() {
  test('اللوحة بتشوف الحسابات المفقودة بروفايلها من سجلات الوصول والعضويات',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = ChatStore(demoSeed: true);
    await store.load();
    expect(await _testLogin(store, 'mahmoud'), 'ok');
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(AppConstants.storageKey)!;
    final data = jsonDecode(raw) as Map<String, dynamic>;

    // البروفايلات: محمود بس (الخمسة اتمسحوا).
    data['publicProfiles'] = [
      {
        'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
        'memberNumber': '#1001', 'isOnline': true, 'bio': '',
        'isVerified': true, 'badgeIds': [], 'avatarColorValue': 0,
        'avatarFrame': '', 'whoCanSeePhoto': 'everyone',
        'whoCanSeeStatus': 'everyone', 'whoCanSeeLastSeen': 'everyone',
        'joinedAt': '2026-11-29T22:00:48.000Z',
      },
    ];
    // مستند users: محمود بس.
    data['users'] = [
      {
        'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
        'memberNumber': '#1001', 'blockedChatWithIds': [], 'points': 42,
        'authUid': 'uid-me',
      },
    ];
    // سجلات الوصول: محمود + مستخدمين حقيقيين + معرّف تجريبي.
    data['userAccess'] = [
      {'id': 'me', 'role': 'superAdmin', 'panelAccess': true},
      {'id': 'u_test1', 'role': 'moderator', 'panelAccess': false},
      {'id': 'u_test2', 'role': 'user'},
      {'id': 'ahmed', 'role': 'user'},
    ];
    // الشات العالمي: الستة الحقيقيين (u_test3 ملهوش سجل وصول)
    // + معرّف تجريبي.
    final convs = data['conversations'] as List;
    final global = convs.firstWhere(
        (c) => (c as Map)['id'] == 'c_global') as Map<String, dynamic>;
    global['memberIds'] = ['me', 'u_test1', 'u_test2', 'u_test3', 'ahmed'];
    await prefs.setString(AppConstants.storageKey, jsonEncode(data));

    final store2 = ChatStore(demoSeed: false);
    await store2.load();

    // الحقيقيين بس في users — المفقودين مش فيها (عشان الـ push).
    expect(store2.users.length, 1);
    expect(store2.users.first.id, 'me');
    // المفقودين: u_test1 + u_test2 (من سجلات الوصول) + u_test3
    // (من العضوية بس) — وahmed مستثنى (تجريبي).
    expect(store2.missingProfileUsers.length, 3);
    final missingIds =
        store2.missingProfileUsers.map((u) => u.id).toSet();
    expect(missingIds, {'u_test1', 'u_test2', 'u_test3'});
    expect(store2.missingProfileUsers.every((u) => u.isProfileMissing),
        isTrue);
    // الدور بيتاخد من سجل الوصول (المشرف بيفضل مشرف).
    expect(
        store2.missingProfileUsers
            .firstWhere((u) => u.id == 'u_test1')
            .role,
        UserRole.moderator);
    expect(
        store2.missingProfileUsers
            .firstWhere((u) => u.id == 'u_test3')
            .role,
        UserRole.user);
    // قايمة اللوحة والعدّاد بيضمّوا المفقودين.
    expect(store2.panelUsers.length, 4);
    expect(store2.totalUsers, 4);
    // التقرير: من غير حذف ولا كتابة.
    final report = await store2.restoreUsersList();
    expect(report['total'], 4);
    expect(report['withProfile'], 1);
    expect(report['missing'], 3);
    expect((report['missingIds'] as List).toSet(),
        {'u_test1', 'u_test2', 'u_test3'});
    // لسه محدش اتحذف ولا اتضاف لـ users.
    expect(store2.users.length, 1);
  });

  // (1.5.3+47) محادثات سابقة فاضية: المفقودين لازم يتبنوا من
  // المحادثات الجديدة اللي وصلت، مش من الكاش الفاضي اللي قبلها.
  test('محادثات سابقة فاضية — المفقودين بييجوا من المحادثات الجديدة',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = ChatStore(demoSeed: true);
    await store.load();
    expect(await _testLogin(store, 'mahmoud'), 'ok');
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(AppConstants.storageKey)!;

    Map<String, dynamic> buildCache(List<String> memberIds) {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      data['publicProfiles'] = [
        {
          'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
          'memberNumber': '#1001', 'isOnline': true, 'bio': '',
          'isVerified': true, 'badgeIds': [], 'avatarColorValue': 0,
          'avatarFrame': '', 'whoCanSeePhoto': 'everyone',
          'whoCanSeeStatus': 'everyone', 'whoCanSeeLastSeen': 'everyone',
          'joinedAt': '2026-11-29T22:00:48.000Z',
        },
      ];
      data['users'] = [
        {
          'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
          'memberNumber': '#1001', 'blockedChatWithIds': [], 'points': 42,
          'authUid': 'uid-me',
        },
      ];
      data['userAccess'] = [
        {'id': 'me', 'role': 'superAdmin', 'panelAccess': true},
        {'id': 'u_test1', 'role': 'user'},
      ];
      final convs = data['conversations'] as List;
      final global = convs.firstWhere(
          (c) => (c as Map)['id'] == 'c_global') as Map<String, dynamic>;
      global['memberIds'] = memberIds;
      return data;
    }

    // التحميل الأول: محادثات فاضية — u_test1 بس (من سجل الوصول).
    await prefs.setString(
        AppConstants.storageKey, jsonEncode(buildCache([])));
    final store2 = ChatStore(demoSeed: false);
    await store2.load();
    expect(store2.missingProfileUsers.map((u) => u.id).toSet(),
        {'u_test1'});
    // مهلة للحفظ المؤجل من load() (منح/سحب شارات) قبل ما نكتب
    // الكاش الجديد — وإلا الحفظ ده بيرجع الكاش القديم فوقه.
    await Future<void>.delayed(const Duration(milliseconds: 200));

    // التحميل التاني: المحادثات الجديدة وصلت (u_test2 من العضوية بس).
    await prefs.setString(AppConstants.storageKey,
        jsonEncode(buildCache(['me', 'u_test1', 'u_test2'])));
    final store3 = ChatStore(demoSeed: false);
    await store3.load();
    expect(store3.missingProfileUsers.map((u) => u.id).toSet(),
        {'u_test1', 'u_test2'});
  });

  // (1.5.3+47) محادثات سابقة قديمة (ناقصة عضو): العضو الجديد
  // اللي دخل في المحادثات الجديدة لازم يظهر كمفقود.
  test('محادثات سابقة قديمة — العضو الجديد بيظهر بعد وصول المحادثات الجديدة',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = ChatStore(demoSeed: true);
    await store.load();
    expect(await _testLogin(store, 'mahmoud'), 'ok');
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(AppConstants.storageKey)!;

    Map<String, dynamic> buildCache(List<String> memberIds) {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      data['publicProfiles'] = [
        {
          'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
          'memberNumber': '#1001', 'isOnline': true, 'bio': '',
          'isVerified': true, 'badgeIds': [], 'avatarColorValue': 0,
          'avatarFrame': '', 'whoCanSeePhoto': 'everyone',
          'whoCanSeeStatus': 'everyone', 'whoCanSeeLastSeen': 'everyone',
          'joinedAt': '2026-11-29T22:00:48.000Z',
        },
      ];
      data['users'] = [
        {
          'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
          'memberNumber': '#1001', 'blockedChatWithIds': [], 'points': 42,
          'authUid': 'uid-me',
        },
      ];
      data['userAccess'] = [
        {'id': 'me', 'role': 'superAdmin', 'panelAccess': true},
        {'id': 'u_test1', 'role': 'user'},
      ];
      final convs = data['conversations'] as List;
      final global = convs.firstWhere(
          (c) => (c as Map)['id'] == 'c_global') as Map<String, dynamic>;
      global['memberIds'] = memberIds;
      return data;
    }

    // التحميل الأول: محادثات قديمة (u_test1 بس).
    await prefs.setString(AppConstants.storageKey,
        jsonEncode(buildCache(['me', 'u_test1'])));
    final store2 = ChatStore(demoSeed: false);
    await store2.load();
    expect(store2.missingProfileUsers.map((u) => u.id).toSet(),
        {'u_test1'});
    // مهلة للحفظ المؤجل من load() (منح/سحب شارات) قبل ما نكتب
    // الكاش الجديد — وإلا الحفظ ده بيرجع الكاش القديم فوقه.
    await Future<void>.delayed(const Duration(milliseconds: 200));

    // التحميل التاني: u_test2 انضم للشات العالمي.
    await prefs.setString(AppConstants.storageKey,
        jsonEncode(buildCache(['me', 'u_test1', 'u_test2'])));
    final store3 = ChatStore(demoSeed: false);
    await store3.load();
    expect(store3.missingProfileUsers.map((u) => u.id).toSet(),
        {'u_test1', 'u_test2'});
    // والاستعادة المحلية بتأكد نفس النتيجة من غير كتابة.
    final report = await store3.restoreUsersList();
    expect((report['missingIds'] as List).toSet(),
        {'u_test1', 'u_test2'});
  });
}
