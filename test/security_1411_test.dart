// اختبارات إصلاح 1.4.11 — عطل #4 (تبديل صلاحية مودريتور
// كان بيرجع بعد الـ reload):
// السبب: أساس الـ diff (_lastCloudJson) كان بيفضل فاضي لما
// التطبيق يفتح من غير جلسة والمستخدم يدخل بعدين — فأي رفع
// بعد الدخول بيفتكر كل مستند userAccess «جديد» و_canWrite
// بيرفض تحديث سجل حد تاني بصمت. الإصلاح: تثبيت الأساس من
// لقطة السحابة في _onRemoteChange، ولو لسه فاضي وقت الرفع
// يجيّبه الأول في _pushToCloud.
// الاختبار الحي الحاسم هو probe68 (تبديل + قراءة المستند
// من السحابة)؛ هنا ضمانات وحدة لنصفي العقد: التعديل المحلي
// بيوصل للـ JSON السحابي، والدمج الثلاثي بيحافظ عليه.
import 'package:chat_app/core/constants.dart';
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('منح صلاحية مودريتور (عطل #4)', () {
    test('المالك بيمنح replyTickets لمودريتور — التعديل بيثبت في الذاكرة',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = AppConstants.meId;
      // مودريتور للاختبار (البذرة التجريبية مفيهاش مودريتور).
      final mod = ChatUser(
        id: 'u_mod1',
        name: 'مودريتور اختبار',
        username: 'mod1',
        role: UserRole.moderator,
      );
      store.users.add(mod);
      final ok = await store.setModeratorPermission(
          'u_mod1', 'replyTickets', true);
      expect(ok, isTrue);
      expect(store.userById('u_mod1').modPermissions['replyTickets'],
          isTrue);
      // المنح التاني لنفس القيمة لا-أوب.
      final again =
          await store.setModeratorPermission('u_mod1', 'replyTickets', true);
      expect(again, isFalse);
      // السحب بيرجعها false.
      final revoked = await store.setModeratorPermission(
          'u_mod1', 'replyTickets', false);
      expect(revoked, isTrue);
      expect(store.userById('u_mod1').modPermissions['replyTickets'],
          isFalse);
    });

    test('مستخدم عادي مينفعش يمنح صلاحية مودريتور', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      final mod = ChatUser(
        id: 'u_mod1',
        name: 'مودريتور اختبار',
        username: 'mod1',
        role: UserRole.moderator,
      );
      store.users.add(mod);
      // أول مستخدم عادي في البذرة (مش المالك).
      final regular =
          store.users.firstWhere((u) => u.role == UserRole.user);
      store.currentUserId = regular.id;
      final ok = await store.setModeratorPermission(
          'u_mod1', 'replyTickets', true);
      expect(ok, isFalse);
      expect(store.userById('u_mod1').modPermissions['replyTickets'] ?? false,
          isFalse);
    });
  });

  group('الدمج الثلاثي بيحافظ على تعديل محلي في userAccess', () {
    test('تعديل محلي في modPermissions بيفضل بعد دمج نسخة سحابية قديمة',
        () {
      final base = [
        {'id': 'u2', 'modPermissions': <String, bool>{}},
      ];
      final local = [
        {
          'id': 'u2',
          'modPermissions': {'replyTickets': true}
        },
      ];
      final remote = [
        {'id': 'u2', 'modPermissions': <String, bool>{}},
      ];
      final merged = ChatStore.mergeEntityLists(base, local, remote);
      expect(merged.length, 1);
      expect(
          (merged.first as Map)['modPermissions'], {'replyTickets': true});
    });
  });
}
