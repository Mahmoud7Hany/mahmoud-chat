// اختبارات حقيقية لمنطق الشات (بدون واجهة):
// - الكلمات المحظورة والسبام والصلاحيات والحظر والأرشيف والمستويات.
// - قاعدة الـ AI الصارمة: أي طلب فك حظر/شارة/ميزة/دور لازم يتحوّل للأدمن.
// - التحديث الفوري: المخزن يعمل notifyListeners عند تغيير إعداد.
import 'dart:convert';

import 'package:chat_app/core/constants.dart';
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/data/cloud_sync.dart';
import 'package:chat_app/data/support_ai.dart';
import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';
import 'package:chat_app/screens/admin_login_screen.dart';
import 'package:chat_app/screens/admin_screen.dart';
import 'package:chat_app/screens/home_screen.dart';
import 'package:chat_app/screens/new_chat_screen.dart';
import 'package:chat_app/screens/notifications_screen.dart';
import 'package:chat_app/screens/points_screen.dart';
import 'package:chat_app/screens/profile_screen.dart';
import 'package:chat_app/screens/users_screen.dart';
import 'package:chat_app/widgets/app_logo.dart';
import 'package:chat_app/widgets/badge_chip.dart';
import 'package:chat_app/widgets/user_avatar.dart';
import 'package:flutter/material.dart';
import 'dart:typed_data';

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

    test('إجابة الدعوة مفيهاش كود تجريبي (v1.4.2)', () {
      final reply = SupportAi.answer('عايز كود دعوة');
      expect(reply.text.contains('تجريبي'), isFalse);
      expect(reply.text.contains('CHAT-2026'), isFalse);
      expect(reply.text.contains('الأدمن'), isTrue);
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
      await store.load();
      // أحمد ينشئ تذكرة برسالة واحدة.
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicket('مشكلة', 'التطبيق بيهنج');
      expect(ticket.userWaitsForStaffReply, isTrue);
      // محاولة تانية قبل رد الدعم بتترفض.
      expect(await store.replyAsUser(ticket.id, 'رد تاني'), isFalse);
      expect(ticket.messages.length, 1);
      // المشرف يرد → الباب بيتفتح للمستخدم يرد مرة واحدة تانية.
      // (سارة محتاجة صلاحية التذاكر الفردية من المالك — v1.4.7+26.)
      store.currentUserId = 'me';
      await store.setModeratorPermission(
          'sara', Permissions.replyTickets, true);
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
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
      final store = ChatStore(demoSeed: true);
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
      final store = await loggedInStore('sara', '123456');
      // سارة مشرفة — المالك يمنحها إذن اللوحة + صلاحية التذاكر.
      store.currentUserId = 'me';
      await store.setPanelAccess('sara', true);
      await store.setModeratorPermission(
          'sara', Permissions.replyTickets, true);
      store.currentUserId = 'sara';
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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

  group('الحظر من البلاغ: كل إمكانيات الحظر', () {
    Future<ChatStore> storeWithReportOnOmar() async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      await store.createReport(
        targetType: 'message',
        targetId: 'm1',
        targetUserId: 'omar',
        messageText: 'رسالة مخالفة',
        reason: 'إساءة',
        description: 'شتم في الشات',
      );
      return store;
    }

    test('حل البلاغ بحظر مؤقت 7 أيام + قفل الدعم', () async {
      final store = await storeWithReportOnOmar();
      final report = store.reports.first;
      await store.resolveReport(
        report.id,
        decision: 'ban',
        banReason: 'بلاغ مقبول: إساءة',
        banDurationDays: 7,
        blockSupport: true,
        adminReply: 'تم حظر المخالف، شكراً لإبلاغك',
      );
      final omar = store.userById('omar');
      expect(omar.isBanned, isTrue);
      expect(omar.banUntil, isNotNull);
      expect(omar.banUntil!.isAfter(DateTime.now().add(const Duration(days: 6))),
          isTrue);
      expect(omar.supportBlocked, isTrue);
      expect(report.status, 'resolved');
      expect(report.actionTaken, contains('مؤقتاً'));
      expect(report.actionTaken, contains('الدعم مقفول عليه'));
    });

    test('حل البلاغ بحظر جهاز شامل دائم (الحساب نفسه مش محظور)', () async {
      final store = await storeWithReportOnOmar();
      final report = store.reports.first;
      await store.resolveReport(
        report.id,
        decision: 'ban',
        banDevice: true,
        banReason: 'بلاغ مقبول: إساءة',
      );
      expect(store.userDeviceBan(store.userById('omar'))?.isActive, isTrue);
      expect(store.userById('omar').isBanned, isFalse);
      expect(report.status, 'resolved');
      expect(report.actionTaken, contains('جهاز'));
      expect(report.actionTaken, contains('نهائياً'));
    });

    testWidgets('حوار الحظر من البلاغ: كل الخيارات ظاهرة + مؤقت مع قفل الدعم',
        (tester) async {
      final store = await storeWithReportOnOmar();
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('البلاغات').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('البلاغات').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('بلاغ على عمر'), findsOneWidget);
      await tester.tap(find.text('حظر المستخدم'));
      await tester.pumpAndSettle();
      expect(find.textContaining('حظر عمر'), findsOneWidget);
      expect(find.text('مؤقت على الحساب ⏱️'), findsOneWidget);
      expect(find.text('دائم على الحساب 🔒'), findsOneWidget);
      expect(find.text('حظر جهاز شامل 📵'), findsOneWidget);
      expect(find.text('7 أيام'), findsOneWidget);
      expect(find.text('امنعه من التواصل مع الدعم 🚫🎧'), findsOneWidget);
      // التشيك بوكس تحت في الحوار (المحتوى بيسكرول) — لازم
      // نجيبه للشاشة الأول قبل الضغط عليه.
      await tester.ensureVisible(find.text('امنعه من التواصل مع الدعم 🚫🎧'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('امنعه من التواصل مع الدعم 🚫🎧'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد الحظر 🚫'));
      await tester.pumpAndSettle();
      final omar = store.userById('omar');
      expect(omar.isBanned, isTrue);
      expect(omar.supportBlocked, isTrue);
      expect(omar.banUntil, isNotNull);
      expect(store.reports.first.status, 'resolved');
    });

    testWidgets('حوار الحظر من البلاغ: حظر جهاز شامل دائم', (tester) async {
      final store = await storeWithReportOnOmar();
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('البلاغات').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('البلاغات').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('حظر المستخدم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حظر جهاز شامل 📵'));
      await tester.pumpAndSettle();
      // قفل الدعم بيختفي مع حظر الجهاز (الجهاز كله مقفول أصلاً).
      expect(find.text('امنعه من التواصل مع الدعم 🚫🎧'), findsNothing);
      await tester.ensureVisible(find.text('دائم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('دائم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد الحظر 🚫'));
      await tester.pumpAndSettle();
      expect(store.userDeviceBan(store.userById('omar'))?.isActive, isTrue);
      expect(store.userById('omar').isBanned, isFalse);
      expect(store.reports.first.actionTaken, contains('جهاز'));
    });
  });

  group('إصلاحات مراجعة الأدمن: حماية وحفظ وصلاحيات', () {
    Future<ChatStore> ownerStore() async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      return store;
    }

    test('أ1: الشات العالمي مينفعش يتحذف', () async {
      final store = await ownerStore();
      expect(store.conversations.any((c) => c.id == 'c_global'), isTrue);
      await store.deleteConversation('c_global');
      expect(store.conversations.any((c) => c.id == 'c_global'), isTrue);
    });

    test('أ3: مينفعش حد يترقّى لمالك', () async {
      final store = await ownerStore();
      expect(await store.setUserRole('ahmed', UserRole.superAdmin), isFalse);
      expect(store.userById('ahmed').role, UserRole.user);
      // الترقية لأدمن عادية لسه شغالة.
      expect(await store.setUserRole('ahmed', UserRole.admin), isTrue);
      expect(store.userById('ahmed').role, UserRole.admin);
    });

    test('أ4: المشرف مينفعش يبعت بث ولا إجباري — والموجَّه لشخص مسموح',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'sara', password: '123456'), 'ok');
      expect(
          await store.sendNotification(
              title: 'تنبيه', body: 'للكل', forced: true),
          isFalse);
      expect(await store.sendNotification(title: 'تنبيه', body: 'للكل'),
          isFalse);
      expect(
          await store.sendNotification(
              title: 'تنبيه', body: 'لأحمد بس', targetUserId: 'ahmed'),
          isTrue);
      // المالك يقدر إجباري وللكل.
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      expect(
          await store.sendNotification(
              title: 'تنبيه', body: 'للكل', forced: true),
          isTrue);
    });

    test('أ5: النسخة الاحتياطية بترجع كل حاجة (جهاز/مكافآت/نقاط/صلاحيات)',
        () async {
      final store = await ownerStore();
      expect(await store.banDeviceForUser(userId: 'omar', reason: 'اختبار'),
          'ok');
      expect(
          await store.createReward(Reward(
              id: 'r_test',
              title: 'مكافأة اختبار',
              cost: 50,
              rewardType: 'feature',
              rewardValue: 'voiceMessages')),
          isTrue);
      expect(await store.setPointsSettings(perMessage: 3), isTrue);
      expect(
          await store.updateRolePermission(
              UserRole.admin, Permissions.banUsers, false),
          isTrue);
      final json = store.exportBackupJson();
      SharedPreferences.setMockInitialValues({});
      final store2 = ChatStore(demoSeed: true);
      await store2.load();
      expect(await store2.restoreFromBackup(json), isTrue);
      expect(store2.userDeviceBan(store2.userById('omar'))?.isActive, isTrue);
      expect(store2.rewards.any((r) => r.id == 'r_test'), isTrue);
      expect(store2.pointsPerMessage, 3);
      expect(store2.rolePermissions['admin']!['banUsers'], isFalse);
    });

    test('ج5: المشرف مبياخدش صلاحيات من الدور افتراضياً — الصلاحيات فردية',
        () {
      final defs = Permissions.defaults();
      expect(defs['moderator']!['manageReports'], isFalse);
      expect(defs['moderator']!['viewArchive'], isFalse);
      expect(defs['moderator']!['deleteAnyMessage'], isFalse);
      expect(defs['moderator']!['replyTickets'], isFalse);
      expect(defs['moderator']!['banUsers'], isFalse);
    });

    test('ب1: تعديل شارة موجودة بيغيّر لونها ومزاياها', () async {
      final store = await ownerStore();
      final badge = store.badgeDefs.firstWhere((b) => b.id == 'b_bronze');
      final updated = BadgeDef(
        id: badge.id,
        name: 'البرونزي المعدّل',
        icon: badge.icon,
        colorValue: 0xFF1565C0,
        shape: badge.shape,
        conditionType: badge.conditionType,
        conditionValue: badge.conditionValue,
        perks: {...badge.perks, 'voiceMessages': true},
        nameStyle: badge.nameStyle,
      );
      expect(await store.updateBadge(updated), isTrue);
      final after = store.badgeDefs.firstWhere((b) => b.id == 'b_bronze');
      expect(after.name, 'البرونزي المعدّل');
      expect(after.colorValue, 0xFF1565C0);
      expect(after.perks['voiceMessages'], isTrue);
      expect(await store.updateBadge(BadgeDef(id: 'b_missing', name: '؟')),
          isFalse);
    });

    test('المصفوفة المحفوظة بتتقرا فعلاً: قفل حظر الأدمن بيمنعه يحظر',
        () async {
      final store = await ownerStore();
      expect(
          await store.createStaffAccount(
              name: 'أدمن اختبار',
              username: 'admin1',
              password: '123456',
              role: UserRole.admin),
          isNull);
      expect(await store.login(username: 'admin1', password: '123456'), 'ok');
      final adminId = store.currentUserId;
      expect(await store.banDeviceForUser(userId: 'omar', reason: 'اختبار'),
          'ok');
      // المالك يقفل صلاحية الحظر عن الأدمن — بتبديل المستخدم مباشرة
      // من غير دخول تاني، لأن الجهاز المحظور في النسخة التجريبية
      // هو نفس جهاز الاختبار فالدخول هيرجع 'deviceBanned'.
      store.currentUserId = AppConstants.meId;
      expect(
          await store.updateRolePermission(
              UserRole.admin, Permissions.banUsers, false),
          isTrue);
      store.currentUserId = adminId;
      expect(await store.banDeviceForUser(userId: 'omar', reason: 'اختبار'),
          'forbidden');
    });

    test('ج6: إشعار تغيير الميزة بيروح للمعرّف الصح', () async {
      final store = await ownerStore();
      expect(store.userById('ahmed').features['voiceMessages'], isNot(true));
      await store.setUserFeature('ahmed', 'voiceMessages', true);
      final notif = store.notifications
          .firstWhere((n) => n.title.contains('اتفتحت لك ميزة'));
      expect(notif.targetUserId, 'ahmed');
    });
  });

  group('تقسيم الإشعارات: إشعاراتي وإشعارات الإدارة', () {
    test('إشعار الطاقم بيظهر للمشرف والمالك بس، مش للمستخدم العادي', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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
      await store.decideFeatureRequest(req.id, approve: true);
      store.currentUserId = 'ahmed';
      expect(
          store.hasFeature(store.me, AppConstants.featureCustomTheme), isTrue);
      expect(await store.setUserThemeColor(0xFF1565C0), isTrue);
      expect(store.userThemeColorValue, 0xFF1565C0);
    });

    test('رفض طلب الميزة بيبعت إشعار رفض لصاحب الطلب بس', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureGroups, false);
      store.currentUserId = 'ahmed';
      expect(await store.requestFeature(AppConstants.featureGroups), 'ok');
      store.currentUserId = AppConstants.meId;
      await store.decideFeatureRequest(store.featureRequests.first.id,
          approve: false);
      store.currentUserId = 'ahmed';
      expect(
          store.notificationsForMe.any((n) => n.title.contains('رفض')), isTrue);
      expect(store.hasFeature(store.me, AppConstants.featureGroups), isFalse);
    });
  });

  group('قفل المجموعات بكلمة مرور', () {
    test('مقفولة للي مش فاتحها، والأدمن بيدخل من غيرها', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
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
      final store = ChatStore(demoSeed: true);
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

  group('النقاط والمكافآت', () {
    test('الرسايل بتدي نقاط بسقف يومي', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.setPointsSettings(dailyCap: 2), isTrue);
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      // مكافأة الدخول اليومي +5 (مش من السقف)، وبعدها رسالتين بس.
      expect(store.me.points, 5);
      expect(store.me.pointsToday, 0);
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      await store.sendMessage(conversationId: global.id, text: 'نقطة 1');
      await store.sendMessage(conversationId: global.id, text: 'نقطة 2');
      await store.sendMessage(conversationId: global.id, text: 'نقطة 3');
      expect(store.me.points, 7);
      expect(store.me.pointsToday, 2);
    });

    test('مكافأة الدخول اليومي مرة واحدة في اليوم', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      expect(store.me.points, 5);
      await store.logout();
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      expect(store.me.points, 5);
    });

    test('استبدال مكافأة: خصم + منح الميزة، والتكرار مرفوض', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.adjustPoints('ahmed', 200, 'اختبار'), isTrue);
      // الميزة الصوتية مقفولة عالمياً هنا عشان الاستبدال يبقى له معنى
      // (المفتاح العام لوحده ما يعتبرش ملكية شخصية).
      await store.setGlobalFeature(AppConstants.featureVoice, false);
      store.currentUserId = 'ahmed';
      expect(store.me.points, 200);
      expect(await store.redeemReward('r_voice'), 'ok');
      expect(store.me.points, 50);
      expect(store.me.features[AppConstants.featureVoice], isTrue);
      expect(await store.redeemReward('r_voice'), 'alreadyOwned');
      expect(store.me.points, 50);
      expect(await store.redeemReward('r_bronze'), 'notEnough');
    });

    test('استبدال شارة برونزية لعمر بتمنح الشارة', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.adjustPoints('omar', 100, 'اختبار'), isTrue);
      store.currentUserId = 'omar';
      expect(await store.redeemReward('r_bronze'), 'ok');
      expect(store.me.badgeIds.contains('b_bronze'), isTrue);
      expect(store.me.points, 0);
    });

    test('المتصدرون مترتبين حسب النقاط', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.adjustPoints('ahmed', 100, 'اختبار'), isTrue);
      expect(await store.adjustPoints('omar', 300, 'اختبار'), isTrue);
      expect(await store.adjustPoints('laila', 50, 'اختبار'), isTrue);
      final board = store.leaderboard;
      expect(board.first.id, 'omar');
      expect(board[1].id, 'ahmed');
    });

    test('مستويات النقاط: الحدود والتقدم', () {
      expect(pointsLevel(0).label, 'جديد');
      expect(pointsLevel(99).label, 'جديد');
      expect(pointsLevel(100).label, 'نشط');
      expect(pointsLevel(299).label, 'نشط');
      expect(pointsLevel(300).label, 'مميز');
      expect(pointsLevel(600).label, 'خبير');
      expect(pointsLevel(1000).label, 'أسطورة');
      expect(pointsLevel(5000).progress, 1.0);
    });

    test('تعديل النقاط والإعدادات والمكافآت للأدمن بس', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.adjustPoints('ahmed', 10, 'اختبار'), isTrue);
      expect(await store.setPointsSettings(perMessage: 2), isTrue);
      store.currentUserId = 'ahmed';
      expect(await store.adjustPoints('omar', 10, 'اختبار'), isFalse);
      expect(await store.setPointsSettings(perMessage: 5), isFalse);
      expect(
          await store.createReward(Reward(
            id: 'r_test',
            title: 'اختبار',
            cost: 10,
            rewardType: 'badge',
            rewardValue: 'b_bronze',
          )),
          isFalse);
    });

    test('إنشاء مجموعة بيدي نقاط', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setUserFeature(
          'ahmed', AppConstants.featureGroups, true);
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      expect(store.me.points, 5);
      final conv = await store.createGroup('مجموعة اختبار', ['sara']);
      expect(conv, isNotNull);
      expect(store.me.points, 15);
    });
  });

  group('الحظر الشامل للجهاز (بصمة)', () {
    test('حظر جهاز مستخدم بيمنعه يفتح التطبيق أو يسجل حساب جديد', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(
          await store.banDeviceForUser(
              userId: 'ahmed', reason: 'إساءة متكررة'),
          'ok');
      expect(store.isDeviceCurrentlyBanned, isTrue);
      expect(store.deviceBanReason, 'إساءة متكررة');
      expect(store.deviceBanUserName, 'أحمد محمد');
      expect(await store.login(username: 'ahmed', password: '123456'),
          'deviceBanned');
      expect(
          await store.register(
            name: 'حساب جديد',
            username: 'newuser1',
            password: '123456',
            confirmPassword: '123456',
          ),
          'الجهاز ده محظور من استخدام التطبيق');
      final ban = store.deviceBans.first;
      expect(await store.unbanDeviceById(ban.id), isTrue);
      expect(store.isDeviceCurrentlyBanned, isFalse);
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
    });

    test('حظر النفس وتكرار الحظر مرفوضان، والمنتهي بيفك لوحده', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(
          await store.banDeviceForUser(
              userId: AppConstants.meId, reason: 'نفسي'),
          'self');
      expect(
          await store.banDeviceForUser(userId: 'ahmed', reason: 'إساءة'),
          'ok');
      expect(
          await store.banDeviceForUser(userId: 'ahmed', reason: 'تاني'),
          'already');
      expect(store.isDeviceCurrentlyBanned, isTrue);
      await store.unbanDeviceById(store.deviceBans.first.id);
      expect(store.isDeviceCurrentlyBanned, isFalse);
      // حظر منتهي على نفس الجهاز: الجهاز مش محظور.
      store.deviceBans.add(DeviceBan(
        id: 'db_old',
        deviceId: store.deviceId,
        reason: 'قديم',
        bannedUntil: DateTime.now().subtract(const Duration(days: 1)),
      ));
      expect(store.isDeviceCurrentlyBanned, isFalse);
    });
  });

  group('طلب الميزة: تذكرة دعم + قرار الأدمن', () {
    test('الطلب بيعمل تذكرة دعم مرتبطة + إشعار للطاقم بيفتحها', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureGroups, false);
      store.currentUserId = 'ahmed';
      expect(await store.requestFeature(AppConstants.featureGroups), 'ok');
      final req = store.featureRequests.first;
      expect(req.ticketId, isNotNull);
      final ticket = store.tickets.firstWhere((t) => t.id == req.ticketId);
      expect(ticket.category, 'طلب ميزة');
      expect(ticket.featureRequestId, req.id);
      expect(ticket.messages.first.text, contains('إنشاء المجموعات'));
      // إيصال للمستخدم + إشعار للطاقم بيفتح التذكرة.
      expect(
          store.notificationsForMe.any((n) =>
              n.title.contains('تم استلام طلبك') &&
              n.targetId == ticket.id),
          isTrue);
      // إشعارات الطاقم بتظهر للطاقم بس — نبدّل للمالك ونتأكد.
      store.currentUserId = AppConstants.meId;
      expect(
          store.staffNotificationsForMe.any((n) =>
              n.title.contains('طلب تفعيل ميزة') &&
              n.targetId == ticket.id),
          isTrue);
    });

    test('الموافقة بتمنح الميزة + إشعار + بتقفل التذكرة بالقرار والسبب',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureCustomTheme, false);
      store.currentUserId = 'ahmed';
      expect(store.hasFeature(store.me, AppConstants.featureCustomTheme),
          isFalse);
      store.currentUserId = AppConstants.meId;
      await store.setGlobalFeature(AppConstants.featureCustomTheme, true);
      await store.setUserFeature(
          'ahmed', AppConstants.featureCustomTheme, false);
      store.currentUserId = 'ahmed';
      expect(await store.requestFeature(AppConstants.featureCustomTheme), 'ok');
      final req = store.featureRequests.first;
      store.currentUserId = AppConstants.meId;
      expect(
          await store.decideFeatureRequest(req.id,
              approve: true, reason: 'تستاهل 🎉'),
          isTrue);
      expect(req.status, 'approved');
      expect(req.adminReply, 'تستاهل 🎉');
      store.currentUserId = 'ahmed';
      expect(store.hasFeature(store.me, AppConstants.featureCustomTheme),
          isTrue);
      expect(store.notificationsForMe.any((n) => n.title.contains('وافق')),
          isTrue);
      final ticket = store.tickets.firstWhere((t) => t.id == req.ticketId);
      expect(ticket.status, TicketStatus.resolved);
      expect(ticket.messages.last.fromSupport, isTrue);
      expect(ticket.messages.last.text, contains('وافق الأدمن'));
    });

    test('الرفض مع سبب: الإشعار فيه السبب + يظهر في «المزايا» + إعادة الطلب مسموحة',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureGroups, false);
      store.currentUserId = 'ahmed';
      expect(await store.requestFeature(AppConstants.featureGroups), 'ok');
      final req = store.featureRequests.first;
      store.currentUserId = AppConstants.meId;
      expect(
          await store.decideFeatureRequest(req.id,
              approve: false, reason: 'الميزة دي للمشتركين بس'),
          isTrue);
      expect(req.status, 'rejected');
      expect(req.adminReply, 'الميزة دي للمشتركين بس');
      store.currentUserId = 'ahmed';
      final notice = store.notificationsForMe
          .firstWhere((n) => n.title.contains('رفض'));
      expect(notice.body, contains('الميزة دي للمشتركين بس'));
      final latest =
          store.latestFeatureRequestFor(AppConstants.featureGroups);
      expect(latest?.id, req.id);
      expect(latest?.adminReply, 'الميزة دي للمشتركين بس');
      final ticket = store.tickets.firstWhere((t) => t.id == req.ticketId);
      expect(ticket.status, TicketStatus.resolved);
      // إعادة الطلب بعد الرفض مسموحة (مفيش طلب معلّق).
      expect(await store.requestFeature(AppConstants.featureGroups), 'ok');
    });

    test('التجاهل بيسجّل الحالة + إشعار للمستخدم', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureGroups, false);
      store.currentUserId = 'ahmed';
      expect(await store.requestFeature(AppConstants.featureGroups), 'ok');
      final req = store.featureRequests.first;
      store.currentUserId = AppConstants.meId;
      expect(
          await store.decideFeatureRequest(req.id,
              ignore: true, reason: 'هنراجع بعدين'),
          isTrue);
      expect(req.status, 'ignored');
      expect(req.adminReply, 'هنراجع بعدين');
      store.currentUserId = 'ahmed';
      expect(store.notificationsForMe.any((n) => n.title.contains('تجاهل')),
          isTrue);
      final ticket = store.tickets.firstWhere((t) => t.id == req.ticketId);
      expect(ticket.status, TicketStatus.resolved);
    });

    test('المستخدم العادي والمشرف ما يقدروش يقرروا طلب ميزة', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setGlobalFeature(AppConstants.featureGroups, false);
      store.currentUserId = 'ahmed';
      expect(await store.requestFeature(AppConstants.featureGroups), 'ok');
      final req = store.featureRequests.first;
      expect(await store.decideFeatureRequest(req.id, approve: true), isFalse);
      expect(req.status, 'pending');
      store.currentUserId = 'sara';
      expect(await store.decideFeatureRequest(req.id, approve: true), isFalse);
      expect(req.status, 'pending');
    });
  });

  group('مظهر المالك للمالك بس', () {
    test('avatarFrameLook: الأدمن المعيّن أزرق مش ذهبي حتى لو مختار ذهبي', () {
      final admin = _user('a1', 'أدمن')
        ..role = UserRole.admin
        ..avatarFrame = 'gold';
      expect(avatarFrameLook(admin).badge, const Color(0xFF1565C0));
      final owner = _user('o1', 'محمود')
        ..role = UserRole.superAdmin
        ..avatarFrame = 'gold';
      expect(avatarFrameLook(owner).badge, const Color(0xFFFFA000));
      expect(avatarFrameLook(owner).gradient.first, const Color(0xFFFFD54F));
      final mod = _user('m1', 'سارة')
        ..role = UserRole.moderator
        ..avatarFrame = 'gold';
      expect(avatarFrameLook(mod).badge, const Color(0xFF6A1B9A));
    });

    test('roleAccent: ذهبي للمالك، أزرق للأدمن، بنفسجي للمشرف', () {
      expect(roleAccent(UserRole.superAdmin), const Color(0xFFB8860B));
      expect(roleAccent(UserRole.admin), const Color(0xFF1565C0));
      expect(roleAccent(UserRole.moderator), const Color(0xFF6A1B9A));
    });

    test('updateMyProfile كأدمن معيّن ما يغيّرش الإطار لذهبي', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.setUserRole('ahmed', UserRole.admin), isTrue);
      store.currentUserId = 'ahmed';
      await store.updateMyProfile(avatarFrame: 'gold');
      expect(store.me.avatarFrame, 'auto');
    });

    test('شارة المؤسس للمالك وحده', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.grantBadge('ahmed', 'b_founder');
      expect(store.userById('ahmed').badgeIds.contains('b_founder'), isFalse);
      await store.grantBadge('ahmed', 'b_bronze');
      expect(store.userById('ahmed').badgeIds.contains('b_bronze'), isTrue);
    });

    testWidgets('صورة الأدمن المعيّن من غير تاج، والمالك بتاج',
        (tester) async {
      final admin = _user('a1', 'أدمن')..role = UserRole.admin;
      await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: UserAvatar(user: admin))));
      expect(find.byIcon(Icons.workspace_premium), findsNothing);
      final owner = _user('o1', 'محمود')..role = UserRole.superAdmin;
      await tester.pumpWidget(
          MaterialApp(home: Scaffold(body: UserAvatar(user: owner))));
      expect(find.byIcon(Icons.workspace_premium), findsOneWidget);
    });
  });

  group('ظهور المالك في القوائم + إخفاؤه (مالك بس)', () {
    test('المستخدم العادي ما يقدرش يغيّر علامة إخفاء المالك', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setHideFromUsers(true);
      expect(store.me.isHiddenFromUsers, isTrue);
      store.currentUserId = 'ahmed';
      await store.setHideFromUsers(false);
      expect(store.userById('ahmed').isHiddenFromUsers, isFalse);
      // والمالك لسه مخفي (أحمد ما غيّرش علامته).
      expect(store.userById(AppConstants.meId).isHiddenFromUsers, isTrue);
    });

    test('المالك المخفي بيختفي عند العادي وبيظهر لنفسه', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await store.setHideFromUsers(true);
      store.currentUserId = 'ahmed';
      expect(
          visibleUsersFor(store.users, store.me)
              .any((u) => u.id == AppConstants.meId),
          isFalse);
      store.currentUserId = AppConstants.meId;
      expect(
          visibleUsersFor(store.users, store.me)
              .any((u) => u.id == AppConstants.meId),
          isTrue);
    });

    testWidgets('قائمة كل المستخدمين فيها المالك نفسه (أنت)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await tester.pumpWidget(MaterialApp(home: UsersScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.textContaining('محمود'), findsOneWidget);
    });

    testWidgets('محادثة جديدة فيها المالك نفسه، والمستخدم العادي مش شايف نفسه',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await tester.pumpWidget(MaterialApp(home: NewChatScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.textContaining('محمود'), findsOneWidget);
      // كمستخدم عادي: أحمد مش شايف نفسه، بس شايف المالك.
      store.currentUserId = 'ahmed';
      await tester.pumpWidget(MaterialApp(home: NewChatScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.textContaining('أحمد محمد'), findsNothing);
      expect(find.textContaining('محمود'), findsOneWidget);
    });
  });

  group('الإشعارات: عدّادات + إذن المتصفح', () {
    test('عدّاد الرسائل غير المقروءة للمحادثات والمجموعات', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      final dm = store.conversations.firstWhere(
          (c) => !c.isGroup && !c.isGlobal && c.memberIds.contains('ahmed'));
      final before = store.totalUnreadMessages;
      dm.messages.add(ChatMessage(
        id: 'm_test1',
        senderId: dm.memberIds.firstWhere((id) => id != 'ahmed'),
        text: 'رسالة اختبار',
        time: DateTime.now(),
        status: MessageStatus.delivered,
      ));
      expect(store.totalUnreadMessages, before + 1);
      await store.markConversationRead(dm.id);
      expect(store.unreadCount(dm.id), 0);
      final group =
          store.conversations.firstWhere((c) => c.isGroup && !c.isGlobal);
      final beforeG = store.totalUnreadGroups;
      group.messages.add(ChatMessage(
        id: 'm_test2',
        senderId: 'sara',
        text: 'رسالة مجموعة',
        time: DateTime.now(),
        status: MessageStatus.delivered,
      ));
      expect(store.totalUnreadGroups, beforeG + 1);
    });

    test('طلب إذن المتصفح: على غير الويب بيرجع false وبيسجّل إنه اتسأل',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(store.notificationPermissionAsked, isFalse);
      expect(await store.requestBrowserNotifications(), isFalse);
      expect(store.notificationPermissionAsked, isTrue);
      expect(store.browserNotificationsEnabled, isFalse);
      await store.dismissNotificationPermission();
      expect(store.notificationPermissionAsked, isTrue);
      await store.setBrowserNotificationsEnabled(true);
      expect(store.browserNotificationsEnabled, isFalse);
      expect(store.notificationPermissionAsked, isTrue);
    });

    testWidgets('دخول اللوحة للطاقم مباشر من غير كلمة سر (v1.4.7)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await tester.pumpWidget(
          MaterialApp(home: AdminLoginScreen(store: store)));
      await tester.pumpAndSettle();
      // اللوحة نفسها ظهرت مباشرة (الداشبورد) — من غير حقل
      // كلمة سر ومن غير أي إشارة لكلمة ثابتة.
      expect(find.textContaining('المستخدمون'), findsWidgets);
      expect(find.textContaining('كلمة سر الأدمن'), findsNothing);
      expect(find.textContaining('1234'), findsNothing);
    });

    testWidgets('شاشة نقاطي بتعرض الرصيد والمكافآت', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.adjustPoints('ahmed', 200, 'اختبار'), isTrue);
      store.currentUserId = 'ahmed';
      await tester.pumpWidget(MaterialApp(home: PointsScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('200 نقطة'), findsOneWidget);
      expect(find.textContaining('شارة البرونزي'), findsOneWidget);
    });
  });

  group('الوضع الليلي وحوار إذن الإشعارات وأقسام الأدمن', () {
    testWidgets('حوار إذن الإشعارات يظهر أول مرة أدخل الرئيسية',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(store.notificationPermissionAsked, isFalse);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('فعّل الإشعارات 🔔'), findsOneWidget);
    });

    testWidgets('سويتش الوضع الليلي في البروفايل بيغيّر الثيم',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(store.darkMode, isFalse);
      await tester.pumpWidget(
          MaterialApp(home: ProfileScreen(store: store, user: store.me)));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('الوضع الليلي 🌙'), 300);
      await tester.pumpAndSettle();
      await tester.tap(find.text('الوضع الليلي 🌙'));
      await tester.pumpAndSettle();
      expect(store.darkMode, isTrue);
    });

    testWidgets('أقسام لوحة التحكم بتفتح من الداشبورد', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      // قسم «النقاط والمكافآت» من صفوف الداشبورد.
      await tester.ensureVisible(find.text('النقاط والمكافآت').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('النقاط والمكافآت').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('إنشاء مكافأة'), findsWidgets);
      // رجوع للداشبورد بزر الرجوع في الـ AppBar ثم قسم المزايا.
      await tester.tap(find.byTooltip('رجوع للوحة الرئيسية'));
      await tester.pumpAndSettle();
      expect(find.textContaining('أهلاً يا'), findsOneWidget);
      await tester.ensureVisible(find.text('المزايا').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('المزايا').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('طلبات تفعيل المزايا'), findsOneWidget);
      // بطاقة «المزايا العامة» تحت في القائمة (ListView كسولة —
      // العناصر البعيدة ما بتتبنيش غير لما نسكرول لها).
      for (int i = 0; i < 5; i++) {
        if (find.textContaining('المزايا العامة').evaluate().isNotEmpty) {
          break;
        }
        await tester.drag(find.byType(ListView).first, const Offset(0, -500));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('المزايا العامة'), findsOneWidget);
      expect(find.textContaining('إرسال الصور'), findsWidgets);
    });
  });

  group('إصلاحات واجهة لوحة الأدمن (المراجعة)', () {
    Future<ChatStore> loggedInStore(String username, String password) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: username, password: password), 'ok');
      return store;
    }

    Future<void> openAdminSection(
        WidgetTester tester, ChatStore store, String label) async {
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(label).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
    }

    testWidgets('أ3: قائمة الأدوار مفيهاش خيار مالك', (tester) async {
      final store = await loggedInStore('mahmoud', 'admin123');
      await openAdminSection(tester, store, 'المستخدمون');
      // افتح ديالوج أحمد (مستخدم عادي) من بطاقته — القايمة Lazy
      // فبنعمل سكرول لحد ما البطاقة تتبني الأول (الـ subtitle فريد
      // في التبويب: '@ahmed • مستخدم عادي').
      for (var i = 0;
          i < 10 &&
              find.text('@ahmed • مستخدم عادي').evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('@ahmed • مستخدم عادي').first);
      await tester.pumpAndSettle();
      // الديالوج فيه قايمة الدور — بنحددها جوّه الـ AlertDialog
      // عشان نموذج إنشاء الطاقم في التبويب تحته فيه قايمة دور تانية.
      final roleDropdown = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(DropdownButton<UserRole>),
      );
      expect(roleDropdown, findsOneWidget);
      await tester.tap(roleDropdown);
      await tester.pumpAndSettle();
      // مفيش خيار مالك في القايمة (roleLabel للمالك «أدمن رئيسي 👑»).
      expect(find.text('أدمن رئيسي 👑'), findsNothing);
      expect(find.text('مشرف'), findsWidgets);
      expect(find.text('مستخدم عادي'), findsWidgets);
    });

    testWidgets('ب1: زرار تعديل الشارة بيفتح النموذج معبّى ببياناتها',
        (tester) async {
      final store = await loggedInStore('mahmoud', 'admin123');
      await openAdminSection(tester, store, 'الشارات');
      // كروت الشارات تحت النموذج في قايمة Lazy — سكرول لحد ما
      // زرار التعديل يتبني.
      for (var i = 0;
          i < 10 && find.text('تعديل ✏️').evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(find.text('تعديل ✏️'), findsWidgets);
      await tester.tap(find.text('تعديل ✏️').first);
      await tester.pumpAndSettle();
      // النموذج بقى في وضع التعديل والاسم معبّى باسم أول شارة.
      expect(find.text('حفظ التعديلات 💾'), findsOneWidget);
      expect(find.text('إلغاء التعديل'), findsOneWidget);
      expect(find.text('المؤسس 👑'), findsOneWidget);
      // منتقي اللون ومزايا الشارة ظاهرين في النموذج.
      expect(find.text('لون الشارة:'), findsOneWidget);
      expect(find.text('إرسال الصور 🖼️'), findsOneWidget);
    });

    testWidgets('أزرار كارت الشارة نصها باين في الثيم الفاتح (مش أبيض على أبيض)',
        (tester) async {
      final store = await loggedInStore('mahmoud', 'admin123');
      await openAdminSection(tester, store, 'الشارات');
      // كروت الشارات تحت النموذج في قايمة Lazy — سكرول لحد ما
      // زرار المنح يتبني.
      for (var i = 0;
          i < 10 && find.text('منح لمستخدم').evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(find.text('منح لمستخدم'), findsWidgets);
      // في الثيم الفاتح لون النص لازم يكون غامق مش أبيض،
      // وإلا الزرار بيبقى فاضي شكله (أبيض على كارت فاتح).
      for (final label in ['منح لمستخدم', 'سحب من مستخدم', 'تعديل ✏️']) {
        final text = tester.widget<Text>(find.text(label).first);
        expect(text.style?.color, isNot(Colors.white),
            reason: 'زرار $label نصه أبيض فمش باين في الثيم الفاتح');
      }
    });

    testWidgets('أ4: المشرف مش شايف خيار البث ولا الإجباري في نموذج الإشعارات',
        (tester) async {
      final store = await loggedInStore('sara', '123456');
      // سارة مشرفة — المالك يمنحها إذن فتح اللوحة (التبويب ظاهر ليها دايماً).
      store.currentUserId = 'me';
      await store.setPanelAccess('sara', true);
      store.currentUserId = 'sara';
      await openAdminSection(tester, store, 'الإشعارات');
      expect(find.text('📣 إرسال إشعار جديد'), findsOneWidget);
      expect(find.text('إشعار إجباري 📢'), findsNothing);
      // افتح قائمة المستلم: «للكل» مش موجودة، والطاقم موجود.
      await tester.tap(find.byType(DropdownButton<String?>).first);
      await tester.pumpAndSettle();
      expect(find.text('👥 للتطبيق كله'), findsNothing);
      expect(find.text('👑 للطاقم بس (المشرفين والمالك)'), findsOneWidget);
    });

    testWidgets('أ4: المالك شايف خيار البث والإجباري في نموذج الإشعارات',
        (tester) async {
      final store = await loggedInStore('mahmoud', 'admin123');
      await openAdminSection(tester, store, 'الإشعارات');
      expect(find.text('إشعار إجباري 📢'), findsOneWidget);
      await tester.tap(find.byType(DropdownButton<String?>).first);
      await tester.pumpAndSettle();
      // «للكل» ظاهرة مرتين: في زرار القايمة (القيمة المختارة)
      // وفي عنصر القايمة المفتوحة.
      expect(find.text('👥 للتطبيق كله'), findsWidgets);
    });
  });
  group('لوجو التطبيق 🖼️', () {
    // صورة PNG شفافة 1×1 — صالحة للاختبار (data URL كامل).
    const tinyLogo =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

    Future<ChatStore> ownerStore() async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      return store;
    }

    test('رفع لوجو سليم بيتخزّن، والغلط والكبير بيترفضوا', () async {
      final store = await ownerStore();
      expect(store.appLogoBase64, isNull);
      expect(await store.setAppLogo(tinyLogo), 'ok');
      expect(store.appLogoBase64, tinyLogo);
      expect(await store.setAppLogo('مش صورة'), 'invalid');
      expect(store.appLogoBase64, tinyLogo);
      expect(await store.setAppLogo('data:image/png;base64,${'A' * 600000}'),
          'tooBig');
      expect(store.appLogoBase64, tinyLogo);
      await store.clearAppLogo();
      expect(store.appLogoBase64, isNull);
    });

    test('المشرف مينفعش يرفع لوجو (المالك بس)', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'sara', password: '123456'), 'ok');
      expect(await store.setAppLogo(tinyLogo), 'forbidden');
      expect(store.appLogoBase64, isNull);
    });

    test('اللوجو بيتحفظ في النسخة الاحتياطية وبيترجع', () async {
      final store = await ownerStore();
      expect(await store.setAppLogo(tinyLogo), 'ok');
      final backup = store.exportBackupJson();
      SharedPreferences.setMockInitialValues({});
      final fresh = ChatStore(demoSeed: true);
      await fresh.load();
      expect(await fresh.restoreFromBackup(backup), isTrue);
      expect(fresh.appLogoBase64, tinyLogo);
    });

    testWidgets('اللوجو بيظهر صورة، ومن غيره بيظهر العلامة الافتراضية',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: AppLogo(logoDataUrl: tinyLogo, size: 48))));
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(
          home: Scaffold(body: AppLogo(logoDataUrl: null, size: 48))));
      await tester.pump();
      expect(find.byType(Image), findsNothing);
      expect(find.text('💬'), findsOneWidget);
    });

    testWidgets('زرار رفع اللوجو ظاهر في بطاقة التخصيص', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      // افتح تبويب الإعدادات من الداشبورد الأول (اللوحة بتفتح
      // على الداشبورد مش على الإعدادات).
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('الإعدادات').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('الإعدادات').first);
      await tester.pumpAndSettle();
      for (var i = 0;
          i < 10 && find.text('رفع لوجو 📤').evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(find.text('رفع لوجو 📤'), findsOneWidget);
      expect(find.text('لوجو التطبيق 🖼️:'), findsOneWidget);
    });
  });
  group('تصاريح الدخول المؤقتة للوحة 🔑', () {
    Future<ChatStore> ownerStore() async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      return store;
    }

    Future<ChatStore> storeWithGrant({
      Map<String, bool> permissions = const {
        Permissions.replyTickets: true,
        Permissions.manageReports: true,
      },
      int maxUses = 1,
      int? expiresInHours,
    }) async {
      final store = await ownerStore();
      final code = await store.createAccessGrant(
        permissions: permissions,
        maxUses: maxUses,
        expiresInHours: expiresInHours,
      );
      expect(code, isNotNull);
      expect(code, startsWith('GRANT-'));
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      expect(await store.redeemAccessGrant(code!), 'ok');
      return store;
    }

    test('المالك ينشئ تصريح والمشرف مينفعش', () async {
      final store = await ownerStore();
      final code = await store.createAccessGrant(
        permissions: {Permissions.replyTickets: true},
      );
      expect(code, isNotNull);
      expect(store.accessGrants.length, 1);
      expect(await store.login(username: 'sara', password: '123456'), 'ok');
      expect(
          await store.createAccessGrant(
              permissions: {Permissions.replyTickets: true}),
          isNull);
    });

    test('الاستبدال بيفتح جلسة بصلاحيات التصريح بس', () async {
      final store = await storeWithGrant();
      expect(store.isGrantSession, isTrue);
      expect(store.effectiveRole, UserRole.admin);
      expect(
          canReplyToTickets(
              store.effectiveRole, store.activePermissions),
          isTrue);
      expect(
          canManageReports(
              store.effectiveRole, store.activePermissions),
          isTrue);
      expect(
          canBanUsers(store.effectiveRole, store.activePermissions),
          isFalse);
      expect(
          canBroadcast(store.effectiveRole, store.activePermissions),
          isFalse);
      expect(store.canAccessAdminPanel, isTrue);
    });

    test('مرة واحدة بس: الاستبدال التاني مرفوض، والغير محدود بيتقبل',
        () async {
      final store = await ownerStore();
      final code = await store.createAccessGrant(
        permissions: {Permissions.replyTickets: true},
        maxUses: 1,
      );
      expect(await store.login(username: 'ahmed', password: '123456'), 'ok');
      expect(await store.redeemAccessGrant(code!), 'ok');
      expect(await store.redeemAccessGrant(code), 'exhausted');
      final openCode = await store.createAccessGrant(
        permissions: {Permissions.replyTickets: true},
        maxUses: 0,
      );
      // إنشاء تصريح جديد محتاج المالك — نرجّع للمالك الأول
      expect(store.me.role, UserRole.user);
      store.currentUserId = AppConstants.meId;
      final code2 = await store.createAccessGrant(
        permissions: {Permissions.replyTickets: true},
        maxUses: 0,
      );
      expect(code2, isNotNull);
      expect(openCode, isNull); // الإنشاء اللي فات اترفض (مش مالك)
      store.currentUserId = 'ahmed';
      expect(await store.redeemAccessGrant(code2!), 'ok');
      expect(await store.redeemAccessGrant(code2), 'ok');
    });

    test('الصلاحيات المقفولة بتترفض فعلاً في المخزن', () async {
      final store = await storeWithGrant(
          permissions: {Permissions.replyTickets: true});
      // البث والإشعار الإجباري مرفوضان (مفيش broadcast)
      expect(
          await store.sendNotification(
              title: 'x', body: 'y', forced: true),
          isFalse);
      expect(
          await store.sendNotification(title: 'x', body: 'y'),
          isFalse);
      // قرار طلب ميزة وتعديل النقاط وقفل المجموعة مرفوضون
      // (مفيش manageFeatures ولا controlUsers)
      expect(await store.decideFeatureRequest('x', approve: true), isFalse);
      expect(await store.adjustPoints('ahmed', 5, 'اختبار'), isFalse);
      expect(await store.setGroupPassword('c_global', '1234'), isFalse);
      // الرد على التذاكر مسموح (replyTickets ممنوحة)
      expect(
          canReplyToTickets(
              store.effectiveRole, store.activePermissions),
          isTrue);
    });

    test('إلغاء التصريح بيقفل الجلسة الشغالة، والكود الغلط مرفوض',
        () async {
      final store = await storeWithGrant();
      expect(await store.redeemAccessGrant('GRANT-غلط'), 'invalid');
      // الإلغاء محتاج المالك
      store.currentUserId = AppConstants.meId;
      final grant = store.accessGrants.first;
      expect(await store.revokeAccessGrant(grant.id), isTrue);
      store.currentUserId = 'ahmed';
      expect(store.isGrantSession, isFalse);
      expect(store.canAccessAdminPanel, isFalse);
      expect(await store.redeemAccessGrant(grant.code), 'revoked');
    });

    test('الخروج بينهي جلسة التصريح', () async {
      final store = await storeWithGrant();
      expect(store.isGrantSession, isTrue);
      await store.logout();
      expect(store.isGrantSession, isFalse);
      expect(store.activeGrantId, isNull);
    });

    test('التصريح المنتهي مدته غير صالح (نموذج)', () {
      final expired = AdminAccessGrant(
        id: 'g1',
        code: 'GRANT-X',
        permissions: {Permissions.replyTickets: true},
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
        createdBy: 'mahmoud',
      );
      expect(expired.isExpired, isTrue);
      expect(expired.isUsable, isFalse);
      final forever = AdminAccessGrant(
        id: 'g2',
        code: 'GRANT-Y',
        permissions: {Permissions.replyTickets: true},
        createdBy: 'mahmoud',
      );
      expect(forever.isExpired, isFalse);
      expect(forever.isUsable, isTrue);
      expect(forever.validityLabel, contains('علطول'));
    });

    test('التصاريح بتتحفظ في النسخة الاحتياطية وبيترجع', () async {
      final store = await ownerStore();
      final code = await store.createAccessGrant(
        permissions: {Permissions.replyTickets: true},
      );
      final backup = store.exportBackupJson();
      SharedPreferences.setMockInitialValues({});
      final fresh = ChatStore(demoSeed: true);
      await fresh.load();
      expect(await fresh.restoreFromBackup(backup), isTrue);
      expect(fresh.accessGrants.length, 1);
      expect(fresh.accessGrants.first.code, code);
    });

    test('صاحب تصريح البث يقدر يبعت إشعار موجَّه', () async {
      final store = await storeWithGrant(
          permissions: {Permissions.broadcast: true});
      expect(
          await store.sendNotification(
              title: 'تنبيه', body: 'رسالة', targetUserId: 'sara'),
          isTrue);
    });

    testWidgets('قسم التصاريح ظاهر في تبويب الدعوات للمالك',
        (tester) async {
      final store = await ownerStore();
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('الدعوات').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('الدعوات').first);
      await tester.pumpAndSettle();
      for (var i = 0;
          i < 10 &&
              find.text('🔑 تصاريح دخول مؤقتة للوحة').evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(find.text('🔑 تصاريح دخول مؤقتة للوحة'), findsOneWidget);
      expect(find.text('توليد تصريح جديد'), findsOneWidget);
    });

    testWidgets('أسماء صلاحيات التصريح باينة في الوضع الفاتح',
        (tester) async {
      // انحدار: لون نص الـ FilterChip غير المختار كان أبيض ثابت —
      // فأسماء الصلاحيات كانت مخفية تماماً على الكارت الفاتح.
      final store = await ownerStore();
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('الدعوات').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('الدعوات').first);
      await tester.pumpAndSettle();
      for (var i = 0;
          i < 10 &&
              find.text('🔑 تصاريح دخول مؤقتة للوحة').evaluate().isEmpty;
          i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      final chips = find.byType(FilterChip).evaluate();
      expect(chips, isNotEmpty);
      for (final e in chips) {
        final chip = e.widget as FilterChip;
        if (chip.selected) continue;
        expect(chip.labelStyle?.color, isNot(Colors.white),
            reason: 'اسم صلاحية غير مختارة بلون أبيض = مخفي في الوضع الفاتح');
      }
    });

    testWidgets('جلسة التصريح: البانر ظاهر والتبويبات المقفولة مخفية',
        (tester) async {
      final store = await storeWithGrant();
      await tester.pumpWidget(MaterialApp(home: AdminScreen(store: store)));
      await tester.pumpAndSettle();
      expect(find.text('دخول مؤقت بتصريح 🔑'), findsOneWidget);
      // التبويبات المسموحة ظاهرة في الداشبورد
      expect(find.text('التذاكر'), findsOneWidget);
      expect(find.text('البلاغات'), findsOneWidget);
      // التبويبات المقفولة مش ظاهرة أصلاً
      expect(find.text('الإعدادات'), findsNothing);
      expect(find.text('المستخدمون'), findsNothing);
      expect(find.text('المزايا'), findsNothing);
    });
  });

  group('v1.3.2: التحويل والذكاء الاصطناعي والشارات', () {
    test('المساعد بيحوّل لأي صيغة بتطلب الأدمن (مش بس "كلّم الأدمن")', () {
      for (final phrase in [
        'لسه محتاج الادمن',
        'محتاج الأدمن',
        'عايز الادمن',
        'عاوز الادمن',
        'كلم الأدمن',
        'حولني لحد',
        'عايز حد يرد',
      ]) {
        expect(SupportAi.answer(phrase).escalate, isTrue,
            reason: 'المفروض يحوّل: $phrase');
      }
      // سؤال عادي عن كلمة السر بيجاوب من غير تحويل.
      final pw = SupportAi.answer('نسيت كلمة السر');
      expect(pw.escalate, isFalse);
      expect(pw.solved, isTrue);
    });

    test('التحويل للمالك: رسالة تحويل + بانر بالاسم + إشعارات', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      // أحمد ينشئ تذكرة.
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicket('طلب ميزة', 'عايز أبعت صور');
      // المالك يحوّلها لنفسه (قبل كده كان مرفوض).
      store.currentUserId = 'me';
      expect(await store.assignTicket(ticket.id, 'me'), isTrue);
      expect(ticket.assignedToId, 'me');
      expect(ticket.assignedToName, contains('محمود'));
      expect(ticket.assignedAt, isNotNull);
      expect(ticket.waitsForAssigneeReply, isTrue);
      expect(
          ticket.messages.any((m) => m.text.contains('تم تحويل التذكرة إلى')),
          isTrue);
      // رسالة التحويل مش بتفتح الكتابة للمستخدم (لسه مستني رد إنسان).
      expect(ticket.userWaitsForStaffReply, isTrue);
      // إشعار للمحوَّل إليه (المالك) + إشعار لصاحب التذكرة باسمه.
      final toOwner = store.notifications
          .where((n) => n.targetUserId == 'me' && n.targetId == ticket.id);
      expect(toOwner.any((n) => n.title.contains('محوّلة إليك')), isTrue);
      final toUser = store.notifications
          .where((n) => n.targetUserId == 'ahmed' && n.targetId == ticket.id);
      expect(toUser.any((n) => n.title.contains('اتحولت إلى')), isTrue);
      // رد المالك بيقفل بانر «في انتظار الرد» وبيفتح الكتابة لأحمد.
      expect(await store.replyToTicket(ticket.id, 'تمام، هفعّلها لك'),
          isTrue);
      expect(ticket.waitsForAssigneeReply, isFalse);
      expect(ticket.userWaitsForStaffReply, isFalse);
    });

    test('قفل التذكرة بسبب بيوصل للمستخدم مع السبب', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicket('مشكلة', 'التطبيق بيهنج');
      store.currentUserId = 'me';
      await store.setModeratorPermission(
          'sara', Permissions.replyTickets, true);
      store.currentUserId = 'sara';
      expect(
          await store.closeTicket(ticket.id, reason: 'اتحلت من الدعم ✅'),
          isTrue);
      expect(ticket.closeReason, 'اتحلت من الدعم ✅');
      expect(ticket.status, TicketStatus.closed);
      store.currentUserId = 'ahmed';
      final notif = store.notificationsForMe.firstWhere((n) =>
          n.targetId == ticket.id && n.title.contains('تم إغلاق'));
      expect(notif.body, contains('اتحلت من الدعم'));
    });

    test('قفل محادثة التذكرة بيمنع المستخدم والفتح بيرجّعها', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicket('مشكلة', 'التطبيق بيهنج');
      store.currentUserId = 'me';
      await store.setModeratorPermission(
          'sara', Permissions.replyTickets, true);
      store.currentUserId = 'sara';
      expect(await store.replyToTicket(ticket.id, 'أهلاً بيك'), isTrue);
      // الدعم يقفل المحادثة على المستخدم.
      expect(await store.setTicketChatLocked(ticket.id, true), isTrue);
      expect(ticket.chatLockedForUser, isTrue);
      store.currentUserId = 'ahmed';
      expect(await store.replyAsUser(ticket.id, 'لسه عندي سؤال'), isFalse);
      // الدعم يفتحها تاني.
      store.currentUserId = 'sara';
      expect(await store.setTicketChatLocked(ticket.id, false), isTrue);
      store.currentUserId = 'ahmed';
      expect(await store.replyAsUser(ticket.id, 'لسه عندي سؤال'), isTrue);
    });

    test('رد المستخدم على التذكرة بيوصل للطاقم كإشعار', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicket('مشكلة', 'التطبيق بيهنج');
      store.currentUserId = 'me';
      await store.setModeratorPermission(
          'sara', Permissions.replyTickets, true);
      store.currentUserId = 'sara';
      expect(await store.replyToTicket(ticket.id, 'جرب تقفل وتفتح'), isTrue);
      store.currentUserId = 'ahmed';
      expect(await store.replyAsUser(ticket.id, 'تمام، اتحلت'), isTrue);
      // إشعار للطاقم (إشعارات الإدارة) إن المستخدم رد.
      store.currentUserId = 'sara';
      final staffNotif = store.staffNotificationsForMe.where((n) =>
          n.targetId == ticket.id && n.title.contains('رد على التذكرة'));
      expect(staffNotif.isNotEmpty, isTrue);
    });

    test('تحويل المساعد الذكي بيوصّل إشعار للطاقم كمان', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'ahmed';
      final ticket = await store.createTicketFromAi(
        title: 'نسيت كلمة السر',
        summary: 'ملخص: نسيت كلمة السر',
        transcript: [
          {'from': 'user', 'text': 'نسيت كلمة السر'},
        ],
      );
      expect(ticket.status, TicketStatus.waitingAdmin);
      final staffNotif = store.notifications
          .where((n) => n.targetId == ticket.id && n.category == 'staff');
      expect(staffNotif.isNotEmpty, isTrue);
      // المستخدم بيستنى رد الدعم ولسه مقدرش يبعت تاني.
      expect(ticket.userWaitsForStaffReply, isTrue);
    });

    test('الشارة بتفتح مزاياها حتى لو الميزة مقفولة عامة', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'me';
      await store.grantBadge('ahmed', 'b_gold');
      // الأدمن قفل إنشاء المجموعات على الكل — والشارة الذهبية
      // بتفتحها لحاملها، لكن شارة «قديم العضوية» (اللي عند عمر)
      // مبتفتحهاش.
      await store.setGlobalFeature(AppConstants.featureGroups, false);
      final ahmed = store.userById('ahmed');
      expect(store.hasFeature(ahmed, AppConstants.featureGroups), isTrue);
      // اللي معندوش شارة بتفتح الميزة لسه مقفولة عليه.
      final omar = store.userById('omar');
      expect(store.hasFeature(omar, AppConstants.featureGroups), isFalse);
    });

    test('إشعار الشارة بيوصل للمستهدف حتى لو الحالي قافل الإشعارات',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'me';
      await store.setNotificationsEnabled(false);
      await store.grantBadge('ahmed', 'b_gold');
      final badgeNotif = store.notifications
          .where((n) => n.targetUserId == 'ahmed' && n.kind == 'badge');
      expect(badgeNotif.isNotEmpty, isTrue);
      expect(badgeNotif.first.title, contains('الذهبي'));
    });

    test('حقول التذكرة الجديدة بتتحفظ وتترجع من JSON', () {
      final t = SupportTicket(
        id: 't1',
        userId: 'ahmed',
        userName: 'أحمد',
        title: 'اختبار',
        createdAt: DateTime(2026, 11, 28),
        closeReason: 'اتحلت',
        chatLockedForUser: true,
        assignedAt: DateTime(2026, 11, 28, 10),
      );
      final back = SupportTicket.fromJson(t.toJson());
      expect(back.closeReason, 'اتحلت');
      expect(back.chatLockedForUser, isTrue);
      expect(back.assignedAt, DateTime(2026, 11, 28, 10));
    });

  });

  group('الوسائط الحقيقية من غير Storage (v1.4.1)', () {
    Future<ChatStore> loggedInStore(String username, String password) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: username, password: password), 'ok');
      return store;
    }

    test('ChatMessage بتحفظ mediaUrl ومدة الصوت في JSON وترجعها', () {
      final msg = ChatMessage(
        id: 'm1',
        senderId: 'ahmed',
        text: 'صورة',
        time: DateTime(2026, 11, 29, 14, 0),
        type: MessageType.image,
        mediaUrl: 'data:image/jpeg;base64,AAAA',
        mediaDurationSec: 12,
      );
      final back = ChatMessage.fromJson(msg.toJson());
      expect(back.mediaUrl, 'data:image/jpeg;base64,AAAA');
      expect(back.mediaDurationSec, 12);
      // رسالة قديمة من غير ميديا: الحقلين null.
      final old = ChatMessage.fromJson(ChatMessage(
        id: 'm2',
        senderId: 'ahmed',
        text: 'أهلاً',
        time: DateTime(2026, 11, 29, 14, 0),
      ).toJson());
      expect(old.mediaUrl, isNull);
      expect(old.mediaDurationSec, isNull);
    });

    test('إرسال صورة ببايتات صغيرة بيتخزّن data URL (من غير Storage)', () async {
      final store = await loggedInStore('ahmed', '123456');
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      final before = global.messages.length;
      final result = await store.sendMessage(
        conversationId: global.id,
        text: 'صورة',
        type: MessageType.image,
        mediaBytes: Uint8List.fromList(List<int>.generate(100, (i) => i % 256)),
        mediaContentType: 'image/jpeg',
      );
      expect(result, SendResult.ok);
      expect(global.messages.length, before + 1);
      final sent = global.messages.last;
      expect(sent.type, MessageType.image);
      expect(sent.mediaUrl, startsWith('data:image/jpeg;base64,'));
    });

    test('إرسال رسالة صوتية بيحفظ المدة و data URL', () async {
      final store = await loggedInStore('mahmoud', 'admin123');
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      final result = await store.sendMessage(
        conversationId: global.id,
        text: 'رسالة صوتية',
        type: MessageType.voice,
        mediaBytes: Uint8List.fromList(List<int>.generate(50, (i) => i % 256)),
        mediaContentType: 'audio/webm',
        mediaDurationSec: 12,
      );
      expect(result, SendResult.ok);
      final sent = global.messages.last;
      expect(sent.type, MessageType.voice);
      expect(sent.mediaUrl, startsWith('data:audio/webm;base64,'));
      expect(sent.mediaDurationSec, 12);
    });

    test('ملف أكبر من الحد بيترفض (mediaTooBig) ومفيش رسالة بتتبعت', () async {
      final store = await loggedInStore('mahmoud', 'admin123');
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      final before = global.messages.length;
      final result = await store.sendMessage(
        conversationId: global.id,
        text: 'صورة',
        type: MessageType.image,
        mediaBytes: Uint8List(701 * 1024),
        mediaContentType: 'image/jpeg',
      );
      expect(result, SendResult.mediaTooBig);
      expect(global.messages.length, before);
    });

    test('إرسال صورة من غير بايتات بيشتغل زي قبل كده (mediaUrl null)', () async {
      final store = await loggedInStore('ahmed', '123456');
      final global = store.conversations.firstWhere((c) => c.isGlobal);
      final result = await store.sendMessage(
        conversationId: global.id,
        text: 'صورة',
        type: MessageType.image,
      );
      expect(result, SendResult.ok);
      expect(global.messages.last.mediaUrl, isNull);
    });
  });

  group('إصلاحات v1.4.2 — الرد الوهمي والفشل الصامت', () {
    Future<ChatStore> loggedInStore(String username, String password) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: username, password: password), 'ok');
      return store;
    }

    test('مفيش رد تلقائي وهمي في الشات الخاص (v1.4.2)', () async {
      final store = await loggedInStore('mahmoud', 'admin123');
      final dm = store.conversations.firstWhere(
        (c) => !c.isGroup && !c.isGlobal && c.memberIds.contains('ahmed'),
      );
      final before = dm.messages.length;
      final result = await store.sendMessage(
        conversationId: dm.id,
        text: 'اختبار بدون رد تلقائي',
      );
      expect(result, SendResult.ok);
      // الرد الوهمي القديم كان بييجي بعد ثانيتين — استنى 3 ثواني وتأكد
      // إن مفيش غير رسالتي أنا، ومفيش رسالة منسوبة لأحمد.
      await Future.delayed(const Duration(seconds: 3));
      expect(dm.messages.length, before + 1);
      expect(dm.messages.last.senderId, store.currentUserId);
    });

    test('إرسال لمحادثة مش موجودة بيرجع failed من غير استثناء', () async {
      final store = await loggedInStore('mahmoud', 'admin123');
      final result = await store.sendMessage(
        conversationId: 'no-such-conversation',
        text: 'رسالة ضايعة',
      );
      expect(result, SendResult.failed);
    });
  });


  group('إصلاح الدخول v1.4.4 — دمج المستخدمين قبل الدخول', () {
    test('mergePublicUsers: السحابة مصدر الاسم والدور، والباسورد المحلي بيتحفظ', () {
      final merged = CloudSync.mergePublicUsers(
        [
          {'id': 'me', 'username': 'mahmoud', 'name': 'محمود', 'password': 'admin123'},
          {'id': 'u_old', 'username': 'gone', 'name': 'راح', 'password': '123456'},
        ],
        [
          {'id': 'me', 'username': 'mahmoud', 'name': 'محمود', 'password': ''},
          {'id': 'u1', 'username': 'mosta6', 'name': 'Sara Test', 'password': ''},
        ],
      );
      expect(merged.length, 2);
      // السحابة هي المصدر: المستخدم اللي اتمسح منها مش في النتيجة.
      expect(merged.map((e) => e['id']), ['me', 'u1']);
      // باسورد محمود المحلي اتحفظ (عشان الأوفلاين لنفس الجهاز).
      expect(merged[0]['password'], 'admin123');
      // مستخدم جديد من السحابة: باسورد فاضي (مش موجودة أصلاً).
      expect(merged[1]['password'], '');
      expect(merged[1]['name'], 'Sara Test');
    });

    test('mergePublicUsers: مستخدم محلي لسه ما اترفعش بيتساب (v1.4.7+27)', () {
      final local = [
        {'id': 'me', 'username': 'mahmoud', 'name': 'محمود'},
        {'id': 'u_new', 'username': 'newbie', 'name': 'جديد'},
      ];
      final cloud = [
        {'id': 'me', 'username': 'mahmoud', 'name': 'محمود'},
      ];
      // من غير إذن صريح: المحلي اللي مش في السحابة بيتساب ممسوح.
      expect(
        CloudSync.mergePublicUsers(local, cloud).map((e) => e['id']),
        ['me'],
      );
      // لو اتدخل باسمه على الجهاز ده (تسجيل أوفلاين): بيتساب.
      final kept = CloudSync.mergePublicUsers(
        local,
        cloud,
        keepLocalOnlyIds: {'u_new'},
      );
      expect(kept.map((e) => e['id']), ['me', 'u_new']);
    });
  });

  group('خصوصية المحادثات (v1.4.3) — الفلتر على أطراف المحادثة بس', () {
    test('محادثة خاصة مش بتاعتي مخفية، وبتاعتي ظاهرة', () {
      final dmMine = {
        'id': 'c1',
        'isGlobal': false,
        'memberIds': ['layla', 'mosta1'],
      };
      final dmOthers = {
        'id': 'c2',
        'isGlobal': false,
        'memberIds': ['mosta1', 'mosta2'],
      };
      final groupMine = {
        'id': 'c3',
        'isGlobal': false,
        'memberIds': ['layla', 'x'],
      };
      final groupOthers = {
        'id': 'c4',
        'isGlobal': false,
        'memberIds': ['a', 'b'],
      };
      final global = {
        'id': 'c_global',
        'isGlobal': true,
        'memberIds': ['me'],
      };
      // مستخدم عادي: بتاعته بس + العالمي.
      expect(CloudSync.isConversationVisibleTo(dmMine, 'layla', false),
          isTrue);
      expect(CloudSync.isConversationVisibleTo(dmOthers, 'layla', false),
          isFalse);
      expect(CloudSync.isConversationVisibleTo(groupMine, 'layla', false),
          isTrue);
      expect(CloudSync.isConversationVisibleTo(groupOthers, 'layla', false),
          isFalse);
      expect(CloudSync.isConversationVisibleTo(global, 'layla', false),
          isTrue);
      // الطاقم (أرشيف الأدمن) يشوف كل حاجة.
      expect(CloudSync.isConversationVisibleTo(dmOthers, 'layla', true),
          isTrue);
      // من غير جلسة: العالمي بس.
      expect(CloudSync.isConversationVisibleTo(dmOthers, null, false),
          isFalse);
      expect(CloudSync.isConversationVisibleTo(global, null, false),
          isTrue);
      expect(CloudSync.isConversationVisibleTo(dmOthers, '', false),
          isFalse);
    });
  });


  group('مستندات ناقصة من الكونسول مبتكسّرش التشغيل (v1.4.6)', () {
    test('مستخدم من الكونسول من غير id بيتحلل من غير رمية', () {
      // دي بالظبط خريطة مستند mosta6 اللي اتعمل من الكونسول:
      // من غير 'id' — قبل الإصلاح كانت بتفرّغ شاشة التطبيق.
      final u = ChatUser.fromJson({
        'username': 'mosta6',
        'name': 'Sara Test',
        'role': 'user',
        'memberNumber': '#1008',
        'bio': 'عضو جديد',
        'isOnline': false,
      });
      expect(u.id, '');
      expect(u.name, 'Sara Test');
      expect(u.memberNumber, '#1008');
    });

    test('مستخدم كامل بيتحلل عادي', () {
      final u = ChatUser.fromJson({
        'id': 'u_1',
        'username': 'mosta6',
        'name': 'Sara Test',
        'role': 'user',
        'memberNumber': '#1008',
      });
      expect(u.id, 'u_1');
      expect(u.username, 'mosta6');
    });

    test('محادثة ورسالة وكود دعوة ناقصين بيتحللوا من غير رمية', () {
      final c = Conversation.fromJson({
        'id': 'c1',
        'title': 'جروب اختبار',
      });
      expect(c.id, 'c1');
      expect(c.memberIds, isEmpty);
      expect(c.messages, isEmpty);

      final m = ChatMessage.fromJson({
        'id': 'm1',
        'senderId': 'u_1',
        'text': 'أهلاً',
      });
      expect(m.id, 'm1');
      expect(m.text, 'أهلاً');

      final code = InviteCode.fromJson({'code': 'ABC-123'});
      expect(code.code, 'ABC-123');
      expect(code.id, '');
    });

    test('mergePublicUsers مبيكسرش على مستخدم من غير id', () {
      final merged = CloudSync.mergePublicUsers([], [
        {'username': 'mosta6', 'name': 'Sara Test', 'role': 'user'},
      ]);
      expect(merged.length, 1);
      // والـ fromJson المتسامح بيحوّله لكائن سليم (مع id فاضي).
      expect(ChatUser.fromJson(merged.first).name, 'Sara Test');
    });
  });

  group('الجروبات + إصلاح الدمج (v1.4.7)', () {
    test('GroupDirectoryEntry: تحويل JSON متسامح ذهاب ورجوع', () {
      final e = GroupDirectoryEntry.fromJson({'convId': 'c_9'});
      expect(e.convId, 'c_9');
      expect(e.title, '');
      expect(e.memberCount, 0);
      expect(e.isLocked, false);
      final back = GroupDirectoryEntry.fromJson(e.toJson());
      expect(back.convId, 'c_9');
      expect(back.toJson()['id'], 'c_9'); // معرّف المستند = convId
    });

    test('mergeEntityLists: كيان اتمسح من السحابة ميرجعش تاني', () {
      final base = [
        {'id': 'a', 'name': 'A'},
        {'id': 'b', 'name': 'B'},
      ];
      final local = [
        {'id': 'a', 'name': 'A'},
        {'id': 'b', 'name': 'B'},
        {'id': 'c', 'name': 'C'}, // جديد محلي لسه ما اترفعش
      ];
      final remote = [
        {'id': 'a', 'name': 'A'},
      ]; // 'b' اتمسح من جهاز تاني
      final out = ChatStore.mergeEntityLists(base, local, remote);
      final ids = out.map((e) => (e as Map)['id']).toList();
      expect(ids, contains('a'));
      expect(ids, isNot(contains('b'))); // ممسوح — ميرجعش
      expect(ids, contains('c')); // جديد محلي — يفضل
    });

    test('mergeEntityLists: تعديل محلي يفضل على نسخة السحابة', () {
      final base = [
        {'id': 'a', 'name': 'A'},
      ];
      final local = [
        {'id': 'a', 'name': 'A-new'},
      ];
      final remote = [
        {'id': 'a', 'name': 'A'},
      ];
      final out = ChatStore.mergeEntityLists(base, local, remote);
      expect((out.first as Map)['name'], 'A-new');
    });

    test('createGroup بيضيف مدخل في دليل الجروبات', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      final conv = await store.createGroup('جروب الاختبار', []);
      expect(conv, isNotNull);
      final entry =
          store.groupDirectory.where((e) => e.convId == conv!.id).firstOrNull;
      expect(entry, isNotNull);
      expect(entry!.title, 'جروب الاختبار');
      expect(entry.memberCount, 1); // المنشئ بس
      expect(entry.isLocked, false);
      expect(entry.createdBy, store.currentUserId);
    });

    test('setGroupPassword بيزامن حالة القفل مع الدليل', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      final conv = await store.createGroup('جروب مقفول', []);
      expect(conv, isNotNull);
      await store.setGroupPassword(conv!.id, 'secret123');
      final entry =
          store.groupDirectory.where((e) => e.convId == conv.id).firstOrNull;
      expect(entry, isNotNull);
      expect(entry!.isLocked, true);
      await store.setGroupPassword(conv.id, '');
      expect(
          store.groupDirectory
              .where((e) => e.convId == conv.id)
              .firstOrNull!
              .isLocked,
          false);
    });

    test('joinGroup: عضو أصلاً بيرجع alreadyMember من غير شبكة', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      final conv = await store.createGroup('جروب الأعضاء', []);
      expect(conv, isNotNull);
      final result = await store.joinGroup(conv!.id, '');
      expect(result, JoinGroupResult.alreadyMember);
    });

    test('leaveGroup: بيرفض الشات العالمي والشات الخاص', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.leaveGroup('c_global'), false);
      // شات خاص من بيانات العرض (أول محادثة مش جروب).
      final dm = store.conversations.where((c) => !c.isGroup).firstOrNull;
      if (dm != null) {
        expect(await store.leaveGroup(dm.id), false);
      }
    });
  });


  group('الأمان والتشغيل (v1.4.7)', () {
    test('boot() بيخلص من غير ما يعلّق وبيقفل التحميل', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      expect(store.isLoading, isTrue);
      await store.boot();
      expect(store.isLoading, isFalse);
      // v1.4.7+27: التحميل خلص (من السحابة أو الكاش) — أي خطأ
      // بوت مؤقت بيتمسح، والبانر ميفضلش يظهر.
      expect(store.bootError, isNull);
      expect(store.bootSlow, isFalse);
    });

    test('register بيفحص الكود المكتوب حتى لو الدعوة مش إجبارية', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.inviteRequired = false;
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
      // كود غلط مكتوب: بيتقفل التسجيل مش بيتجاهل الكود في صمت.
      expect(
        await store.register(
          name: 'مستخدم تجريبي',
          username: 'testinvite1',
          password: '123456',
          confirmPassword: '123456',
          inviteCode: 'CHAT-BAD',
        ),
        contains('كود الدعوة'),
      );
      // كود صح مكتوب: بيتقبل وبتتفتح مزاياه.
      expect(
        await store.register(
          name: 'مستخدم تجريبي',
          username: 'testinvite1',
          password: '123456',
          confirmPassword: '123456',
          inviteCode: 'CHAT-TEST',
        ),
        isNull,
      );
      final u = store.users.firstWhere((x) => x.username == 'testinvite1');
      expect(u.joinedViaInvite, isTrue);
      expect(u.inviteCodeUsed, 'CHAT-TEST');
      expect(store.hasFeature(u, 'sendImages'), isTrue);
    });

    test('الباسوردات مش بتتحفظ في النسخة المحلية ولا الاحتياطية', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'ahmed', password: '123456'), 'ok');
      final json =
          jsonDecode(store.exportBackupJson()) as Map<String, dynamic>;
      final usersJson = json['users'] as List;
      final ahmedJson = usersJson
          .firstWhere((u) => (u as Map)['username'] == 'ahmed') as Map;
      expect(ahmedJson['password'], '');
      // والنسخة المحلية نفسها (اللي بتروح localStorage) برضه فاضية.
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(
          prefs.getString(AppConstants.storageKey)!) as Map<String, dynamic>;
      final savedUsers = saved['users'] as List;
      final savedAhmed = savedUsers
          .firstWhere((u) => (u as Map)['username'] == 'ahmed') as Map;
      expect(savedAhmed['password'], '');
      // بس الدخول الأوفلاين لسه شغال من نسخة الجهاز.
      expect(store.localPasswords['ahmed'], '123456');
    });

    test('changeAccountPassword بيتحقق من القديمة وبيحدّث الجديدة',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'ahmed', password: '123456'), 'ok');
      expect(await store.changeAccountPassword('غلط', '654321'), isFalse);
      expect(await store.changeAccountPassword('123456', '654321'), isTrue);
      expect(store.me.password, '654321');
      expect(store.localPasswords['ahmed'], '654321');
    });

    test('removeGroupMember بيرفض العالمي والغير عضو ونفسه', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(
          await store.login(username: 'mahmoud', password: 'admin123'), 'ok');
      expect(await store.removeGroupMember('c_global', 'ahmed'), isFalse);
      final group = await store.createGroup('جروب الإزالة', ['ahmed']);
      expect(group, isNotNull);
      expect(await store.removeGroupMember(group!.id, 'sara'), isFalse);
      expect(await store.removeGroupMember(group.id, store.currentUserId),
          isFalse);
    });
  });

