import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/data/cloud_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('إرسال مستخدم عادي في الشات العالمي (عطل حي 1.5.3+37)', () {
    Map<String, dynamic> conv({
      required List<String> members,
      required List<Map<String, dynamic>> messages,
      String? pinnedMessageId,
    }) =>
        {
          'id': 'c_global',
          'title': 'الشات العالمي 🌍',
          'memberIds': members,
          'isGroup': true,
          'isGlobal': true,
          'messages': messages,
          'pinnedMessageId': pinnedMessageId,
          'isMuted': false,
          'isArchived': false,
          'groupPasswordHash': null,
          'featureOverrides': <String, bool>{},
        };

    Map<String, dynamic> msg(String id, String senderId) => {
          'id': id,
          'senderId': senderId,
          'text': 'رسالة تجريبية',
          'time': '2026-11-30T12:00:00.000Z',
          'type': 'text',
        };

    void asRegularUser(String userId) {
      CloudSync.writerUserId = userId;
      CloudSync.writerIsStaff = false;
      CloudSync.writerIsAdmin = false;
      CloudSync.writerIsSuperAdmin = false;
      CloudSync.writerRole = 'user';
      CloudSync.writerFeatures = {};
    }

    tearDown(() {
      CloudSync.writerUserId = null;
      CloudSync.writerIsStaff = false;
      CloudSync.writerIsAdmin = false;
      CloudSync.writerIsSuperAdmin = false;
      CloudSync.writerRole = 'user';
      CloudSync.writerFeatures = {};
    });

    test('عضو بيبعت رسالة: تغيير الرسايل بس بيتسمح', () {
      asRegularUser('u_1');
      final oldE = conv(members: ['me', 'u_1'], messages: [msg('m1', 'me')]);
      final newE = conv(members: ['me', 'u_1'], messages: [
        msg('m1', 'me'),
        msg('m2', 'u_1'),
      ]);
      expect(
        CloudSync.canWriteForTest(
          key: 'conversations',
          id: 'c_global',
          isDelete: false,
          isNew: false,
          oldEntity: oldE,
          newEntity: newE,
        ),
        isTrue,
      );
    });

    test('مش عضو: رسالة بتترفض حتى لو الرسايل بس اللي اتغيرت', () {
      asRegularUser('u_9');
      final oldE = conv(members: ['me', 'u_1'], messages: [msg('m1', 'me')]);
      final newE = conv(members: ['me', 'u_1'], messages: [
        msg('m1', 'me'),
        msg('m2', 'u_9'),
      ]);
      expect(
        CloudSync.canWriteForTest(
          key: 'conversations',
          id: 'c_global',
          isDelete: false,
          isNew: false,
          oldEntity: oldE,
          newEntity: newE,
        ),
        isFalse,
      );
    });

    test('عضو بيغيّر عنوان المحادثة مع رسالة: لسه مرفوض', () {
      asRegularUser('u_1');
      final oldE = conv(members: ['me', 'u_1'], messages: [msg('m1', 'me')]);
      final newE = conv(members: ['me', 'u_1'], messages: [
        msg('m1', 'me'),
        msg('m2', 'u_1'),
      ]);
      newE['title'] = 'عنوان جديد';
      expect(
        CloudSync.canWriteForTest(
          key: 'conversations',
          id: 'c_global',
          isDelete: false,
          isNew: false,
          oldEntity: oldE,
          newEntity: newE,
        ),
        isFalse,
      );
    });

    test('عضو بيثبّت رسالة من غير صلاحية: لسه مرفوض', () {
      asRegularUser('u_1');
      final oldE = conv(members: ['me', 'u_1'], messages: [msg('m1', 'me')]);
      final newE = conv(
        members: ['me', 'u_1'],
        messages: [msg('m1', 'me')],
        pinnedMessageId: 'm1',
      );
      expect(
        CloudSync.canWriteForTest(
          key: 'conversations',
          id: 'c_global',
          isDelete: false,
          isNew: false,
          oldEntity: oldE,
          newEntity: newE,
        ),
        isFalse,
      );
    });
  });

  group('الدمج الثلاثي مبيضيّعش رسالة لسه ما اترفعتش (1.5.3+38)', () {
    test('الأساس من غير الرسالة (شكل السحابة): المحلي بيفضل', () {
      final base = [
        {'id': 'c_global', 'messages': []}
      ];
      final local = [
        {
          'id': 'c_global',
          'messages': [
            {'id': 'm_new', 'text': 'لسه ما اترفعتش'}
          ]
        }
      ];
      final remote = [
        {'id': 'c_global', 'messages': []}
      ];
      final merged = ChatStore.mergeEntityLists(base, local, remote);
      expect(merged.length, 1);
      expect((merged[0] as Map)['messages'], hasLength(1));
    });

    test('الأساس فيه الرسالة (مسموم): الدمج بياخد نسخة السحابة', () {
      // دي الآلية اللي كانت بتضيّع الرسالة — الأساس لازم عمره
      // ما يتبني من الحالة المحلية (إصلاح _applyConversationMetas).
      final withMsg = [
        {
          'id': 'c_global',
          'messages': [
            {'id': 'm_new', 'text': 'لسه ما اترفعتش'}
          ]
        }
      ];
      final remote = [
        {'id': 'c_global', 'messages': []}
      ];
      final merged = ChatStore.mergeEntityLists(withMsg, withMsg, remote);
      expect((merged[0] as Map)['messages'], isEmpty);
    });
  });
}
