// اختبارات حقيقية لمنطق الشات (بدون واجهة):
// - الكلمات المحظورة والسبام والصلاحيات والحظر والأرشيف والمستويات.
// - قاعدة الـ AI الصارمة: أي طلب فك حظر/شارة/ميزة/دور لازم يتحوّل للأدمن.
// - التحديث الفوري: المخزن يعمل notifyListeners عند تغيير إعداد.
import 'package:chat_app/core/constants.dart';
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/data/support_ai.dart';
import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';
import 'package:chat_app/screens/admin_screen.dart';
import 'package:chat_app/screens/notifications_screen.dart';
import 'package:chat_app/widgets/badge_chip.dart';
import 'package:chat_app/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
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

  group('آخر نشاط في البروفايل', () {
    test('المستخدم الفاتح بيبان "متصل الآن" مش آخر وقت قديم', () {
      expect(
        lastActivityLabel(
          isOnline: true,
          lastSeenAt: DateTime.now().subtract(const Duration(hours: 3)),
        ),
        'متصل الآن 🟢',
      );
      expect(
        lastActivityLabel(
          isOnline: false,
          lastSeenAt: DateTime.now().subtract(const Duration(minutes: 5)),
        ),
        'من 5 دقيقة',
      );
      expect(
        lastActivityLabel(
          isOnline: false,
          lastSeenAt: DateTime.now().subtract(const Duration(seconds: 20)),
        ),
        'الآن',
      );
      expect(lastActivityLabel(isOnline: false), 'لسه مفيش نشاط');
      expect(
        lastActivityLabel(isOnline: false, hidden: true),
        'مخفي 🔒',
      );
    });

    test('الدخول بيسجّل آخر ظهور، والخروج بيطفي "متصل"', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(await store.login(username: 'ahmed', password: '1234'), 'ok');
      expect(store.me.isOnline, isTrue);
      expect(store.me.lastSeenAt, isNotNull);
      expect(DateTime.now().difference(store.me.lastSeenAt!).inSeconds,
          lessThan(10));
      // إرسال رسالة بيحدّث آخر ظهور.
      store.me.lastSeenAt = DateTime.now().subtract(const Duration(hours: 2));
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      await store.sendMessage(conversationId: global.id, text: 'أهلاً');
      expect(DateTime.now().difference(store.me.lastSeenAt!).inMinutes,
          lessThan(1));
      // الخروج: مش متصل، وآخر ظهوره = وقت الخروج.
      await store.logout();
      final ahmed = store.users.firstWhere((u) => u.id == 'ahmed');
      expect(ahmed.isOnline, isFalse);
      expect(ahmed.lastSeenAt, isNotNull);
      expect(
          DateTime.now().difference(ahmed.lastSeenAt!).inSeconds, lessThan(10));
    });
  });

  group('تنظيم لوحة الأدمن', () {
    test('أقسام الأدمن متقسمة 4 مجموعات بالترتيب الصح', () {
      const adminLabels = [
        'نظرة عامة',
        'المستخدمون',
        'المجموعات',
        'التذاكر',
        'البلاغات',
        'الإشعارات',
        'الأرشيف',
        'المزايا',
        'الشارات',
        'الدعوات',
        'المجدولة والصيانة',
        'الكلمات والسبام',
        'النشاط',
        'الإعدادات',
      ];
      final groups = adminDashboardGroups(adminLabels);
      expect(groups.length, 4);
      expect(groups[0].title, contains('الناس'));
      expect(
          groups[0].labels, ['المستخدمون', 'المجموعات', 'البلاغات', 'الأرشيف']);
      expect(groups[1].labels,
          ['التذاكر', 'الإشعارات', 'الدعوات', 'المجدولة والصيانة']);
      expect(groups[2].labels, ['المزايا', 'الشارات', 'الكلمات والسبام']);
      expect(groups[3].labels, ['نظرة عامة', 'النشاط', 'الإعدادات']);
    });

    test('المشرف بيشوف مجموعاته بس — من غير مجموعة التحكم', () {
      const modLabels = [
        'نظرة عامة',
        'التذاكر',
        'البلاغات',
        'الإشعارات',
        'الدعوات',
        'الأرشيف',
      ];
      final groups = adminDashboardGroups(modLabels);
      expect(groups.length, 3);
      expect(groups.any((g) => g.title.contains('التحكم')), isFalse);
      expect(groups[0].labels, ['البلاغات', 'الأرشيف']);
      expect(groups[1].labels, ['التذاكر', 'الإشعارات', 'الدعوات']);
      expect(groups[2].labels, ['نظرة عامة']);
    });
  });

  group('لوحة التحكم الفخمة (الدخلة)', () {
    Future<ChatStore> loggedInStore(String username, String password) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(await store.login(username: username, password: password), 'ok');
      return store;
    }

    testWidgets(
        'المالك بيشوف الهيدر الفخم + بطاقات الإحصائيات + الانتباه + النشاط',
        (tester) async {
      final store = await loggedInStore('mahmoud', 'admin123');
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('أهلاً يا محمود (أنت) 👋'), findsOneWidget);
      expect(find.text('👑 مالك التطبيق'), findsOneWidget);
      // "المستخدمون" بتظهر مرتين: بطاقة إحصائيات + صف القسم.
      expect(find.text('المستخدمون'), findsWidgets);
      expect(find.text('تذاكر مفتوحة'), findsOneWidget);
      expect(find.text('⚠️ محتاج انتباهك'), findsOneWidget);
      // البيانات التجريبية فيها تذكرة مفتوحة واحدة.
      expect(find.text('تذاكر دعم مفتوحة'), findsOneWidget);
      expect(find.text('⚡ إجراءات سريعة'), findsOneWidget);
      expect(find.text('🕒 آخر النشاط'), findsOneWidget);
      // نص النشاط جوه سطر طويل (اسم الفاعل + الإجراء + التفاصيل).
      expect(find.textContaining('إنشاء التطبيق'), findsOneWidget);
    });

    testWidgets('المشرف بيشوف لقبه ومجموعاته بس — من غير المستخدمون والشارات',
        (tester) async {
      final store = await loggedInStore('sara', '1234');
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('⭐ مشرف'), findsOneWidget);
      expect(find.text('المستخدمون'), findsNothing);
      expect(find.text('شارة جديدة 🏅'), findsNothing);
      expect(find.text('التذاكر'), findsWidgets);
    });
  });

  group('البلاغات: سبب + وصف + رد خاص للمُبلِّغ بس', () {
    test('بلاغ مشكلة عامة: إيصال للمُبلِّغ بس + تنبيه للطاقم بس', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      store.currentUserId = 'ahmed';
      await store.createReport(
        targetType: 'general',
        targetId: 'general',
        targetUserId: '',
        reason: 'مشكلة تقنية',
        description: 'التطبيق بيهنج لما أفتح مجموعة',
      );
      final report = store.reports.first;
      expect(report.targetType, 'general');
      expect(report.reason, 'مشكلة تقنية');
      expect(report.description, 'التطبيق بيهنج لما أفتح مجموعة');
      // إيصال الاستلام وصل لأحمد بس.
      expect(store.notificationsForMe.any((n) => n.title == 'تم استلام بلاغك'),
          isTrue);
      // محمود (المالك) مش شايف إيصال أحمد في إشعاراته الشخصية.
      store.currentUserId = AppConstants.meId;
      expect(store.notificationsForMe.any((n) => n.title == 'تم استلام بلاغك'),
          isFalse);
      // لكن البلاغ وصل للطاقم في إشعارات الإدارة.
      expect(
          store.staffNotificationsForMe
              .any((n) => n.title.contains('بلاغ جديد')),
          isTrue);
      // وأحمد مش شايف إشعارات الإدارة أصلاً.
      store.currentUserId = 'ahmed';
      expect(store.staffNotificationsForMe, isEmpty);
    });

    test('حل البلاغ: القرار والرد بيوصلوا للمُبلِّغ هو بس', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      store.currentUserId = 'ahmed';
      await store.createReport(
        targetType: 'general',
        targetId: 'general',
        targetUserId: '',
        reason: 'مشكلة تقنية',
        description: 'مشكلة في التطبيق',
      );
      final report = store.reports.first;
      store.currentUserId = AppConstants.meId;
      await store.resolveReport(
        report.id,
        decision: 'dismiss',
        adminReply: 'تمت المراجعة، شكراً لإبلاغك 🙏',
      );
      expect(report.status, 'resolved');
      expect(report.adminReply, 'تمت المراجعة، شكراً لإبلاغك 🙏');
      // أحمد وصله إشعار بالقرار والرد.
      store.currentUserId = 'ahmed';
      final notif = store.notificationsForMe
          .firstWhere((n) => n.title == '✅ تمت مراجعة بلاغك');
      expect(notif.body, contains('تمت مراجعة المشكلة'));
      expect(notif.body, contains('تمت المراجعة، شكراً لإبلاغك'));
      // باقي المستخدمين مش شايفين الإشعار ده.
      store.currentUserId = 'sara';
      expect(
          store.notificationsForMe.any((n) => n.title == '✅ تمت مراجعة بلاغك'),
          isFalse);
    });
  });

  group('تقسيم الإشعارات: إشعاراتي وإشعارات الإدارة', () {
    test('إشعار الطاقم بيظهر للمشرف والمالك بس، مش للمستخدم العادي', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(
          await store.sendNotification(
            title: 'تنبيه للطاقم',
            body: 'في بلاغ جديد محتاج مراجعة',
            category: 'staff',
          ),
          isTrue);
      // المالك شايفه في إشعارات الإدارة، مش في إشعاراته الشخصية.
      expect(
          store.staffNotificationsForMe.any((n) => n.title == 'تنبيه للطاقم'),
          isTrue);
      expect(store.notificationsForMe.any((n) => n.title == 'تنبيه للطاقم'),
          isFalse);
      // المشرفة (سارة) شايفاه في إشعارات الإدارة.
      store.currentUserId = 'sara';
      expect(
          store.staffNotificationsForMe.any((n) => n.title == 'تنبيه للطاقم'),
          isTrue);
      expect(store.unreadStaffNotifications, greaterThan(0));
      // أحمد مش شايفه خالص.
      store.currentUserId = 'ahmed';
      expect(store.staffNotificationsForMe, isEmpty);
      expect(store.notificationsForMe.any((n) => n.title == 'تنبيه للطاقم'),
          isFalse);
      // قراءة الكل في تبويب الطاقم بتعلّم إشعارات الإدارة بس.
      store.currentUserId = 'sara';
      await store.markAllStaffNotificationsRead();
      expect(store.unreadStaffNotifications, 0);
    });

    test('قفل الإشعارات عن الكل بيمنع الشخصي بس، مش إشعارات الإدارة', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setAdminNotificationsOff(true);
      // إشعار شخصي للكل مرفوض.
      expect(await store.sendNotification(title: 'عام', body: 'للكل'), isFalse);
      // إشعار طاقم بيوصل عادي (شغل الإدارة).
      expect(
          await store.sendNotification(
              title: 'للطاقم', body: 'شغل', category: 'staff'),
          isTrue);
      expect(store.staffNotificationsForMe.any((n) => n.title == 'للطاقم'),
          isTrue);
    });

    testWidgets('الضغط على تبويب إشعارات الإدارة بيبدّل القائمة فعلاً',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.sendNotification(
        title: 'تنبيه للطاقم',
        body: 'في بلاغ جديد محتاج مراجعة',
        category: 'staff',
      );
      await tester.pumpWidget(
          MaterialApp(home: NotificationsScreen(store: store)));
      await tester.pumpAndSettle();
      // الأول: تبويب إشعاراتي.
      expect(find.textContaining('الإشعارات • غير مقروء:'), findsOneWidget);
      // الضغط على تبويب الإدارة بيبدّل للقائمة التانية.
      await tester.tap(find.textContaining('إشعارات الإدارة 👑'));
      await tester.pumpAndSettle();
      expect(find.textContaining('إشعارات الإدارة • غير مقروء:'),
          findsOneWidget);
      expect(find.text('تنبيه للطاقم'), findsOneWidget);
      // التبويب بيفضل مبدّل حتى بعد تحديث جديد من المخزن.
      await store.sendNotification(
          title: 'عام', body: 'للكل', category: 'personal');
      await tester.pumpAndSettle();
      expect(find.textContaining('إشعارات الإدارة • غير مقروء:'),
          findsOneWidget);
    });
  });

  group('البث بيظهر مرة واحدة بس لكل مستخدم', () {
    test('قفل البث بيخفيه عني بس، مش عن باقي المستخدمين', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      store.currentUserId = 'ahmed';
      expect(store.broadcastsForMe, isNotEmpty);
      final id = store.broadcastsForMe.first.id;
      await store.dismissBroadcast(id);
      expect(store.broadcastsForMe.any((b) => b.id == id), isFalse);
      // سارة لسه شايفاه (القفل لكل مستخدم لوحده).
      store.currentUserId = 'sara';
      expect(store.broadcastsForMe.any((b) => b.id == id), isTrue);
    });
  });

  group('متجر الثيمات: تحكم الأدمن + طلب التفعيل', () {
    test('قفل المتجر بيمنع تغيير اللون، والطلب والموافقة بيفتحوه', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureCustomTheme, false);
      store.currentUserId = 'ahmed';
      expect(
          store.hasFeature(store.me, AppConstants.featureCustomTheme), isFalse);
      expect(await store.setUserThemeColor(0xFF1565C0), isFalse);
      // الأدمن يرجّع القفل العام ويقفله عن أحمد بس.
      store.currentUserId = AppConstants.meId;
      await store.setGlobalFeature(AppConstants.featureCustomTheme, true);
      await store.setUserFeature(
          'ahmed', AppConstants.featureCustomTheme, false);
      store.currentUserId = 'ahmed';
      expect(
          store.hasFeature(store.me, AppConstants.featureCustomTheme), isFalse);
      // طلب التفعيل: أول مرة ok، والتانية already.
      expect(await store.requestFeature(AppConstants.featureCustomTheme), 'ok');
      expect(await store.requestFeature(AppConstants.featureCustomTheme),
          'already');
      // الأدمن يوافق → المتجر بيتفتح لأحمد.
      store.currentUserId = AppConstants.meId;
      final req = store.featureRequests.first;
      await store.decideFeatureRequest(req.id, true);
      store.currentUserId = 'ahmed';
      expect(
          store.hasFeature(store.me, AppConstants.featureCustomTheme), isTrue);
      expect(await store.setUserThemeColor(0xFF1565C0), isTrue);
      expect(store.userThemeColorValue, 0xFF1565C0);
    });

    test('رفض طلب الميزة بيبعت إشعار رفض لصاحب الطلب بس', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureGroups, false);
      store.currentUserId = 'ahmed';
      expect(await store.requestFeature(AppConstants.featureGroups), 'ok');
      store.currentUserId = AppConstants.meId;
      await store.decideFeatureRequest(store.featureRequests.first.id, false);
      store.currentUserId = 'ahmed';
      expect(
          store.notificationsForMe.any((n) => n.title.contains('رفض')), isTrue);
      expect(store.hasFeature(store.me, AppConstants.featureGroups), isFalse);
    });
  });

  group('قفل المجموعات بكلمة مرور', () {
    test('مقفولة للي مش فاتحها، والأدمن بيدخل من غيرها', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      final group =
          store.conversations.firstWhere((c) => c.isGroup && !c.isGlobal);
      await store.setGroupPassword(group.id, '1234');
      // أحمد مقفولة عليه.
      store.currentUserId = 'ahmed';
      expect(store.isGroupLockedForMe(group), isTrue);
      expect(await store.unlockGroup(group.id, 'غلط'), isFalse);
      expect(store.isGroupLockedForMe(group), isTrue);
      expect(await store.unlockGroup(group.id, '1234'), isTrue);
      expect(store.isGroupLockedForMe(group), isFalse);
      // المالك بيدخل من غير كلمة مرور.
      store.currentUserId = AppConstants.meId;
      expect(store.isGroupLockedForMe(group), isFalse);
      // إزالة القفل.
      await store.setGroupPassword(group.id, '');
      store.currentUserId = 'ahmed';
      expect(store.isGroupLockedForMe(group), isFalse);
    });
  });

  group('إطارات صورة البروفايل الفخمة', () {
    test('ألوان وميداليات المستوى: ذهبي/فضي/برونزي، وجديد من غير إطار', () {
      expect(levelTierColors('ذهبي'), isNotNull);
      expect(levelTierColors('فضي'), isNotNull);
      expect(levelTierColors('برونزي'), isNotNull);
      expect(levelTierColors('جديد'), isNull);
      expect(levelTierMedal('ذهبي'), '🥇');
      expect(levelTierMedal('فضي'), '🥈');
      expect(levelTierMedal('برونزي'), '🥉');
      expect(levelTierMedal('جديد'), isNull);
    });

    test('إطار المالك ذهبي والمشرف بنفسجي في الوضع التلقائي', () {
      final owner = _user('o1', 'محمود')..role = UserRole.superAdmin;
      final mod = _user('m1', 'سارة')..role = UserRole.moderator;
      final ownerLook = avatarFrameLook(owner);
      expect(ownerLook.badge, const Color(0xFFFFA000));
      expect(ownerLook.gradient.first, const Color(0xFFFFD54F));
      final modLook = avatarFrameLook(mod);
      expect(modLook.badge, const Color(0xFF6A1B9A));
    });
  });

  group('قائمة المزايا المنظمة', () {
    test('كل ميزة في مجموعة واحدة بس — مفيش ميزة ناقصة أو مكررة', () {
      final grouped =
          AppConstants.featureGroupsList.expand((g) => g.features).toList();
      expect(grouped.length, AppConstants.allFeatures.length);
      expect(grouped.toSet().length, grouped.length);
      expect(grouped.toSet(), AppConstants.allFeatures.toSet());
      for (final f in AppConstants.allFeatures) {
        expect(AppConstants.featureNames[f], isNotNull);
        expect(AppConstants.featureDescriptions[f], isNotNull);
        expect(AppConstants.featureIcons[f], isNotNull);
      }
    });

    test('المستخدم العادي (أحمد) عنده 4 مزايا مقفولة', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore();
      await store.load();
      store.currentUserId = 'ahmed';
      final locked = AppConstants.allFeatures
          .where((f) => !store.hasFeature(store.me, f))
          .toList();
      // أحمد عنده إرسال الصور مفتوح في بياناته التجريبية،
      // والباقي المقفول افتراضياً: مجموعات/صوتي/تثبيت/مؤقتة.
      expect(locked.length, 4);
      expect(locked.toSet(), {
        AppConstants.featureGroups,
        AppConstants.featureVoice,
        AppConstants.featurePin,
        AppConstants.featureEphemeral,
      });
    });
  });
}
