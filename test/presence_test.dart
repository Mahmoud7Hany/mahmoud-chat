// presence_test.dart — اختبارات منطق الحضور (متصل/غير متصل/قديم):
// النبضة كل دقيقتين، والاستنتان بعد 5 دقايق من غير نبضة،
// واحترام خصوصية «مين يشوف آخر ظهور» (بتتغطى في نص النشاط
// عن طريق hidden — نفس اللي بتبعته شاشة البروفايل).
import 'package:flutter_test/flutter_test.dart';

import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';

void main() {
  group('isActuallyOnline — متصل فعلاً ولا أخضر معلّق', () {
    test('نبضة جديدة = متصل', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        isActuallyOnline(
          presenceAt: now.subtract(const Duration(minutes: 2)),
          now: now,
        ),
        isTrue,
      );
    });

    test('نبضة قديمة (أكتر من 5 دقايق) = غير متصل', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        isActuallyOnline(
          presenceAt: now.subtract(const Duration(minutes: 6)),
          now: now,
        ),
        isFalse,
      );
    });

    test('قفل التاب من 7 دقايق = غير متصل — ده عطل +50 الحي', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      // النبضة قديمة → غير متصل، حتى لو العلم القديم لسه
      // مرفوع في السحابة (العلم مبيتقراش خالص).
      expect(
        isActuallyOnline(
          presenceAt: now.subtract(const Duration(minutes: 7)),
          now: now,
        ),
        isFalse,
      );
    });

    test('النبضة على حد الـ 5 دقايق بالظبط لسه متصل', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        isActuallyOnline(
          presenceAt: now.subtract(presenceStaleAfter),
          now: now,
        ),
        isTrue,
      );
    });

    test('نبضة من المستقبل (ساعة الجهاز متقدمة) بتتحسب جديدة', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        isActuallyOnline(
          presenceAt: now.add(const Duration(minutes: 1)),
          now: now,
        ),
        isTrue,
      );
    });

    test('مفيش نبضة أصلاً = غير متصل — العلم القديم مبيتقراش', () {
      // المالك وحسابات قديمة من غير نبضة (عطل +50 الحي):
      // العلم مرفوع من ساعات بس مفيش نبضة → غير متصل.
      expect(isActuallyOnline(presenceAt: null), isFalse);
    });

    test('العلم مرفوع + نبضة قديمة = غير متصل (الحالة المخزنة)', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      final user = ChatUser(
        id: 'u1',
        name: 'اختبار',
        isOnline: true, // العلم القديم — مبيأثّرش على القرار
        presenceAt: now.subtract(const Duration(minutes: 30)),
      );
      expect(isActuallyOnline(presenceAt: user.presenceAt, now: now), isFalse);
    });
  });

  group('shouldSendHeartbeat — بوابة النبضة', () {
    test('في المقدمة ومن غير نبضة سابقة = ابعت', () {
      expect(
        shouldSendHeartbeat(foreground: true, lastBeat: null),
        isTrue,
      );
    });

    test('في الخلفية = متبعتش أبداً', () {
      expect(
        shouldSendHeartbeat(foreground: false, lastBeat: null),
        isFalse,
      );
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        shouldSendHeartbeat(
          foreground: false,
          lastBeat: now.subtract(const Duration(hours: 1)),
          now: now,
        ),
        isFalse,
      );
    });

    test('نبضة من أقل من دقيقتين = متبعتش تاني', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        shouldSendHeartbeat(
          foreground: true,
          lastBeat: now.subtract(const Duration(seconds: 90)),
          now: now,
        ),
        isFalse,
      );
    });

    test('نبضة من دقيقتين أو أكتر = ابعت', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        shouldSendHeartbeat(
          foreground: true,
          lastBeat: now.subtract(presenceHeartbeatInterval),
          now: now,
        ),
        isTrue,
      );
    });
  });

  group('lastActivityLabel — نص «آخر نشاط» بالنبضة', () {
    test('نبضة جديدة = متصل الآن حتى لو lastSeenAt قديم', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        lastActivityLabel(
          lastSeenAt: now.subtract(const Duration(hours: 3)),
          presenceAt: now.subtract(const Duration(minutes: 1)),
          now: now,
        ),
        'متصل الآن 🟢',
      );
    });

    test('نبضة قديمة = آخر ظهور من النبضة مش من آخر رسالة', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        lastActivityLabel(
          presenceAt: now.subtract(const Duration(minutes: 10)),
          lastMessageAt: now.subtract(const Duration(hours: 2)),
          now: now,
        ),
        'من 10 دقيقة',
      );
    });

    test('مفيش نبضة ولا آخر ظهور ولا رسايل = لسه مفيش نشاط', () {
      expect(
        lastActivityLabel(presenceAt: null),
        'لسه مفيش نشاط',
      );
    });

    test('النبضة بتقدّم بالساعات والأيام زي آخر ظهور', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        lastActivityLabel(
          presenceAt: now.subtract(const Duration(hours: 3)),
          now: now,
        ),
        'من 3 ساعة',
      );
      expect(
        lastActivityLabel(
          presenceAt: now.subtract(const Duration(days: 2)),
          now: now,
        ),
        'من 2 يوم',
      );
    });

    test('آخر ظهور مخفي عن اللي بيشوف = مخفي حتى لو متصل', () {
      final now = DateTime(2026, 12, 1, 22, 30);
      expect(
        lastActivityLabel(
          presenceAt: now,
          hidden: true,
          now: now,
        ),
        'مخفي 🔒',
      );
    });
  });

  group('presenceAt في البروفايل العام', () {
    test('toProfileJson فيها presenceAt وfromJson بيرجعها', () {
      final beat = DateTime(2026, 12, 1, 22, 30);
      final user = ChatUser(id: 'u1', name: 'اختبار', presenceAt: beat);
      final json = user.toProfileJson();
      expect(json['presenceAt'], beat.toIso8601String());
      // الحقل العام مسموح في القواعد (create/update).
      expect(ChatUser.profileFieldNames.contains('presenceAt'), isTrue);
      expect(
        ChatUser.profileUpdateFieldNames.contains('presenceAt'),
        isTrue,
      );
      final back = ChatUser.fromJson(json);
      expect(back.presenceAt, beat);
    });

    test('toJson (المستند الخاص) مفيهوش presenceAt — عام بس', () {
      final user = ChatUser(
        id: 'u1',
        name: 'اختبار',
        presenceAt: DateTime(2026, 12, 1, 22, 30),
      );
      expect(user.toJson().containsKey('presenceAt'), isFalse);
    });
  });

  group('visibleUsersFor — الترتيب بالنبضة', () {
    test('المتصل بالنبضة قبل اللي نبضته قديمة', () {
      final now = DateTime.now(); // وقت حقيقي: الترتيب بيحسب من دلوقتي
      final fresh = ChatUser(
        id: 'u1',
        name: 'أحمد',
        isOnline: true,
        presenceAt: now.subtract(const Duration(minutes: 1)),
      );
      final stale = ChatUser(
        id: 'u2',
        name: 'سارة',
        isOnline: true,
        presenceAt: now.subtract(const Duration(minutes: 30)),
      );
      final viewer = ChatUser(id: 'me', name: 'أنا');
      final sorted = visibleUsersFor([stale, fresh], viewer);
      expect(sorted.first.id, 'u1');
      expect(sorted.last.id, 'u2');
    });
  });
}
