// firebase_backend.dart — طبقة الباك-إند الحقيقي (Firebase).
// دي الوسيط الوحيد بين التطبيق والسحابة: كل كود الشاشات والمخزن
// بيتعامل معها، ومفيش أي استدعاء مباشر لـ Firebase براها.
// المسؤوليات:
//  1) تهيئة Firebase + Firestore (مع كاش أوفلاين) + Storage + Messaging.
//  2) تسجيل الدخول الحقيقي (Firebase Auth): اسم المستخدم بيتحوّل
//     لإيميل داخلي مخفي (username@mahmoud-chat.app) فالباسورد يبقى
//     مشفّر عند جوجل بدل ما يتخزن نص عادي زي قبل كده.
//  3) رفع الملفات (صور/صوت/لوجو): على Firebase Storage بروابط
//     حقيقية لما يكون متاح، ولو مش متاح (مفيش Blaze) بيرجع
//     data URL base64 يتخزّن جوه Firestore — الرفع شغال
//     من غير بطاقة على الخطة المجانية.
//  4) بصمة جهاز مستقرة (device_info_plus) للحظر الشامل الحقيقي.
//  5) دوال عامة للقراءة والكتابة والاستماع اللحظي على Firestore.
// ملاحظة: ملف firebase_options.dart بيتولّد من إعدادات مشروع Firebase
// (بعد إنشاء المشروع) — من غيره التهيئة هتفشل، وده مقصود: التطبيق
// مش هيشتغل على السحابة غير بمشروع حقيقي.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_options.dart';
import '../models/models.dart';

/// النطاق الداخلي للإيميلات المولّدة من أسماء المستخدمين.
/// المستخدم بيشوف اسم مستخدم وباسورد بس؛ الإيميل ده مخفي تماماً عنه.
const String _internalEmailDomain = 'mahmoud-chat.app';

/// مفتاح حفظ بصمة الجهاز محلياً (عشان تفضل ثابتة بين التشغيلات).
const String _deviceFingerprintKey = 'chat_app_device_fingerprint_v1';

/// مفتاح حفظ توكن FCM محلياً (عشان ما نطلبش توكن جديد كل تشغيل).
const String _fcmTokenKey = 'chat_app_fcm_token_v1';

class FirebaseBackend {
  FirebaseBackend._();

  /// هل Firebase اتهيّأ واشتغل فعلاً؟ (false = التطبيق شغال محلي بس)
  static bool get isReady => _ready;
  static bool _ready = false;

  /// هل حصل أي خطأ أثناء التهيئة؟ (رسالته بتظهر في شاشة الدخول)
  static String? get initError => _initError;
  static String? _initError;

  static FirebaseFirestore get firestore => FirebaseFirestore.instance;
  static FirebaseAuth get auth => FirebaseAuth.instance;

  /// المستخدم الحالي لو Firebase متهيأ — null لو مش متهيأ
  /// (زي الاختبارات) أو مفيش جلسة. آمن للاستدعاء من أي مكان.
  static User? get currentUserOrNull {
    if (!_ready) return null;
    try {
      return auth.currentUser;
    } catch (_) {
      return null;
    }
  }
  static FirebaseStorage get storage => FirebaseStorage.instance;