group('الأدوار والمزايا والرسايل الإجبارية (v1.4.7+26)', () {
    Future<ChatStore> ownerStore() async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      return store;
    }

    test('المودريتور ممنوع من اللوحة افتراضياً، والمالك يمنح ويسحب الإذن',
        () async {
      final store = await ownerStore();
      // سارة مشرفة في البيانات التجريبية — من غير إذن.
      expect(store.userById('sara').role, UserRole.moderator);
      expect(store.userById('sara').panelAccess, isFalse);
      store.currentUserId = 'sara';
      expect(store.canAccessAdminPanel, isFalse);
      // المالك يمنح الإذن.
      store.currentUserId = 'me';
      expect(await store.setPanelAccess('sara', true), isTrue);
      store.currentUserId = 'sara';
      expect(store.canAccessAdminPanel, isTrue);
      // المالك يسحب الإذن — بيتقفل فوراً.
      store.currentUserId = 'me';
      expect(await store.setPanelAccess('sara', false), isTrue);
      store.currentUserId = 'sara';
      expect(store.canAccessAdminPanel, isFalse);
    });

    test('صلاحية فردية: المودريتور يحظر بس لو المالك مدّيه صلاحية الحظر',
        () async {
      final store = await ownerStore();
      expect(await store.setPanelAccess('sara', true), isTrue);
      // من غير صلاحية الحظر: الحظر مرفوض.
      store.currentUserId = 'sara';
      expect(store.hasPerm(Permissions.banUsers), isFalse);
      await store.banUser('omar', reason: 'اختبار');
      expect(store.userById('omar').isBanned, isFalse);
      // المالك يمنح صلاحية الحظر.
      store.currentUserId = 'me';
      expect(
          await store.setModeratorPermission(
              'sara', Permissions.banUsers, true),
          isTrue);
      store.currentUserId = 'sara';
      expect(store.hasPerm(Permissions.banUsers), isTrue);
      expect(store.hasPerm(Permissions.deleteAnyMessage), isFalse);
      await store.banUser('omar', reason: 'اختبار');
      expect(store.userById('omar').isBanned, isTrue);
      // سحب الصلاحية: الحظر التاني مرفوض.
      store.currentUserId = 'me';
      expect(
          await store.setModeratorPermission(
              'sara', Permissions.banUsers, false),
          isTrue);
      store.currentUserId = 'sara';
      await store.banUser('laila', reason: 'اختبار');
      expect(store.userById('laila').isBanned, isFalse);
    });

    test('صلاحيات المودريتور الفردية بتتحفظ في JSON وترجع زي ما هي',
        () async {
      final u = ChatUser(
        id: 'mod1',
        name: 'مشرف اختبار',
        role: UserRole.moderator,
        panelAccess: true,
        modPermissions: {Permissions.banUsers: true},
      );
      final back = ChatUser.fromJson(u.toJson());
      expect(back.panelAccess, isTrue);
      expect(back.modPermissions[Permissions.banUsers], isTrue);
      final plain = ChatUser(id: 'u1', name: 'عادي');
      expect(plain.panelAccess, isFalse);
      expect(plain.modPermissions, isEmpty);
    });

    test('setUserFeature بيحفظ القيمة ويبعت إشعار للمستخدم', () async {
      final store = await ownerStore();
      final ahmed = store.userById('ahmed');
      expect(store.hasFeature(ahmed, AppConstants.featureEphemeral),
          isFalse);
      await store.setUserFeature(
          'ahmed', AppConstants.featureEphemeral, true);
      expect(store.hasFeature(ahmed, AppConstants.featureEphemeral),
          isTrue);
      expect(
          store.notifications
              .any((n) => n.targetUserId == 'ahmed' && n.kind == 'feature'),
          isTrue);
    });

    test('تأكيد الرسالة الإجبارية بيتسجل محلياً ومبيرجعش حتى لو نسخة السحابة من غيره',
        () async {
      final store = await ownerStore();
      await store.sendForcedMessage('رسالة اختبار مهمة');
      store.currentUserId = 'ahmed';
      final fm = store.pendingForcedMessage;
      expect(fm, isNotNull);
      await store.acknowledgeForcedMessage(fm!.id);
      expect(store.pendingForcedMessage, isNull);
      // محاكاة نسخة سحابية قديمة (من غير التأكيد) ترجع تاني:
      fm.acknowledgedBy.remove('ahmed');
      expect(store.pendingForcedMessage, isNull);
      expect(store.readForcedMessageIds.contains(fm.id), isTrue);
    });

  group('تقسيم الوصول الأمني (1.4.8)', () {
    test('toPublicJson بيشيل الباسورد وحقول الوصول الحساسة', () {
      final u = ChatUser(
        id: 'u1',
        name: 'اختبار',
        username: 'test',
        role: UserRole.moderator,
        panelAccess: true,
        modPermissions: {'banUsers': true},
        isBanned: true,
        securityAnswer: 'سري',
        features: {'sendImages': true},
      );
      final pub = u.toPublicJson();
      expect(pub.containsKey('password'), isFalse);
      for (final f in ChatUser.accessFieldNames) {
        expect(pub.containsKey(f), isFalse, reason: f);
      }
      expect(pub['name'], 'اختبار');
      expect(pub['username'], 'test');
    });

    test('toAccessJson فيه الدور والصلاحيات والحظر', () {
      final u = ChatUser(
        id: 'u1',
        name: 'x',
        role: UserRole.moderator,
        panelAccess: true,
        isBanned: true,
        banReason: 'سوء سلوك',
      );
      final a = u.toAccessJson();
      expect(a['role'], 'moderator');
      expect(a['panelAccess'], isTrue);
      expect(a['isBanned'], isTrue);
      expect(a['banReason'], 'سوء سلوك');
    });

    test('applyAccessJson بيطبّق سجل الوصول وبيتجاهل مستند users', () {
      final u = ChatUser(id: 'u1', name: 'x', role: UserRole.superAdmin);
      // مستند users مزوّر بدور مالك + سجل وصول بدور عادي → العادي هو اللي يتاخد.
      u.applyAccessJson({'role': 'user', 'panelAccess': false});
      expect(u.role, UserRole.user);
      expect(u.panelAccess, isFalse);
    });

    test('applyAccessJson بخريطة فاضية بيسيب القيم زي ما هي (كاش قديم)', () {
      final u = ChatUser(id: 'u1', name: 'x', role: UserRole.moderator);
      u.applyAccessJson({});
      expect(u.role, UserRole.moderator);
    });

    test('التحميل: دور مزوّر في مستند users بيتجاهل لما فيه سجل وصول', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(AppConstants.storageKey)!;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      // زوّر دور ahmed في مستند users (كأنه كتب role=superAdmin بنفسه):
      final usersJson = data['users'] as List;
      final ahmedJson = usersJson
          .firstWhere((u) => (u as Map)['id'] == 'ahmed') as Map<String, dynamic>;
      ahmedJson['role'] = 'superAdmin';
      // سجل الوصول الحقيقي بيقول: مستخدم عادي.
      data['userAccess'] = [
        {'id': 'ahmed', 'role': 'user', 'panelAccess': false},
      ];
      await prefs.setString(AppConstants.storageKey, jsonEncode(data));
      final store2 = ChatStore(demoSeed: false);
      await store2.load();
      expect(store2.userById('ahmed').role, UserRole.user);
    });
  });

  group('البروفايلات العامة (1.4.9)', () {
    test('toProfileJson فيه الـ 14 حقل العام بس (joinedAt بقى عام في 1.5.3+37)', () {
      final u = ChatUser(
        id: 'u1',
        name: 'اختبار',
        username: 'test',
        role: UserRole.moderator,
        securityAnswer: 'سري',
        authUid: 'uid-xyz',
        lastSeenAt: DateTime(2026, 11, 29),
        points: 99,
      );
      u.blockedChatWithIds.add('u2');
      final p = u.toProfileJson();
      expect(p.keys.toSet(), ChatUser.profileFieldNames);
      expect(p['name'], 'اختبار');
      expect(p.containsKey('lastSeenAt'), isFalse);
      expect(p.containsKey('blockedChatWithIds'), isFalse);
      expect(p.containsKey('points'), isFalse);
      expect(p.containsKey('authUid'), isFalse);
      expect(p.containsKey('role'), isFalse);
    });

    test('التحميل: الدليل من publicProfiles والمستند الخاص بيركّب الحقول الخاصة',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      expect(await store.login(username: 'mahmoud', password: 'admin123'),
          'ok');
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(AppConstants.storageKey)!;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      // الدليل العام: أحمد ومحمود بس (من غير أي حقل خاص).
      data['publicProfiles'] = [
        {
          'id': 'ahmed', 'name': 'أحمد', 'username': 'ahmed',
          'memberNumber': '#1002', 'isOnline': true, 'bio': '',
          'isVerified': false, 'badgeIds': [], 'avatarColorValue': 0,
          'avatarFrame': '', 'whoCanSeePhoto': 'everyone',
          'whoCanSeeStatus': 'everyone', 'whoCanSeeLastSeen': 'everyone',
        },
        {
          'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
          'memberNumber': '#1001', 'isOnline': true, 'bio': '',
          'isVerified': true, 'badgeIds': [], 'avatarColorValue': 0,
          'avatarFrame': '', 'whoCanSeePhoto': 'everyone',
          'whoCanSeeStatus': 'everyone', 'whoCanSeeLastSeen': 'everyone',
        },
      ];
      // المستند الخاص بتاعي أنا بس (فيه قوايم الحظر والنقاط).
      data['users'] = [
        {
          'id': 'me', 'name': 'محمود', 'username': 'mahmoud',
          'memberNumber': '#1001', 'blockedChatWithIds': ['ahmed'],
          'points': 42, 'authUid': 'uid-me',
        },
      ];
      data['userAccess'] = [
        {'id': 'me', 'role': 'superAdmin', 'panelAccess': true},
        {'id': 'ahmed', 'role': 'user'},
      ];
      await prefs.setString(AppConstants.storageKey, jsonEncode(data));
      final store2 = ChatStore(demoSeed: false);
      await store2.load();
      expect(store2.users.length, 2);
      expect(store2.userById('ahmed').name, 'أحمد');
      expect(store2.userById('ahmed').role, UserRole.user);
      expect(store2.userById('ahmed').blockedChatWithIds, isEmpty);
      expect(store2.userById('me').blockedChatWithIds, contains('ahmed'));
      expect(store2.userById('me').points, 42);
      expect(store2.userById('me').role, UserRole.superAdmin);
    });
  });

    test('تفعيل الصيانة مرتين مبيعملش أي رسالة إجبارية (1.5.3+38)', () async {
      final store = await ownerStore();
      await store.setMaintenance(true);
      await store.setMaintenance(true);
      // الصيانة سويتش من الحالة بس — مفيش مستند forcedMessage أصلاً.
      final warns = store.forcedMessages
          .where((f) => f.text.startsWith('⚠️ تنبيه: التطبيق هيدخل'))
          .toList();
      expect(warns.length, 0);
      expect(store.maintenanceMode, isTrue);
    });
  });

}
