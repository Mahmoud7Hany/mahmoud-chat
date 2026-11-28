// اختبارات حقيقية لمنطق الشات (بدون واجهة):
// - الكلمات المحظورة والسبام والصلاحيات والحظر والأرشيف والمستويات.
// - قاعدة الـ AI الصارمة: أي طلب فك حظر/شارة/ميزة/دور لازم يتحوّل للأدمن.
// - التحديث الفوري: المخزن يعمل notifyListeners عند تغيير إعداد.
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/data/support_ai.dart';
import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChatUser _user(String id, String name) => ChatUser(
      id: id,
      name: name,
      username: name,
      password: '1234',
    );

void main() {
  group('الكلمات المحظورة', () {
    test('رسالة فيها كلمة محظورة بتتمنع', () {
      expect(
          containsBlockedWord('دي رسالة فيها كلمة-سيئة', ['كلمة-سيئة']),
          isTrue);
      expect(containsBlockedWord('رسالة نضيفة', ['كلمة-سيئة']), isFalse);
    });
  });

  group('السبام', () {
    test('رابط بيتمنع', () {
      expect(containsLink('شوف https://example.com'), isTrue);
      expect(containsLink('كلام عادي من غير روابط'), isFalse);
    });

    test('تكرار نفس الرسالة بيتمنع', () {
      expect(isDuplicateMessage('نفس الرسالة', 'نفس الرسالة'), isTrue);
      expect(isDuplicateMessage('رسالة مختلفة', 'رسالة قديمة'), isFalse);
      expect(isDuplicateMessage('أي رسالة', null), isFalse);
    });

    test('حد الرسائل في الدقيقة', () {
      final now = DateTime.now();
      final times = List.generate(
          12, (i) => now.subtract(Duration(seconds: i * 2)));
      expect(countRecentMessages(times, 60, now), 12);
      expect(countRecentMessages(times, 5, now), greaterThanOrEqualTo(2));
    });
  });

  group('الصلاحيات والأدوار', () {
    test('السوبر أدمن بس يقدر يدير الأدوار', () {
      expect(canManageRoles(UserRole.superAdmin), isTrue);
      expect(canManageRoles(UserRole.admin), isFalse);
      expect(canManageRoles(UserRole.moderator), isFalse);
      expect(canManageRoles(UserRole.user), isFalse);
    });

    test('الأدمن محصّن (isAdminUser)', () {
      final admin = _user('a1', 'محمود')
        ..role = UserRole.superAdmin;
      expect(isAdminUser(admin), isTrue);
      expect(isAdminUser(_user('u1', 'أحمد')), isFalse);
    });
  });

  group('الحظر', () {
    test('حظر مؤقت منتهي بيتفك لوحده', () {
      final user = _user('u1', 'كريم')
        ..isBanned = true
        ..banUntil = DateTime.now().subtract(const Duration(hours: 1))
        ..banReason = 'تجربة';
      expect(isUserBanned(user), isFalse);
    });

    test('حظر دائم بيفضل', () {
      final user = _user('u1', 'كريم')
        ..isBanned = true
        ..banReason = 'دائم';
      expect(isUserBanned(user), isTrue);
    });

    test('حظر شخصي بين اتنين بيمنع المراسلة', () {
      final me = _user('u1', 'أحمد')
        ..personalBlockedIds = ['u2'];
      expect(isPersonallyBlocked(me, _user('u2', 'عمر')), isTrue);
      expect(isPersonallyBlocked(me, _user('u3', 'سارة')), isFalse);
    });
  });

  group('المستويات', () {
    test('مستوى حسب عدد الرسايل', () {
      expect(userLevel(0).tier, 'جديد');
      expect(userLevel(5).tier, 'برونزي');
      expect(userLevel(20).tier, 'فضي');
      expect(userLevel(50).tier, 'ذهبي');
      expect(userLevel(100).tier, 'ذهبي');
      expect(userLevel(100).label, 'أسطورة الشات');
    });
  });

  group('الأرشيف', () {
    test('فلترة حسب المستخدم والتاريخ', () {
      final day = DateTime(2026, 11, 27, 10);
      final conv = Conversation(
        id: 'c1',
        title: 'شات تجريبي',
        memberIds: ['u1', 'u2'],
        messages: [
          ChatMessage(
              id: 'm1',
              senderId: 'u1',
              text: 'أهلاً',
              time: day),
          ChatMessage(
              id: 'm2',
              senderId: 'u2',
              text: 'أهلاً بيك',
              time: day.add(const Duration(hours: 1))),
          ChatMessage(
              id: 'm3',
              senderId: 'u1',
              text: 'رسالة قديمة',
              time: DateTime(2026, 1, 1)),
        ],
      );
      final byUser =
          filterArchiveMessages(conversations: [conv], senderId: 'u1');
      expect(byUser.length, 2);
      final byDay = filterArchiveMessages(
        conversations: [conv],
        from: DateTime(2026, 11, 27),
        to: DateTime(2026, 11, 28),
      );
      expect(byDay.length, 2);
      final byQuery = filterArchiveMessages(
          conversations: [conv], query: 'قديمة');
      expect(byQuery.length, 1);
    });
  });

  group('قاعدة الـ AI الصارمة', () {
    test('طلبات القرارات الإدارية تتحوّل للأدمن', () {
      expect(SupportAi.adminOnlyRequestType('شيل الحظر لو سمحت'), 'unban');
      expect(SupportAi.adminOnlyRequestType('عايز شارة ذهبية'), 'badge');
      expect(SupportAi.adminOnlyRequestType('افتح لي ميزة الصور'), 'feature');
      expect(SupportAi.adminOnlyRequestType('خليني أدمن'), 'role');
      expect(SupportAi.adminOnlyRequestType('نسيت كلمة السر'), isNull);
    });

    test('اعتراض المحظور: الـ AI يحوّل للأدمن وما يوعدش', () {
      final reply = SupportAi.answer('اعترض على الحظر');
      expect(reply.escalate, isTrue);
      expect(reply.text.contains('الأدمن'), isTrue);
      expect(reply.text.contains('مش هوعدك'), isTrue);
    });

    test('سؤال شائع (نسيت كلمة السر) المساعد يحله', () {
      final reply = SupportAi.answer('نسيت كلمة السر');
      expect(reply.solved, isTrue);
      expect(reply.escalate, isFalse);
    });
  });

  group('التحديث الفوري في المخزن', () {
    test('تغيير إعداد يعمل notifyListeners فوراً', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      var notified = 0;
      store.addListener(() => notified++);
      await store.setDarkMode(true);
      expect(notified, greaterThan(0));
      expect(store.darkMode, isTrue);
    });
  });
}