  /// تهيئة Firebase كلها: Core + Firestore (كاش أوفلاين) + Messaging.
  /// لازم تتنده قبل أي استخدام، من main() — ولو فشلت (مفيش نت أو
  /// مفيش إعدادات) التطبيق بيكمّل محلي عادي من الكاش.
  static Future<void> init() async {
    try {
      // إعادة التهيئة (زرار «إعادة المحاولة») مبتعملش initializeApp
      // تاني — التطبيق أصلاً متهيأ، وبنكمّل على طول.
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
      }
      // الكاش الأوفلاين: Firestore بيحتفظ بنسخة محلية فالتطبيق يفتح
      // ويشتغل حتى من غير نت، ويزامن لوحده لما النت يرجع.
      firestore.settings = const Settings(persistenceEnabled: true);
      _ready = true;
      // دخول مجهول (Anonymous) عشان القراءة الأولية من Firestore
      // تشتغل قبل تسجيل الدخول الحقيقي — القواعد بتشترط Auth.
      // بيتستبدل تلقائياً بالحساب الحقيقي عند الدخول، ولو فشل
      // (مفيش نت أو المزوّد مقفول) التطبيق بيكمّل محلي من الكاش.
      // الدخول المجهول بيتعاد لحد 3 مرات (الشبكة البطيئة ممكن
      // توقّع أول محاولة) — من غيره قراءات ما قبل الدخول
      // بتترفض من القواعد (بتشترط signedIn).
      await ensureAnonymousAuth();
    } catch (e) {
      _ready = false;
      _initError = e.toString();
    }
  }

  /// دخول مجهول مع إعادة محاولة: بيرجع true لو فيه مستخدم
  /// مسجّل (مجهول أو حقيقي) بعد المحاولات.
  static Future<bool> ensureAnonymousAuth({int maxAttempts = 3}) async {
    if (auth.currentUser != null) return true;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        // مهلة لكل محاولة: لو الشبكة معلّقة، التطبيق بيكمّل
        // محلي من غير ما يستنى.
        await auth.signInAnonymously().timeout(
              const Duration(seconds: 10),
            );
        if (auth.currentUser != null) return true;
      } catch (_) {}
      if (attempt < maxAttempts - 1) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    return auth.currentUser != null;
  }

  // ================= تسجيل الدخول (Auth) =================

  /// الإيميل الداخلي المخفي المولّد من اسم المستخدم.
  static String emailForUsername(String username) =>
      '${username.trim().toLowerCase()}@$_internalEmailDomain';

  /// تسجيل دخول حقيقي: بيرجع الـ uid بتاع Firebase Auth،
  /// أو null لو اسم المستخدم/الباسورد غلط.
  static Future<String?> signIn(String username, String password) async {
    if (!_ready) return null;
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: emailForUsername(username),
        password: password,
      );
      return cred.user?.uid;
    } on FirebaseAuthException catch (e) {
      // غلط في البيانات أو الحساب مش موجود — بترجع null عادي
      // والمخزن بيقرر يطلّع رسالة «بيانات غلط» للمستخدم.
      if (e.code == 'user-not-found' ||
          e.code == 'wrong-password' ||
          e.code == 'invalid-credential' ||
          e.code == 'invalid-email') {
        return null;
      }
      rethrow;
    }
  }

  /// تسجيل دخول بكود نتيجة (1.5.3+44): 'ok' | 'wrong' |
  /// 'network' | 'too-many'. (signIn بترجع null للبيانات
  /// الغلط وبترمي استثناء لخطأ الشبكة والمحاولات الكتير —
  /// دي بتغلّف الفرق ده في كود واحد.)
  static Future<String> signInCode(String username, String password) async {
    if (!_ready) return 'network';
    try {
      final uid = await signIn(username, password);
      return uid != null ? 'ok' : 'wrong';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'too-many-requests') return 'too-many';
      return 'network';
    } catch (_) {
      return 'network';
    }
  }

  /// إنشاء حساب حقيقي جديد (للتسجيل): بيرجع الـ uid،
  /// أو null لو الاسم مستخدم قبل كده أو الباسورد قصير (< 6 حروف).
  static Future<String?> register(
    String username,
    String password,
  ) async {
    if (!_ready) return null;
    try {
      final cred = await auth.createUserWithEmailAndPassword(
        email: emailForUsername(username),
        password: password,
      );
      return cred.user?.uid;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use' ||
          e.code == 'weak-password' ||
          e.code == 'invalid-email') {
        return null;
      }
      rethrow;
    }
  }

  /// تغيير باسورد الحساب الحالي (من البروفايل) — بترجع 'ok'
  /// أو كود الخطأ ('requires-recent-login' | 'too-many-requests'
  /// | 'network-request-failed' | 'not-ready' | ...).
  static Future<String> changePassword(String newPassword) async {
    if (!_ready) return 'not-ready';
    try {
      await auth.currentUser?.updatePassword(newPassword);
      return 'ok';
    } on FirebaseAuthException catch (e) {
      return e.code;
    } catch (_) {
      return 'unknown';
    }
  }

  /// تسجيل خروج كامل (Auth + الجلسة المحلية).
  static Future<void> signOut() async {
    if (!_ready) return;
    await auth.signOut();
  }

  /// الـ uid الحالي (null لو مفيش جلسة).
  static String? get currentUid => auth.currentUser?.uid;

  // ================= Firestore: قراءة/كتابة/استماع =================

  /// قراءة كل مستندات مجموعة (مرة واحدة).
  static Future<List<Map<String, dynamic>>> getCollection(
    String collection,
  ) async {
    final snap = await firestore.collection(collection).get();
    return snap.docs.map((d) => {'id': d.id, ...d.data()}).toList();
  }

  /// قراءة مستند واحد (أو null لو مش موجود).
  static Future<Map<String, dynamic>?> getDoc(
    String collection,
    String docId,
  ) async {
    final snap = await firestore.collection(collection).doc(docId).get();
    if (!snap.exists) return null;
    return {'id': snap.id, ...snap.data()!};
  }

  /// كتابة مستند (إنشاء أو استبدال كامل).
  static Future<void> setDoc(
    String collection,
    String docId,
    Map<String, dynamic> data,
  ) async {
    await firestore.collection(collection).doc(docId).set(data);
  }

  /// تحديث حقول معيّنة في مستند (من غير ما تمسح الباقي).
  static Future<void> updateDoc(
    String collection,
    String docId,
    Map<String, dynamic> data,
  ) async {
    await firestore.collection(collection).doc(docId).update(data);
  }

  /// حذف مستند.
  static Future<void> deleteDoc(String collection, String docId) async {
    await firestore.collection(collection).doc(docId).delete();
  }

  /// إضافة مستند بمعرّف تلقائي (بيرجع الـ id الجديد).
  static Future<String> addDoc(
    String collection,
    Map<String, dynamic> data,
  ) async {
    final ref = await firestore.collection(collection).add(data);
    return ref.id;
  }

  /// استماع لحظي على مجموعة كاملة: أي تغيير من أي جهاز بيوصل هنا فوراً.
  /// بيرجع اشتراك لازم يتلغي (cancel) لما الشاشة/المخزن يتقفل.
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>
      listenCollection(
    String collection,
    void Function(QuerySnapshot<Map<String, dynamic>>) onData,
  ) {
    return firestore.collection(collection).snapshots().listen(onData);
  }

  /// استماع لحظي على مستند واحد.
  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>
      listenDoc(
    String collection,
    String docId,
    void Function(DocumentSnapshot<Map<String, dynamic>>) onData,
  ) {
    return firestore
        .collection(collection)
        .doc(docId)
        .snapshots()
        .listen(onData);
  }

  /// تنفيذ مجموعة كتابات مرة واحدة (ذري: يا كلها يا مفيش).
  static Future<void> runBatch(
    void Function(WriteBatch batch) build,
  ) async {
    final batch = firestore.batch();
    build(batch);
    await batch.commit();
  }

  // ================= Storage: رفع الملفات =================

  /// رفع صورة (بايتات) على Storage — بيرجع رابط التحميل العام.
  /// المسار مثلاً: chat/global/<messageId>.jpg
  static Future<String?> uploadBytes(
    String path,
    Uint8List bytes, {
    String contentType = 'image/jpeg',
  }) async {
    if (!_ready) return null;
    try {
      final ref = storage.ref().child(path);
      await ref.putData(bytes, SettableMetadata(contentType: contentType));
      return await ref.getDownloadURL();
    } catch (_) {
      return null;
    }
  }

  /// رفع صورة رسالة شات — بيرجع رابطها أو null لو فشل.
  static Future<String?> uploadChatImage(
    String chatId,
    String messageId,
    Uint8List bytes,
  ) {
    return uploadBytes(
      'chat/$chatId/$messageId.jpg',
      bytes,
      contentType: 'image/jpeg',
    );
  }

  /// أقصى حجم ملف ميديا يتخزّن كـ base64 جوه مستند Firestore
  /// (المستند سقفه 1MB — بنسيب هامش للنص وباقي الحقول).
  static const int maxInlineMediaBytes = 700 * 1024;

  /// رفع ميديا (صورة/صوت): بيحاول Storage الأول، ولو مش متاح
  /// (مفيش Blaze فمفيش Bucket أصلاً) بيرجع data URL base64
  /// يتخزّن جوه مستند الرسالة نفسه في Firestore — فالرفع
  /// شغال على خطة Spark المجانية من غير بطاقة. لما Blaze
  /// يتفعّل بعدين، الرفع بيرجع تلقائياً لـ Storage بروابط
  /// https من غير أي تغيير في الكود. بيرجع null لو الملف
  /// أكبر من الحد (المُرسل يبلّغ المستخدم يصغّر الملف).
  static Future<String?> uploadMediaOrDataUrl({
    required String storagePath,
    required Uint8List bytes,
    required String contentType,
  }) async {
    if (bytes.length > maxInlineMediaBytes) return null;
    final url = await uploadBytes(storagePath, bytes,
        contentType: contentType);
    if (url != null) return url;
    return 'data:$contentType;base64,${base64Encode(bytes)}';
  }


  // ================= مستندات الميديا المنفصلة (v1.5.3) =================
  // الصورة/الصوت بيتخزّنوا في مستند منفصل تحت المحادثة نفسها:
  // `conversations/{convId}/media/{mediaId}` — والرسالة بتشاور
  // عليه بـ mediaId بس. فالرسالة تفضل خفيفة، والميديا بتتجاب
  // بقراءة واحدة كسولة لما الرسالة تتعرض بس (مش في أي تحميل جماعي).
  // الحجم الأقصى (1MB) مفروض هنا وفي قواعد Firestore نفسها.

  /// رفع ميديا كمستند منفصل — بيرجع النتيجة (من غير استثناءات).
  /// unavailable = السحابة مش مهيأة (أوفلاين/تجريبي) — المُتصل
  /// يرجع للمسار القديم (base64 جوه الرسالة). quota = الكوتا
  /// اليومية خلصت (resource-exhausted).
  static Future<MediaUploadResult> uploadMediaDoc({
    required String convId,
    required String mediaId,
    required String messageId,
    required String senderId,
    required String kind,
    required Uint8List bytes,
    required String contentType,
    int? durationSec,
  }) async {
    if (!_ready) return const MediaUploadResult(MediaUploadStatus.unavailable);
    if (!ChatMediaDoc.fitsBytes(bytes.length)) {
      return const MediaUploadResult(MediaUploadStatus.tooBig);
    }
    final data = base64Encode(bytes);
    if (data.length > ChatMediaDoc.maxBase64Chars) {
      return const MediaUploadResult(MediaUploadStatus.tooBig);
    }
    final doc = ChatMediaDoc(
      id: mediaId,
      convId: convId,
      messageId: messageId,
      senderId: senderId,
      kind: kind,
      contentType: contentType,
      data: data,
      sizeBytes: bytes.length,
      durationSec: durationSec,
    );
    try {
      await firestore
          .collection('conversations')
          .doc(convId)
          .collection('media')
          .doc(mediaId)
          .set(doc.toJson());
      return MediaUploadResult(MediaUploadStatus.ok, mediaId: mediaId);
    } on FirebaseException catch (e) {
      if (e.code == 'resource-exhausted') {
        return const MediaUploadResult(MediaUploadStatus.quota);
      }
      return const MediaUploadResult(MediaUploadStatus.failed);
    } catch (_) {
      return const MediaUploadResult(MediaUploadStatus.failed);
    }
  }

  /// قراءة مستند ميديا واحد بالمعرّف (كسولة — لما الرسالة تتعرض بس).
  /// بيرجع null لو مش موجود أو فشل.
  static Future<ChatMediaDoc?> fetchMediaDoc(
      String convId, String mediaId) async {
    if (!_ready) return null;
    try {
      final snap = await firestore
          .collection('conversations')
          .doc(convId)
          .collection('media')
          .doc(mediaId)
          .get();
      if (!snap.exists || snap.data() == null) return null;
      final json = Map<String, dynamic>.from(snap.data()!);
      json['id'] = snap.id;
      return ChatMediaDoc.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  /// مسح مستند ميديا (تنضيف best-effort لو إرسال الرسالة فشل بعده).
  static Future<void> deleteMediaDoc(String convId, String mediaId) async {
    if (!_ready) return;
    try {
      await firestore
          .collection('conversations')
          .doc(convId)
          .collection('media')
          .doc(mediaId)
          .delete();
    } catch (_) {}
  }

  /// رفع رسالة صوتية — بيرجع رابطها أو null لو فشل.
  static Future<String?> uploadVoiceMessage(
    String chatId,
    String messageId,
    Uint8List bytes,
  ) {
    return uploadBytes(
      'chat/$chatId/$messageId.m4a',
      bytes,
      contentType: 'audio/mp4',
    );
  }

  /// رفع لوجو التطبيق (المالك بس) — بيرجع رابط اللوجو الجديد.
  static Future<String?> uploadAppLogo(Uint8List bytes) {
    return uploadBytes(
      'branding/app-logo.png',
      bytes,
      contentType: 'image/png',
    );
  }

  /// رفع صورة بروفايل — بيرجع رابطها أو null لو فشل.
  static Future<String?> uploadAvatar(String userId, Uint8List bytes) {
    return uploadBytes(
      'avatars/$userId.png',
      bytes,
      contentType: 'image/png',
    );
  }

  // ================= الإشعارات (FCM) =================

  // مفتاح VAPID العام لإشعارات الويب (Web Push certificate) —
  // مولّد من Firebase Console (Project Settings → Cloud Messaging).
  // من غيره getToken() على الويب بيرجع 400 والـ Push مش بيشتغل.
  static const String _vapidKey =
      'BHWS3Eayokso0B_sYhrde6-3ndQyaUvx-qq-n3bX2Wv0FKhTy59enJZrh6RbEfUJ_LUEUmreqZDie4qE9w0sZvM';

  /// تهيئة إشعارات Push: طلب الإذن + جلب التوكن + حفظه في مستند المستخدم.
  /// لازم تتنده بعد تسجيل الدخول (محتاجة uid). بترجع التوكن أو null.
  static Future<String?> initMessaging(String userId) async {
    if (!_ready) return null;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      final token = await messaging.getToken(vapidKey: _vapidKey);
      if (token == null) return null;
      final prefs = await SharedPreferences.getInstance();
      final oldToken = prefs.getString(_fcmTokenKey);
      if (oldToken != token) {
        await prefs.setString(_fcmTokenKey, token);
        // التوكن بيتسجّل في سجل الوصول فالسيرفر (Cloud Functions)
        // يقدر يبعتله إشعارات Push حتى والتطبيق مقفول.
        // set بدمج (مش update) — عشان التوكن يتسجّل حتى لو سجل
        // الوصول لسه ما اترفعش للسحابة (التسجيل لسه جديد).
        await firestore.collection('userAccess').doc(userId).set(
          {
            'fcmTokens': FieldValue.arrayUnion([token]),
            'fcmTokenUpdatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
      return token;
    } catch (_) {
      return null;
    }
  }

  // ================= بصمة الجهاز (للحظر الشامل) =================

  /// بصمة جهاز مستقرة: بتتحسب مرة واحدة وتتحفظ محلياً فتفضل ثابتة
  /// بين التشغيلات. على الموبايل بتعتمد على موديل الجهاز ومعرّفه؛
  /// على الويب على المتصفح ونظام التشغيل. مش معرّف مثالي (المتصفح
  /// ممكن يتغيّر لو المستخدم مسح بيانات الموقع)، بس مع ربط الحظر
  /// بالحساب كمان بيبقى حظر شامل حقيقي: أي حساب جديد من نفس الجهاز
  /// بيتقفل فوراً.
  static Future<String> deviceFingerprint() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_deviceFingerprintKey);
    if (saved != null && saved.isNotEmpty) return saved;
    String raw;
    try {
      final info = DeviceInfoPlugin();
      final base = await info.deviceInfo;
      raw = base.data.entries.map((e) => '${e.key}=${e.value}').join('|');
    } catch (_) {
      raw = 'unknown-device';
    }
    // تجزئة بسيطة (djb2) من غير مكتبات خارجية — كفاية كبصمة.
    var hash = 5381;
    for (final unit in utf8.encode(raw)) {
      hash = ((hash << 5) + hash + unit) & 0xFFFFFFFF;
    }
    final fingerprint = 'dev-${hash.toRadixString(16)}';
    await prefs.setString(_deviceFingerprintKey, fingerprint);
    return fingerprint;
  }
}

/// نتيجة رفع مستند ميديا منفصل.
enum MediaUploadStatus {
  /// اترفع وبقى جاهز.
  ok,
  /// أكبر من 1MB — لازم يتصغّر أو يتقصّر.
  tooBig,
  /// فشل الرفع (شبكة/صلاحيات) — جرّب تاني.
  failed,
  /// الكوتا اليومية خلصت (resource-exhausted).
  quota,
  /// السحابة مش مهيأة (أوفلاين/تجريبي) — استخدم المسار القديم.
  unavailable,
}

/// نتيجة رفع مستند ميديا: الحالة + معرّف المستند لو نجح.
class MediaUploadResult {
  const MediaUploadResult(this.status, {this.mediaId});
  final MediaUploadStatus status;
  final String? mediaId;
}
