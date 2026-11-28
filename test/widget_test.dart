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
      expect(containsBlockedWord('دي رسالة فيها كلمة-سيئة', ['كلمة-سيئة']),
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
      final times =
          List.generate(12, (i) => now.subtract(Duration(seconds: i * 2)));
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
      final admin = _user('a1', 'محمود')..role = UserRole.superAdmin;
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
      final me = _user('u1', 'أحمد')..personalBlockedIds = ['u2'];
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
          ChatMessage(id: 'm1', senderId: 'u1', text: 'أهلاً', time: day),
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
      final byQuery =
          filterArchiveMessages(conversations: [conv], query: 'قديمة');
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

  group('المشرف المميز والإشعارات والإخفاء', () {
    test('المشرف بيظهر أول القائمة باسم وشكل مميز', () {
      final users = [
        _user('u1', 'عادي'),
        _user('s1', 'سارة')..role = UserRole.moderator,
        _user('a1', 'محمود')..role = UserRole.superAdmin,
      ];
      final viewer = _user('me', 'أنا');
      final visible = visibleUsersFor(users, viewer);
      expect(visible.first.role, UserRole.superAdmin);
      expect(visible[1].role, UserRole.moderator);
      expect(isStaffUser(users[1]), isTrue);
      expect(staffTagLabel(UserRole.moderator), contains('مشرف'));
    });

    test('الأدمن الرئيسي المخفي بيختفي عند العادي وبيظهر عند الطاقم', () {
      final hidden = _user('a1', 'محمود')
        ..role = UserRole.superAdmin
        ..isHiddenFromUsers = true;
      final normal = _user('u1', 'عادي');
      final mod = _user('s1', 'سارة')..role = UserRole.moderator;
      expect(
          visibleUsersFor([hidden, normal], normal), isNot(contains(hidden)));
      expect(visibleUsersFor([hidden, normal], mod), contains(hidden));
      expect(visibleUsersFor([hidden, normal], hidden), contains(hidden));
    });

    test('الأدمن الرئيسي بس يقدر يخفي نفسه، والمشرف ما يقدرش يحذف إشعارات',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      // جهاز جديد: مفيش جلسة تلقائية — لازم الدخول بحساب.
      expect(store.hasSession, isFalse);
      // الدخول بحساب الأدمن الرئيسي (محمود) في البيانات التجريبية.
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(store.me.role, UserRole.superAdmin);
      await store.setHideFromUsers(true);
      expect(store.me.isHiddenFromUsers, isTrue);
      await store.setHideFromUsers(false);
      expect(store.me.isHiddenFromUsers, isFalse);
      // المشرف ما يقدرش يحذف إشعارات ولا يخفي نفسه.
      store.currentUserId = 'sara';
      expect(store.me.role, UserRole.moderator);
      expect(await store.adminDeleteNotification('n_x'), isFalse);
      expect(await store.adminClearAllNotifications(), isFalse);
      await store.setHideFromUsers(true);
      expect(store.me.isHiddenFromUsers, isFalse);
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

  group('الدعم المقفول والإشعارات المستهدفة والإجبارية', () {
    test('رسالة واحدة في التذكرة لحد ما الدعم يرد', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      // أحمد ينشئ تذكرة برسالة واحدة.
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicket('مشكلة', 'التطبيق بيهنج');
      expect(ticket.userWaitsForStaffReply, isTrue);
      // محاولة تانية قبل رد الدعم بتترفض.
      expect(await store.replyAsUser(ticket.id, 'رد تاني'), isFalse);
      expect(ticket.messages.length, 1);
      // المشرف يرد → الباب بيتفتح للمستخدم يرد مرة واحدة تانية.
      store.currentUserId = 'sara';
      expect(await store.replyToTicket(ticket.id, 'أهلاً بيك، جرب تقفل وتفتح'),
          isTrue);
      expect(ticket.userWaitsForStaffReply, isFalse);
      // إشعار تلقائي وصل لصاحب التذكرة (أحمد) بنص الرد.
      store.currentUserId = 'ahmed';
      final notif = store.notificationsForMe
          .firstWhere((n) => n.targetId == ticket.id && n.kind == 'ticket');
      expect(notif.title, contains('رد عليك'));
      expect(notif.body, contains('جرب تقفل وتفتح'));
      expect(await store.replyAsUser(ticket.id, 'تمام، اتحلت'), isTrue);
      expect(ticket.userWaitsForStaffReply, isTrue);
    });

    test('تذكرة الـ AI المحوّلة مقفولة لحد ما الدعم يرد', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicketFromAi(
        title: 'مشكلة عامة',
        summary: 'ملخص المشكلة',
        transcript: [
          {'from': 'user', 'text': 'التطبيق بيهنج'},
          {'from': 'ai', 'text': 'هحوّل مشكلتك للأدمن'},
        ],
      );
      expect(ticket.status, TicketStatus.waitingAdmin);
      expect(ticket.userWaitsForStaffReply, isTrue);
      expect(await store.replyAsUser(ticket.id, 'لسه مستني'), isFalse);
    });

    test('إشعار لشخص واحد بس مش بيظهر لغيره، والإجباري بيطلع في نص الشاشة',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      // إشعار عادي لأحمد بس.
      expect(
          await store.sendNotification(
            title: 'تنبيه ليك',
            body: 'رسالة خاصة لأحمد',
            targetUserId: 'ahmed',
          ),
          isTrue);
      // إشعار إجباري للكل.
      expect(
          await store.sendNotification(
            title: 'تنبيه مهم',
            body: 'صيانة بعد ساعة',
            forced: true,
          ),
          isTrue);
      // محمود (المالك) بيشوف الإجباري بس، مش إشعار أحمد.
      expect(
          store.notificationsForMe.any((n) => n.title == 'تنبيه ليك'), isFalse);
      expect(store.pendingForcedNotification?.title, 'تنبيه مهم');
      // أحمد بيشوف الاتنين.
      store.currentUserId = 'ahmed';
      expect(
          store.notificationsForMe.any((n) => n.title == 'تنبيه ليك'), isTrue);
      expect(store.pendingForcedNotification?.title, 'تنبيه مهم');
      await store
          .dismissForcedNotification(store.pendingForcedNotification!.id);
      expect(store.pendingForcedNotification, isNull);
      // المستخدم العادي مايقدرش يبعت إشعارات.
      expect(await store.sendNotification(title: 'x', body: 'y'), isFalse);
    });
  });
}
