import 'package:chat_app/data/cloud_sync.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('السجلات الإلحاقية (عطل 1.5.3+48: permission-denied متكرر)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      CloudSync.resetUploadedLogIdsForTest();
    });

    tearDown(() {
      CloudSync.resetUploadedLogIdsForTest();
      CloudSync.lockdownCreateAllowed = null;
    });

    test('log0 (بذرة تجريبية) بيتخطى في كل المجموعات الإلحاقية', () {
      expect(CloudSync.shouldSkipLogUpload('activityLog', 'log0'), isTrue);
      expect(CloudSync.shouldSkipLogUpload('pointsLog', 'log0'), isTrue);
      expect(
        CloudSync.shouldSkipLogUpload('nameChangeHistory', 'log0'),
        isTrue,
      );
    });

    test('id عادي مش بيتخطى قبل رفعه، وبيتخطى بعد تسجيله كمرفوع', () {
      expect(
        CloudSync.shouldSkipLogUpload('activityLog', 'log_1796000000000'),
        isFalse,
      );
      CloudSync.markLogUploadedForTest('log_1796000000000');
      expect(
        CloudSync.shouldSkipLogUpload('activityLog', 'log_1796000000000'),
        isTrue,
      );
      // نفس الـ id في مجموعة تانية إلحاقية بيتخطى برضه (المجموعة
      // للـ ids مش للمجموعات — الـ id نفسه مبيتكررش عبر المجموعات).
      expect(
        CloudSync.shouldSkipLogUpload('pointsLog', 'log_1796000000000'),
        isTrue,
      );
    });

    test('مجموعة مش إلحاقية (users) عمرها ما بتتخطى', () {
      CloudSync.markLogUploadedForTest('u_1');
      expect(CloudSync.shouldSkipLogUpload('users', 'u_1'), isFalse);
      expect(CloudSync.shouldSkipLogUpload('users', 'log0'), isFalse);
    });

    test('السقف (1000): أقدم id بيخرج من المجموعة', () {
      for (var i = 0; i < 1001; i++) {
        CloudSync.markLogUploadedForTest('pe_$i');
      }
      expect(CloudSync.shouldSkipLogUpload('pointsLog', 'pe_0'), isFalse);
      expect(CloudSync.shouldSkipLogUpload('pointsLog', 'pe_1000'), isTrue);
      expect(CloudSync.uploadedLogIdsForTest.length, 1000);
    });

    test('تصنيف نتيجة الكتابة: نجاح → uploaded', () {
      expect(
        CloudSync.classifyLogWriteResult(null, createAllowed: true),
        LogUploadOutcome.uploaded,
      );
    });

    test('تصنيف نتيجة الكتابة: رفض إذن والإنشاء مسموح → موجود أصلاً', () {
      final denied = FirebaseException(
        plugin: 'firestore',
        code: 'permission-denied',
      );
      expect(
        CloudSync.classifyLogWriteResult(denied, createAllowed: true),
        LogUploadOutcome.alreadyExists,
      );
    });

    test('تصنيف نتيجة الكتابة: رفض إذن والإنشاء مش مسموح → إعادة', () {
      final denied = FirebaseException(
        plugin: 'firestore',
        code: 'permission-denied',
      );
      expect(
        CloudSync.classifyLogWriteResult(denied, createAllowed: false),
        LogUploadOutcome.retry,
      );
    });

    test('تصنيف نتيجة الكتابة: خطأ شبكة → إعادة حتى لو الإنشاء مسموح', () {
      final unavailable = FirebaseException(
        plugin: 'firestore',
        code: 'unavailable',
      );
      expect(
        CloudSync.classifyLogWriteResult(unavailable, createAllowed: true),
        LogUploadOutcome.retry,
      );
      expect(
        CloudSync.classifyLogWriteResult(
          Exception('boom'),
          createAllowed: true,
        ),
        LogUploadOutcome.retry,
      );
    });

    test('التحميل من SharedPreferences: ids محفوظة بتتخطى', () async {
      SharedPreferences.setMockInitialValues({
        'cloudsync_uploaded_log_ids': ['pe_1', 'log_9'],
      });
      await CloudSync.ensureUploadedLogIdsLoaded();
      expect(CloudSync.shouldSkipLogUpload('pointsLog', 'pe_1'), isTrue);
      expect(CloudSync.shouldSkipLogUpload('activityLog', 'log_9'), isTrue);
      expect(CloudSync.shouldSkipLogUpload('pointsLog', 'pe_2'), isFalse);
    });

    test('الحفظ في SharedPreferences: id متسجّل بيتخزن', () async {
      CloudSync.markLogUploadedForTest('pe_new');
      await CloudSync.persistUploadedLogIdsForTest();
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getStringList('cloudsync_uploaded_log_ids'),
        contains('pe_new'),
      );
    });

    test('_canWrite للسجلات الإلحاقية لسه إنشاء بس (مفيش update)', () {
      for (final key in ['activityLog', 'pointsLog', 'nameChangeHistory']) {
        expect(
          CloudSync.canWriteForTest(
            key: key,
            id: 'x1',
            isDelete: false,
            isNew: true,
          ),
          isTrue,
        );
        expect(
          CloudSync.canWriteForTest(
            key: key,
            id: 'x1',
            isDelete: false,
            isNew: false,
          ),
          isFalse,
        );
        expect(
          CloudSync.canWriteForTest(
            key: key,
            id: 'x1',
            isDelete: true,
            isNew: false,
          ),
          isFalse,
        );
      }
    });
  });
}
