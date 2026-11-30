// lockdown_test.dart — اختبارات الإغلاق الكامل (v1.5.0).
// بتغطي: توليد الأكواد، صلاحية الكود/المنحة، قفل المحاولات،
// ومنطق isLockedOut في المخزن (معفي/مقفل/منحة صالحة/منحة منتهية).
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:chat_app/data/chat_store.dart';
import 'package:chat_app/models/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LockdownCode.generate', () {
    test('الكود 12 حرف من الأبجدية الآمنة بس', () {
      for (var i = 0; i < 50; i++) {
        final c = LockdownCode.generate();
        expect(c.length, 12);
        expect(RegExp(r'^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{12}$').hasMatch(c),
            isTrue,
            reason: 'كود غير صالح: $c');
      }
    });

    test('الأكواد المولّدة مختلفة عن بعض', () {
      final codes = List.generate(20, (_) => LockdownCode.generate()).toSet();
      expect(codes.length, 20);
    });
  });

  group('LockdownCode', () {
    LockdownCode code({DateTime? expiresAt, bool revoked = false, String? bound}) {
      return LockdownCode(
        id: 'TESTCODE1234',
        code: 'TESTCODE1234',
        createdBy: 'me',
        createdAt: DateTime.now(),
        expiresAt: expiresAt,
        boundUserId: bound,
        revoked: revoked,
      );
    }

    test('دائم (من غير انتهاء) مش بينتهي أبداً', () {
      expect(code().isExpired, isFalse);
      expect(code().isUsable, isTrue);
      expect(code().statusLabel, 'نشط ✅');
    });

    test('كود انتهى تاريخه → منتهي ومش صالح', () {
      final c = code(expiresAt: DateTime.now().subtract(const Duration(hours: 1)));
      expect(c.isExpired, isTrue);
      expect(c.isUsable, isFalse);
      expect(c.statusLabel, 'منتهي ⏰');
    });

    test('كود ملغي → مش صالح حتى لو تاريخه ساري', () {
      final c = code(
        expiresAt: DateTime.now().add(const Duration(days: 7)),
        revoked: true,
      );
      expect(c.isExpired, isFalse);
      expect(c.isUsable, isFalse);
      expect(c.statusLabel, 'ملغي 🚫');
    });

    test('كود مربوط بمستخدم → مش صالح لحد تاني', () {
      final c = code(bound: 'u_123');
      expect(c.isUsable, isFalse);
      expect(c.statusLabel, 'مستخدم 👤');
    });

    test('fromJson/toJson بيرجعوا نفس البيانات (نص ISO)', () {
      final c = code(
        expiresAt: DateTime(2030, 5, 4, 3, 2, 1),
        bound: 'u_123',
        revoked: true,
      );
      final back = LockdownCode.fromJson(c.toJson());
      expect(back.code, c.code);
      expect(back.expiresAt, c.expiresAt);
      expect(back.boundUserId, 'u_123');
      expect(back.revoked, isTrue);
    });
  });

  group('LockdownAccess', () {
    test('منحة دائمة مش بتنتهي', () {
      final a = LockdownAccess(
        userId: 'u1',
        codeId: 'CODE12345678',
        grantedAt: DateTime.now(),
      );
      expect(a.isExpired, isFalse);
      expect(a.remaining, isNull);
    });

    test('منحة منتهية → isExpired', () {
      final a = LockdownAccess(
        userId: 'u1',
        codeId: 'CODE12345678',
        grantedAt: DateTime.now().subtract(const Duration(days: 2)),
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
      );
      expect(a.isExpired, isTrue);
      expect(a.remaining!.isNegative, isTrue);
    });

    test('fromJson/toJson', () {
      final a = LockdownAccess(
        userId: 'u1',
        codeId: 'CODE12345678',
        grantedAt: DateTime(2026, 11, 30, 2, 0),
        expiresAt: DateTime(2026, 12, 1, 2, 0),
      );
      final back = LockdownAccess.fromJson(a.toJson());
      expect(back.userId, 'u1');
      expect(back.codeId, 'CODE12345678');
      expect(back.expiresAt, a.expiresAt);
    });
  });

  group('LockdownAttempts', () {
    test('4 محاولات → فاضل 1', () {
      final a = LockdownAttempts(userId: 'u1', failedCount: 4);
      expect(a.isLocked, isFalse);
      expect(a.remainingAttempts, 1);
    });

    test('5 محاولات مع قفل مستقبلي → مقفول وفاضل 0', () {
      final a = LockdownAttempts(
        userId: 'u1',
        failedCount: 5,
        lockedUntil: DateTime.now().add(const Duration(minutes: 10)),
      );
      expect(a.isLocked, isTrue);
      expect(a.remainingAttempts, 0);
    });

    test('قفل منتهي (في الماضي) → مش مقفول', () {
      final a = LockdownAttempts(
        userId: 'u1',
        failedCount: 5,
        lockedUntil: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(a.isLocked, isFalse);
    });

    test('بعد انتهاء القفل: 6 محاولات → فاضل 4', () {
      final a = LockdownAttempts(
        userId: 'u1',
        failedCount: 6,
        lockedUntil: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(a.remainingAttempts, 4);
    });
  });

  group('ChatStore.isLockedOut', () {
    late ChatStore store;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      store = ChatStore(demoSeed: true);
      await store.load();
      // مستخدم عادي (مش معفي): أول مستخدم تجريبي غير المالك.
      final regular = store.users.firstWhere(
        (u) => u.role == UserRole.user,
        orElse: () => store.users.first,
      );
      store.currentUserId = regular.id;
    });

    test('من غير حالة إغلاق معروفة → مش مطرود', () {
      store.lockdownStateKnown = false;
      store.lockdownState = LockdownState(enabled: true);
      expect(store.isLockedOut, isFalse);
    });

    test('الإغلاق مقفول → مش مطرود', () {
      store.lockdownStateKnown = true;
      store.lockdownState = LockdownState(enabled: false);
      expect(store.isLockedOut, isFalse);
    });

    test('الإغلاق شغال + مستخدم عادي من غير منحة → مطرود', () {
      store.lockdownStateKnown = true;
      store.lockdownState = LockdownState(enabled: true);
      store.myLockdownAccess = null;
      expect(store.isLockedOut, isTrue);
    });

    test('الإغلاق شغال + منحة صالحة → مش مطرود', () {
      store.lockdownStateKnown = true;
      store.lockdownState = LockdownState(enabled: true);
      store.myLockdownAccess = LockdownAccess(
        userId: store.currentUserId,
        codeId: 'CODE12345678',
        grantedAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(days: 1)),
      );
      expect(store.isLockedOut, isFalse);
    });

    test('الإغلاق شغال + منحة منتهية → مطرود', () {
      store.lockdownStateKnown = true;
      store.lockdownState = LockdownState(enabled: true);
      store.myLockdownAccess = LockdownAccess(
        userId: store.currentUserId,
        codeId: 'CODE12345678',
        grantedAt: DateTime.now().subtract(const Duration(days: 2)),
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
      );
      expect(store.isLockedOut, isTrue);
    });

    test('الإغلاق شغال + المالك → معفي ومش مطرود', () {
      final owner = store.users.firstWhere(
        (u) => u.role == UserRole.superAdmin,
        orElse: () => store.users.first,
      );
      store.currentUserId = owner.id;
      store.lockdownStateKnown = true;
      store.lockdownState = LockdownState(enabled: true);
      store.myLockdownAccess = null;
      expect(store.isLockdownExempt, isTrue);
      expect(store.isLockedOut, isFalse);
    });
  });
}
