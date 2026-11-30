// phantom_badge_test.dart — الشارة الوهمية (1.5.3+42):
// - عدّاد المجموعات مبيعدّش الشات العالمي (هو isGroup بس بيظهر
//   في تبويب المحادثات)؛ وعدّاد المحادثات بيعدّه.
// - شارة «قديم العضوية» الممنوحة بالغلط: بتتسحب لما التاريخ
//   معروف وأقل من 30 يوم، وبتتخطى لما التاريخ «مش معروف».
import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/logic/chat_logic.dart';
import 'package:chat_app/models/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ChatMessage _unread(String id, String from) => ChatMessage(
      id: id,
      senderId: from,
      text: 'x',
      time: DateTime(2026, 11, 30, 18, 0),
      status: MessageStatus.delivered,
    );

void main() {
  group('العدادات الوهمية', () {
    test('الشات العالمي بيتحسب على المحادثات مش المجموعات',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatStore(demoSeed: true);
      await store.load();
      store.currentUserId = 'me';
      store.conversations = [
        Conversation(
          id: 'c_global',
          title: 'الشات العالمي',
          memberIds: ['me', 'layla'],
          isGroup: true,
          isGlobal: true,
          messages: [_unread('g1', 'layla'), _unread('g2', 'layla')],
        ),
        Conversation(
          id: 'g1',
          title: 'جروب',
          memberIds: ['me', 'layla'],
          isGroup: true,
          messages: [_unread('g3', 'layla')],
        ),
        Conversation(
          id: 'd1',
          title: 'ليلى',
          memberIds: ['me', 'layla'],
          messages: [_unread('d1', 'layla')],
        ),
      ];
      expect(store.totalUnreadGroups, 1);
      expect(store.totalUnreadMessages, 3);
    });
  });

  group('سحب شارة قديم العضوية الغلط', () {
    final now = DateTime(2026, 11, 30);
    test('أقل من 30 يوم بتتسحب', () {
      expect(
        hasWrongVeteranBadge(
          badgeIds: ['b_veteran'],
          joinedAt: now.subtract(const Duration(days: 10)),
          now: now,
        ),
        isTrue,
      );
    });
    test('30 يوم أو أكتر بتفضل', () {
      expect(
        hasWrongVeteranBadge(
          badgeIds: ['b_veteran'],
          joinedAt: now.subtract(const Duration(days: 40)),
          now: now,
        ),
        isFalse,
      );
    });
    test('التاريخ «مش معروف» بيتخطى', () {
      expect(
        hasWrongVeteranBadge(
          badgeIds: ['b_veteran'],
          joinedAt: DateTime(2026, 1, 1),
          now: now,
        ),
        isFalse,
      );
    });
    test('من غير الشارة أصلاً مفيش سحب', () {
      expect(
        hasWrongVeteranBadge(
          badgeIds: [],
          joinedAt: now.subtract(const Duration(days: 5)),
          now: now,
        ),
        isFalse,
      );
    });
  });
}
