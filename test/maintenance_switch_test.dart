import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('وضع الصيانة سويتش حقيقي من الحالة (1.5.3+38)', () {
    Future<ChatStore> ownerStore(WidgetTester tester) async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      return store;
    }

    testWidgets('تفعيل الصيانة مش بيعمل أي رسالة إجبارية', (tester) async {
      final store = await ownerStore(tester);
      final before = store.forcedMessages.length;
      await store.setMaintenance(true, 'صيانة تجريبية');
      expect(store.maintenanceMode, isTrue);
      // مفيش مستند fm_maint_ جديد — ولا أي رسالة صيانة تلقائية.
      expect(
        store.forcedMessages
            .where((f) =>
                f.id.startsWith('fm_maint_') ||
                f.id.startsWith('fm_sched_'))
            .length,
        0,
      );
      expect(store.forcedMessages.length, before);
      await store.setMaintenance(false);
      expect(store.maintenanceMode, isFalse);
    });

    testWidgets('إطفاء الصيانة بيمسح رسايل الصيانة القديمة وبيسيب اليدوية',
        (tester) async {
      final store = await ownerStore(tester);
      store.forcedMessages.addAll([
        ForcedMessage(
          id: 'fm_maint_1795971850841',
          text: '⚠️ تنبيه: التطبيق هيدخل وضع الصيانة دلوقتي.\nصيانة قديمة',
          createdAt: DateTime(2026, 11, 29),
          createdBy: 'محمود',
        ),
        ForcedMessage(
          id: 'fm_sched_1796000000000',
          text: '⚠️ بدأت الصيانة المجدولة دلوقتي.\nصيانة مجدولة قديمة',
          createdAt: DateTime(2026, 11, 30),
          createdBy: 'النظام (صيانة مجدولة)',
        ),
        ForcedMessage(
          id: 'fm_1796000000001',
          text: 'رسالة مهمة من إدارة التطبيق — لازم تفضل',
          createdAt: DateTime(2026, 11, 30),
          createdBy: 'محمود',
        ),
      ]);
      await store.setMaintenance(true, 'صيانة تجريبية');
      // التفعيل نفسه بينضّف القديمة.
      expect(
        store.forcedMessages.any((f) => f.id.startsWith('fm_maint_')),
        isFalse,
      );
      expect(
        store.forcedMessages.any((f) => f.id.startsWith('fm_sched_')),
        isFalse,
      );
      expect(
        store.forcedMessages.any((f) => f.id == 'fm_1796000000001'),
        isTrue,
      );
      // وإطفاء الصيانة بينضّف أي باقي.
      store.forcedMessages.add(ForcedMessage(
        id: 'fm_maint_1796000000002',
        text: '⚠️ تنبيه: التطبيق هيدخل وضع الصيانة دلوقتي.',
        createdAt: DateTime(2026, 11, 30),
        createdBy: 'محمود',
      ));
      await store.setMaintenance(false);
      expect(store.maintenanceMode, isFalse);
      expect(
        store.forcedMessages
            .where((f) =>
                f.id.startsWith('fm_maint_') ||
                f.id.startsWith('fm_sched_'))
            .length,
        0,
      );
      expect(
        store.forcedMessages.any((f) => f.id == 'fm_1796000000001'),
        isTrue,
      );
    });
  });
}
