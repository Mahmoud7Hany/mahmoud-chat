// cloud_sync.dart — مزامنة مخزن الشات مع Firestore (المصدر الحقيقي).
// الفكرة: المخزن (ChatStore) بيفضل زي ما هو — نفس القوائم ونفس الـ API
// اللي كل الشاشات والاختبارات معتمدة عليه — بس الحفظ والتحميل
// بيعدّوا من هنا بدل SharedPreferences لوحدها:
//  - التحميل: Firestore أولاً (المصدر الحقيقي) → كاش محلي → بيانات تجريبية.
//  - الحفظ: الكاش المحلي فوراً + فرق (diff) للسحابة: كل كيان مستند
//    مستقل (مستخدم/محادثة/رسالة/تذكرة/إشعار...) فكتابات جهازين
//    مختلفين مش بتمسح بعض — عكس حفظ JSON واحد كبير.
//  - الاستماع اللحظي: أي تغيير من أي جهاز بيوصل كإشعار، والمخزن
//    بيعيد القراءة ويدمج (three-way merge على أساس آخر نسخة متزامنة)
//    فالتعديل المحلي اللي لسه ما اترفعش مش بيضيع.
// مفاتيح بتفضل محلية بس وعمرها ما تطلع السحابة:
//  - الباسوردات (localPasswords) — على الجهاز ده بس، وعند Firebase Auth.
//  - الجلسة والجهاز (currentUserId / sessionUserId / deviceId / ...).
//  - أكواد الأدمن لمرة واحدة — بتروح مجموعة adminCodes
//    (الكود نفسه هو السر؛ القايمة للطاقم بس).
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../services/firebase_backend.dart';

/// نتيجة محاولة كتابة سجل إلحاقي واحد (شوف _pushAppendOnlyLogs).
enum LogUploadOutcome { uploaded, alreadyExists, retry }

/// طبقة المزامنة مع Firestore — كلها static عشان المخزن يستخدمها مباشرة.
class CloudSync {
  CloudSync._();

  /// هل السحابة متاحة؟ (Firebase اتهيّأ صح)
  static bool get enabled => FirebaseBackend.isReady;

  // ---------- مفاتيح محلية فقط (مش بتتزامن) ----------
  static const Set<String> localOnlyKeys = {
    'localPasswords', // باسوردات الجهاز ده بس (أوفلاين)
    'currentUserId',
    'sessionUserId',
    'lastLoginAt',
    'hasJoined',
    'rememberMe',
    'activeGrantId',
    'deviceId',
    'notificationsEnabled',
    'notificationPermissionAsked',
    'browserNotificationsEnabled',
    'adminNotificationsOff',
    // تفضيلات شخصية (لكل جهاز) — مش إعدادات مشتركة.
    'darkMode',
    'userThemeColorValue',
    'bubbleRounded',
    'readForcedMessageIds', // رسايل إجبارية اتأكدت قراءتها على الجهاز ده
  };

  // ---------- خريطة القوائم ← مجموعات Firestore ----------
  // كل مفتاح JSON هنا مجموعة مستقلة، والمستند فيها = الكيان نفسه.
  static const Map<String, String> listCollections = {
    'users': 'users',
    'publicProfiles': 'publicProfiles',
    'userAccess': 'userAccess',
    'conversations': 'conversations',
    'tickets': 'tickets',
    'notifications': 'notifications',
    'banRecords': 'banRecords',
    'pairBlocks': 'pairBlocks',
    'chatRequests': 'chatRequests',
    'nameChangeHistory': 'nameChangeHistory',
    'notices': 'notices',
    'broadcasts': 'broadcasts',
    'reports': 'reports',
    'featureRequests': 'featureRequests',
    'activityLog': 'activityLog',
    'scheduledMessages': 'scheduledMessages',
    'inviteCodes': 'inviteCodes',
    'polls': 'polls',
    'badgeDefs': 'badgeDefs',
    'forcedMessages': 'forcedMessages',
    'statuses': 'statuses',
    'rewards': 'rewards',
    'pointsLog': 'pointsLog',
    'deviceBans': 'deviceBans',
    'accessGrants': 'accessGrants',
    'groupDirectory': 'groupDirectory',
    'adminCodes': 'adminCodes',
  };

  // ---------- مفاتيح الإعدادات المفردة ← مستند settings/app ----------
  static const Set<String> settingsKeys = {
    'pointsPerMessage',
    'pointsDailyLogin',
    'pointsPerGroup',
    'pointsPerBadge',
    'pointsMessageDailyCap',
    'rolePermissions',
    'inviteRequired',
    'appName',
    'welcomeMessage',
    'primaryColorValue',
    'appLogoBase64',
    'maintenanceMode',
    'maintenanceMessage',
    'maintenanceReturnAt',
    'scheduledMaintenanceStart',
    'scheduledMaintenanceEnd',
    'maxMessagesPerMinute',
    'blockLinks',
    'blockDuplicates',
    'blockedWords',
    'globalFeatures',
    'globalBannedIds',
  };

  // القيم الافتراضية لمفاتيح الإعدادات (نفس افتراضيات _loadFromMap).
  // لو الأساس (آخر مزامنة ناجحة) مفيهوش المفتاح أصلاً والقيمة
  // المحلية هي الافتراضي، الكتابة بتتخطى — عشان تحميل ناقص
  // (مستند الإعدادات لسه ما اتكتبش أو اتقرأ قبل ما يكتمل الرفع)
  // ما يرجّعش قيمة افتراضية فوق قيمة حقيقية اتظبطت من جهاز
  // تاني (زي inviteRequired=true اللي الأدمن فعّله من اللوحة).
  static final Map<String, dynamic> _settingsDefaults = {
    'pointsPerMessage': 1,
    'pointsDailyLogin': 5,
    'pointsPerGroup': 10,
    'pointsPerBadge': 20,
    'pointsMessageDailyCap': 50,
    'rolePermissions': jsonDecode(jsonEncode(Permissions.defaults())),
    'inviteRequired': false,
    'appName': 'شات',
    'welcomeMessage': 'أهلاً بيك في شات 👋 ابعت رسالة وابدأ المحادثة!',
    'primaryColorValue': 0xFF00796B,
    'appLogoBase64': null,
    'maintenanceMode': false,
    'maintenanceMessage': 'التطبيق تحت الصيانة حالياً — هنرجع قريب إن شاء الله.',
    'maintenanceReturnAt': null,
    'scheduledMaintenanceStart': null,
    'scheduledMaintenanceEnd': null,
    'maxMessagesPerMinute': 10,
    'blockLinks': true,
    'blockDuplicates': true,
    'blockedWords': <String>[],
    'globalFeatures': <String, bool>{},
    'globalBannedIds': <String>[],
  };

  static const String _settingsCollection = 'settings';
  static const String _settingsDoc = 'app';

  static final List<StreamSubscription> _subscriptions = [];
  static Timer? _debounceTimer;

  /// هل المحادثة دي ظاهرة للمستخدم ده؟ — نفس منطق قواعد Firestore
  /// بالظبط (أي اختلاف بينهم بيرجع التسريب): الطاقم يشوف كل حاجة،
  /// والشات العالمي للكل، والخاص/الجروب لأعضائها بس. من غير جلسة
  /// مفيش حاجة ظاهرة غير العالمي.
  static bool isConversationVisibleTo(
    Map<String, dynamic> conv,
    String? userId,
    bool isStaff,
  ) {
    if (isStaff) return true;
    if (conv['isGlobal'] == true) return true;
    if (userId == null || userId.isEmpty) return false;
    final members = conv['memberIds'];
    if (members is List) return members.contains(userId);
    return false;
  }

  /// التحميل العام قبل الدخول — للجهاز اللي لسه من غير جلسة:
  /// قائمة المستخدمين (عشان الدخول يلاقي الاسم أصلاً) + أكواد
  /// الدعوة (عشان بوابة الدعوات تتحقق) + الإعدادات العامة.
  /// دي بيانات عامة بالتصميم (مجموعة users مسموح قراءتها لأي
  /// مسجّل في القواعد، وشاشة المستخدمين بتعرض الكل) — أما
  /// المحادثات والرسايل فلسه مبتتحملش من غير جلسة أبداً.
  /// المفتاح بيتحط في الخريطة بس لو القراءة نجحت، عشان الفشل
  /// (أوفلاين) يسيب القائمة المحلية زي ما هي.
  static Future<Map<String, dynamic>> loadPublicPreLogin() async {
    if (!enabled) return {};
    // لو الدخول المجهول وقع في التهيئة، محاولة أخيرة قبل
    // القراءة — من غير توكن القراءات بتترفض من القواعد.
    await FirebaseBackend.ensureAnonymousAuth(maxAttempts: 1);
    final out = <String, dynamic>{};
    try {
      final usersSnap =
          await FirebaseBackend.firestore.collection('publicProfiles').get();
      final usersList =
          usersSnap.docs
              .map((d) => {..._sanitizeMap(d.data()), 'id': d.id})
              .toList();
      if (usersList.isNotEmpty) out['users'] = usersList;
    } catch (_) {}
    try {
      final codesSnap = await FirebaseBackend.firestore
          .collection('inviteCodes')
          .get();
      out['inviteCodes'] = codesSnap.docs
          .map((d) => {..._sanitizeMap(d.data()), 'id': d.id})
          .toList();
    } catch (_) {}
    try {
      final snap = await FirebaseBackend.firestore
          .collection(_settingsCollection)
          .doc(_settingsDoc)
          .get();
      if (snap.exists) out.addAll(_sanitizeMap(snap.data()!));
    } catch (_) {}
    return out;
  }

  /// جلب كود دعوة من السحابة بالكود نفسه (لما القايمة المحلية
  /// لسه ما اتحمّلتش أو الكود اتعمل من جهاز تاني).
  /// المستند معرّفه هو الكود نفسه، فالجلب قراءة مستند واحد
  /// بالـ id — مش استعلام (القواعد بتمنع الـ list على غير الطاقم).
  static Future<Map<String, dynamic>?> getInviteCodeByCode(
    String code,
  ) async {
    if (!enabled) return null;
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) return null;
    try {
      final d = await FirebaseBackend.firestore
          .collection('inviteCodes')
          .doc(clean)
          .get();
      if (!d.exists) return null;
      return {..._sanitizeMap(d.data()!), 'id': d.id};
    } catch (_) {
      return null;
    }
  }

  /// كتابة مباشرة لمستند مستخدم (من غير الـ diff): التسجيل
  /// بيكتب مستنده فوراً عشان ميتعلّقش على دفع ممكن يتأخر أو يفشل.
  /// الباسورد بيتشال قبل الكتابة — عمره ما بيترفع للسحابة.
  /// كتابة مستند البروفايل العام (publicProfiles) — بعد الربط
  /// (القاعدة بتسمح بيه لصاحب المستند بس).
  static Future<bool> createProfileDoc(
      Map<String, dynamic> profileMap) async {
    if (!enabled) return false;
    final id = (profileMap['id'] as String?) ?? '';
    if (id.isEmpty) return false;
    try {
      await FirebaseBackend.setDoc('publicProfiles', id, profileMap);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// إنشاء سجل وصول (userAccess) — بعد التسجيل مباشرة (بالافتراضي).
  static Future<bool> createUserAccess(Map<String, dynamic> accessMap) async {
    if (!enabled) return false;
    final id = (accessMap['id'] as String?) ?? '';
    if (id.isEmpty) return false;
    try {
      await FirebaseBackend.setDoc('userAccess', id, accessMap);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// قراءة مستندات users الخاصة: مستندي أنا دايماً، والقايمة
  /// الكاملة لو أنا طاقم (الدور المحفوظ) — لو القايمة اترفضت
  /// (الدور اتغيّر) بيرجع لمستندي أنا بس.
  static Future<List<Map<String, dynamic>>> _loadUsers(
      String userId, bool isStaff) async {
    final out = <Map<String, dynamic>>[];
    try {
      final db = FirebaseBackend.firestore;
      if (isStaff) {
        try {
          final snap = await db.collection('users').get();
          return snap.docs
              .map((d) => {..._sanitizeMap(d.data()), 'id': d.id})
              .toList();
        } catch (_) {}
      }
      final doc = await db.collection('users').doc(userId).get();
      if (doc.exists && doc.data() != null) {
        out.add({..._sanitizeMap(doc.data()!), 'id': doc.id});
      }
    } catch (_) {}
    return out;
  }

  /// قراءة سجل وصول مستخدم واحد (للدخول: فحص الحظر والدور).
  static Future<Map<String, dynamic>?> getUserAccess(String userId) async {
    if (!enabled || userId.isEmpty) return null;
    try {
      final doc = await FirebaseBackend.getDoc('userAccess', userId);
      if (doc == null) return null;
      return {..._sanitizeMap(doc), 'id': userId};
    } catch (_) {
      return null;
    }
  }

  /// تحميل سجلات الوصول للقراءة الكاملة: سجلي أنا دايماً،
  /// والقايمة الكاملة لو سجلي بيقول إني طاقم.
  static Future<List<Map<String, dynamic>>> _loadUserAccess(
      String userId) async {
    final out = <Map<String, dynamic>>[];
    try {
      final db = FirebaseBackend.firestore;
      final own = await db.collection('userAccess').doc(userId).get();
      if (own.exists && own.data() != null) {
        out.add({..._sanitizeMap(own.data()!), 'id': own.id});
      }
      final ownData = out.isEmpty ? null : out.first;
      final role = ownData?['role'] as String?;
      final panel = ownData?['panelAccess'] as bool? ?? false;
      final staff = role == 'superAdmin' ||
          role == 'admin' ||
          (role == 'moderator' && panel);
      if (staff) {
        final snap = await db.collection('userAccess').get();
        return snap.docs
            .map((d) => {..._sanitizeMap(d.data()), 'id': d.id})
            .toList();
      }
    } catch (_) {}
    return out;
  }

  static Future<bool> createUserDoc(Map<String, dynamic> userMap) async {
    if (!enabled) return false;
    final id = (userMap['id'] as String?) ?? '';
    if (id.isEmpty) return false;
    try {
      final data = Map<String, dynamic>.from(userMap)..remove('password');
      await FirebaseBackend.setDoc('users', id, data);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// دمج قائمة المستخدمين العامة (من السحابة) مع الكاش المحلي:
  /// السحابة هي المصدر (الاسم والدور)، بس الباسورد المحلي
  /// (للمستخدمين اللي دخلوا من الجهاز ده قبل كده) بيتحفظ —
  /// عشان الدخول الأوفلاين لنفس الجهاز يفضل شغال. الباسوردات
  /// أصلاً مش موجودة في السحابة (بتتجرّد عند الرفع).
  static List<Map<String, dynamic>> mergePublicUsers(
    List<Map<String, dynamic>> local,
    List<Map<String, dynamic>> cloud, {
    Set<String> keepLocalOnlyIds = const {},
  }) {
    final localById = {
      for (final u in local) (u['id'] as String?) ?? '': u,
    };
    final merged = cloud.map((c) {
      final out = Map<String, dynamic>.from(c);
      final pw = (localById[out['id']] as Map?)?['password'];
      if (pw is String && pw.isNotEmpty) out['password'] = pw;
      return out;
    }).toList();
    // مستخدم محلي لسه ما اترفعش (اتسجّل والشبكة واقعة) واتدخل
    // باسمه على الجهاز ده: يتساب في القايمة عشان ما يضيعش —
    // الدفع التالي هيرفعه. أي مستخدم محلي تاني مش في السحابة
    // (اتمسح من الكونسول مثلاً) بيتساب ممسوح.
    final cloudIds = {for (final c in cloud) (c['id'] as String?) ?? ''};
    for (final u in local) {
      final id = (u['id'] as String?) ?? '';
      if (id.isNotEmpty &&
          !cloudIds.contains(id) &&
          keepLocalOnlyIds.contains(id)) {
        merged.add(Map<String, dynamic>.from(u));
      }
    }
    return merged;
  }

  /// محادثات المستخدم الحالي بس (خصوصية): الطاقم بيقرا الكل،
  /// والمستخدم العادي بيقرا عضوياته + الشات العالمي — باستعلامين
  /// مفلترين، لأن قراءة مجموعة المحادثات كلها من غير شرط
  /// بتترفض من القواعد (القواعد مش فلتر).
  static Future<List<Map<String, dynamic>>> _loadVisibleConversations(
    String? userId,
    bool isStaff,
  ) async {
    final db = FirebaseBackend.firestore;
    final byId = <String, Map<String, dynamic>>{};
    Future<void> addQuery(Query<Map<String, dynamic>> q) async {
      try {
        final snap = await q.get();
        for (final d in snap.docs) {
          byId[d.id] = {..._sanitizeMap(d.data()), 'id': d.id};
        }
      } catch (_) {}
    }
    if (isStaff) {
      await addQuery(db.collection('conversations'));
    } else if (userId != null && userId.isNotEmpty) {
      await addQuery(db
          .collection('conversations')
          .where('memberIds', arrayContains: userId));
      await addQuery(
          db.collection('conversations').where('isGlobal', isEqualTo: true));
    }
    return byId.values.toList();
  }

  /// إشعارات المستخدم الحالي بس (خصوصية): قراءة المجموعة
  /// كلها من غير شرط بتترفض من القواعد (القواعد مش فلتر —
  /// أي مستند مش مقروء للقارئ بيبوّظ الاستعلام كله)،
  /// فالمستخدم العادي كان بيشوف صفر إشعارات دايماً
  /// (عطل حي 1.5.3+39: طلب المراسلة مبيوصلش للمستلم
  /// لا شارة ولا إدخال). الاستعلامات هنا مطابقة للقاعدة:
  /// targetUserId == أنا، أو null، أو category == 'staff' للطاقم.
  static Future<List<Map<String, dynamic>>> _loadVisibleNotifications(
    String? userId,
    bool isStaff,
    bool isAdmin,
  ) async {
    final db = FirebaseBackend.firestore;
    final byId = <String, Map<String, dynamic>>{};
    Future<void> addQuery(Query<Map<String, dynamic>> q) async {
      try {
        final snap = await q.get();
        for (final d in snap.docs) {
          byId[d.id] = {..._sanitizeMap(d.data()), 'id': d.id};
        }
      } catch (_) {}
    }
    if (isAdmin) {
      await addQuery(db.collection('notifications'));
      return byId.values.toList();
    }
    if (userId != null && userId.isNotEmpty) {
      await addQuery(db
          .collection('notifications')
          .where('targetUserId', isEqualTo: userId));
      await addQuery(db
          .collection('notifications')
          .where('targetUserId', isEqualTo: null));
    }
    if (isStaff) {
      await addQuery(db
          .collection('notifications')
          .where('category', isEqualTo: 'staff'));
    }
    return byId.values.toList();
  }

  /// قراءة بيانات المحادثات الوصفية بس (من غير رسايلها) —
  /// للتحديث الخفيف عند تغيير محادثة: 3 مستندات تقريباً بدل
  /// إعادة قراءة كل المجموعات + كل الرسايل.
  static Future<List<Map<String, dynamic>>> loadConversations({
    String? userId,
    bool isStaff = false,
  }) async {
    if (!enabled) return [];
    return _loadVisibleConversations(userId, isStaff);
  }

  // ================= القراءة الكاملة =================

  /// قراءة كل حالة التطبيق من Firestore، بنفس شكل JSON اللي _save
  /// بيطلّعه (من غير المفاتيح المحلية). بترجع null لو المشروع فاضي
  /// (مفيش مستخدمين — أول تشغيل) أو لو القراءة فشلت — أو لو مفيش
  /// جلسة أصلاً (من غير مستخدم مفيش تحميل سحابي كامل؛ البيانات
  /// العامة بتتقرا بـ loadPublicPreLogin لوحدها).
  static Future<Map<String, dynamic>?> loadSnapshot({
    String? userId,
    bool isStaff = false,
    bool isAdmin = false,
  }) async {
    if (!enabled) return null;
    if (userId == null || userId.isEmpty) return null;
    try {
      final db = FirebaseBackend.firestore;
      final data = <String, dynamic>{};

      // كل القوائم — قراءة واحدة لكل مجموعة. كل مجموعة بتتقرا
      // لوحدها: مجموعة مقفولة للطاقم (بلاغات/سجل نشاط) ممكن
      // تترفض قبل الدخول — بتتخطى بدل ما تبوّظ كل القراءة.
      for (final entry in listCollections.entries) {
        List<Map<String, dynamic>> docs;
        if (entry.key == 'userAccess') {
          // سجلات الوصول: القايمة الكاملة للطاقم بس؛ المستخدم
          // العادي بياخد سجله هو بس (القاعدة بتمنع القايمة عليه).
          docs = await _loadUserAccess(userId);
        } else if (entry.key == 'users') {
          // مستند users بقى خاص: كل واحد يقرا مستنده هو بس،
          // والطاقم يقرا الكل (الدليل العام في publicProfiles).
          docs = await _loadUsers(userId, isStaff);
        } else if (entry.key == 'conversations') {
          // المحادثات بتتقرا مفلترة على القارئ (خصوصية) — مش
          // قراءة كل المجموعة.
          docs = await _loadVisibleConversations(userId, isStaff);
        } else if (entry.key == 'notifications') {
          // الإشعارات بتتقرا مفلترة على القارئ — قراءة كل
          // المجموعة بتترفض من القواعد (عطل حي 1.5.3+39).
          docs =
              await _loadVisibleNotifications(userId, isStaff, isAdmin);
        } else {
          try {
            final snap = await db.collection(entry.value).get();
            docs = snap.docs
                .map((d) => {..._sanitizeMap(d.data()), 'id': d.id})
                .toList();
          } catch (_) {
            docs = [];
          }
        }
        if (entry.key == 'conversations') {
          // الرسائل في subcollection مستقلة — بتتجمع هنا.
          // ملحوظة: collectionGroup('messages') كان مرفوض من
          // القواعد (permission-denied) فالرسايل كانت بتوصل صفر
          // دايماً — القراءة المباشرة لكل subcollection هي اللي
          // بتشتغل.
          for (final conv in docs) {
            final convId = conv['id'] as String?;
            if (convId == null) {
              conv['messages'] = [];
              continue;
            }
            List<Map<String, dynamic>> msgs = [];
            try {
              final msgsSnap = await db
                  .collection('conversations')
                  .doc(convId)
                  .collection('messages')
                  .get();
              msgs = msgsSnap.docs
                  .map((m) => {..._sanitizeMap(m.data()), 'id': m.id})
                  .toList();
            } catch (_) {
              msgs = [];
            }
            // الترتيب الزمني زي ما المخزن متعود عليه.
            msgs.sort((a, b) => _timeOf(a).compareTo(_timeOf(b)));
            conv['messages'] = msgs;
          }
        }
        data[entry.key] = docs;
      }

      // الإعدادات المفردة.
      try {
        final settingsSnap = await db
            .collection(_settingsCollection)
            .doc(_settingsDoc)
            .get();
        if (settingsSnap.exists) {
          data.addAll(_sanitizeMap(settingsSnap.data()!));
        }
      } catch (_) {}
      // مشروع فاضي = مفيش مستخدمين أصلاً.
      final users = data['users'] as List?;
      if (users == null || users.isEmpty) return null;
      return data;
    } catch (e) {
      return null;
    }
  }

  /// تنظيف خريطة جاية من Firestore: أي Timestamp (مثلاً من
  /// FieldValue.serverTimestamp في مستند المستخدم) بيتحوّل لنص ISO
  /// عشان الـ JSON يفضل صالح للمقارنة والتخزين المحلي.
  static Map<String, dynamic> _sanitizeMap(Map<String, dynamic> map) {
    final out = <String, dynamic>{};
    for (final entry in map.entries) {
      out[entry.key] = _sanitizeValue(entry.value);
    }
    return out;
  }

  static dynamic _sanitizeValue(dynamic value) {
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is Map<String, dynamic>) return _sanitizeMap(value);
    if (value is Map) {
      return value.map(
        (k, v) => MapEntry(k.toString(), _sanitizeValue(v)),
      );
    }
    if (value is List) return value.map(_sanitizeValue).toList();
    return value;
  }

  static DateTime _timeOf(Map<String, dynamic> m) {
    final raw = m['time'];
    if (raw is String) {
      return DateTime.tryParse(raw) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  // ================= الكتابة (diff) =================

  /// رفع فرق الحالة للسحابة: بيقارن النسخة الجديدة بآخر نسخة متزامنة
  /// وبيكتب بس الكيانات اللي اتغيرت (أو اتمسحت). لو oldJson بـ null
  /// بيرفع كل حاجة (أول مزامنة).
  /// بترجع true لو كل الكتابات نجحت، وfalse لو أي مجموعة فشلت
  /// (والمخزن بيسيب الأساس قديم عشان الفرق يترفع تاني).
  // هوية الكاتب الحالي — بيظبطها المخزن قبل كل رفع، عشان
  // الرفع ما يحاولش كتابة مستند القواعد بتمنعه (كتابة مرفوضة
  // واحدة بتبوّظ الدفعة كلها فمستندات مسموحة تانية مبتتكتبش —
  // وده اللي كان بيمنع مستند مستخدم جديد يتكوّن: الدفعة كانت
  // فيها تحديث لمستند المالك فاترفضت كلها).
  // ملحوظة: دي هوية الدور الحقيقي (مش دور جلسة التصريح) —
  // القواعد بتعرف الدور الحقيقي بس.
  static String? writerUserId;
  static bool writerIsStaff = false;
  static bool writerIsAdmin = false;

  /// حقول الوصول الحساسة — لازم تبقى في userAccess بس، مش في
  /// مستند users العام. (نفس قايمة ChatUser.accessFieldNames.)
  static const Set<String> _accessUserKeys = {
    'role',
    'panelAccess',
    'modPermissions',
    'isBanned',
    'banReason',
    'banUntil',
    'isBlocked',
    'isMuted',
    'supportBlocked',
    'isHiddenFromUsers',
    'securityQuestion',
    'securityAnswer',
    'fcmTokens',
    'fcmTokenUpdatedAt',
    'features',
    'inviteCodeUsed',
    'inviteCodeId',
  };
  static bool writerIsSuperAdmin = false;
  static bool writerPanelAccess = false;
  static Map<String, bool> writerModPerms = {};
  static String writerRole = 'user';
  static Map<String, bool> writerFeatures = {};
  /// آخر خطأ رفع (للتشخيص — الأخطاء كانت بتتبلع بصمت فمشاكل
  /// الحفظ زي صلاحيات المودريتور مكنتش بتبان خالص).
  static String? lastPushError;

  // ---------- السجلات الإلحاقية (نشاط/نقاط/تغيير أسماء) ----------
  // القواعد بتسمح بالإنشاء بس (مفيش update) — والمشكلة إن أساس
  // المقارنة (oldJson) مبيشوفش المجموعات دي: قراءة activityLog
  // للطاقم بس، ولقطة البداية بتتاخد والتوكن بيتبدّل من مجهول
  // لحقيقي. فكل سجل محلي بيبان «جديد» والـ set على مستند موجود
  // بيترفض كـ update — وبيتكرر كل جلسة (3 أخطاء أول كل جلسة).
  // الحل (عميل بس، من غير أي تغيير في القواعد): ids السجلات
  // اللي اترفعت بنجاح — أو اتأكد إنها موجودة أصلاً — بتتحفظ
  // محلياً وpushDiff بيتخطاها. مش add: الـ add كان هيعمل نسخة
  // جديدة من نفس السجل في كل مزامنة (العميل عمره ما يعرف إنه
  // موجود أصلاً)، ومش update في القواعد: أي مسجّل كان هيقدر
  // يعيد كتابة أي سجل (يمسح أفعاله أو يزوّر نقاطه).
  static const Set<String> appendOnlyCollections = {
    'activityLog',
    'pointsLog',
    'nameChangeHistory',
  };

  /// ids تجريبية (بذرة) مبتترفعش أبداً — موجودة في السحابة أصلاً
  /// أو بيانات عرض، ورفعها بيرجع permission-denied كل جلسة.
  static const Set<String> demoLogIds = {'log0'};

  static const String _uploadedLogIdsKey = 'cloudsync_uploaded_log_ids';
  static const int _maxUploadedLogIds = 1000;

  /// ids السجلات الإلحاقية اللي اتأكد رفعها (أو وجودها) — بتتحفظ
  /// في SharedPreferences فتفضل عبر الجلسات (حالة رفع لكل جهاز).
  static final Set<String> _uploadedLogIds = <String>{};
  static bool _uploadedLogIdsLoaded = false;

  /// هل الكاتب الحالي مسموح له بالإنشاء في المجموعات الإلحاقية
  /// دلوقتي؟ (مرآة lockdownAllows() من القواعد — بيظبطها المخزن
  /// قبل كل رفع. null = حالة الإغلاق لسه مش معروفة → محافظ:
  /// رفض الإذن ميتفسّرش «موجود أصلاً».)
  static bool? lockdownCreateAllowed;

  static Future<void> ensureUploadedLogIdsLoaded() async {
    if (_uploadedLogIdsLoaded) return;
    _uploadedLogIdsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_uploadedLogIdsKey);
      if (saved != null) _uploadedLogIds.addAll(saved);
    } catch (_) {
      // التخزين المحلي مش متاح — المجموعة بتفضل فاضية والرفع
      // هيتعاد (آمن: أسوأ حاجة خطأ إذن متكرر مش فقد بيانات).
    }
  }

  static Future<void> _persistUploadedLogIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _uploadedLogIdsKey,
        _uploadedLogIds.toList(),
      );
    } catch (_) {}
  }

  /// هل السجل ده يتخطى في الرفع؟ (اترفع قبل كده، أو id تجريبي).
  static bool shouldSkipLogUpload(String key, String id) {
    if (!appendOnlyCollections.contains(key)) return false;
    if (demoLogIds.contains(id)) return true;
    return _uploadedLogIds.contains(id);
  }

  /// تصنيف نتيجة كتابة سجل إلحاقي — pure للاختبار.
  /// رفض الإذن (والإنشاء مسموح بالقواعد) معناه المستند موجود
  /// أصلاً: الـ set على مستند موجود = update، ومفيش update
  /// في القواعد. أي خطأ تاني (شبكة مثلاً) → إعادة لاحقاً.
  static LogUploadOutcome classifyLogWriteResult(
    Object? error, {
    required bool createAllowed,
  }) {
    if (error == null) return LogUploadOutcome.uploaded;
    if (error is FirebaseException &&
        error.code == 'permission-denied' &&
        createAllowed) {
      return LogUploadOutcome.alreadyExists;
    }
    return LogUploadOutcome.retry;
  }

  /// سجّل id كمرفوع (مع سقف عشان المجموعة متكبرش للأبد —
  /// السجلات نفسها بتتقصّر في المخزن فالقديم مبيظهرش تاني).
  static void _markLogUploaded(String id) {
    _uploadedLogIds.add(id);
    while (_uploadedLogIds.length > _maxUploadedLogIds) {
      _uploadedLogIds.remove(_uploadedLogIds.first);
    }
  }

  @visibleForTesting
  static void markLogUploadedForTest(String id) => _markLogUploaded(id);

  @visibleForTesting
  static void resetUploadedLogIdsForTest() {
    _uploadedLogIds.clear();
    _uploadedLogIdsLoaded = false;
  }

  @visibleForTesting
  static Set<String> get uploadedLogIdsForTest =>
      Set<String>.unmodifiable(_uploadedLogIds);

  @visibleForTesting
  static Future<void> persistUploadedLogIdsForTest() =>
      _persistUploadedLogIds();

  /// هل الكاتب الحالي يقدر يتصرّف في رسايل غيره (حذف/تعديل)؟
  /// = أدمن/مالك، أو مودريتور معاه صلاحية حذف الرسايل الفردية.
  static bool get _writerCanActOnOthersMessages =>
      writerIsAdmin || (writerModPerms['deleteAnyMessage'] ?? false);

  /// مفاتيح الحقول اللي اتغيرت بين نسختين من نفس الكيان.
  static Set<String> _changedKeys(dynamic oldEntity, dynamic newEntity) {
    final oldMap = oldEntity as Map? ?? {};
    final newMap = newEntity as Map? ?? {};
    final keys = <String>{
      ...oldMap.keys.map((k) => k.toString()),
      ...newMap.keys.map((k) => k.toString()),
    };
    return keys
        .where((k) => jsonEncode(oldMap[k]) != jsonEncode(newMap[k]))
        .toSet();
  }

  /// هل الكتابة دي مسموحة للكاتب الحالي حسب قواعد Firestore؟
  /// (مطابقة للقواعد في firestore.rules — أي اختلاف بينهم
  /// بيرجع الرفض يبوّظ الدفعات.)
  /// للاختبار فقط: مرآة _canWrite (الخاص) — عشان اختبار بوابة
  /// الكتابة من غير Firestore (الإرسال لغير الطاقم، 1.5.3+38).
  static bool canWriteForTest({
    required String key,
    required String id,
    required bool isDelete,
    required bool isNew,
    dynamic oldEntity,
    dynamic newEntity,
  }) =>
      _canWrite(
        key: key,
        id: id,
        isDelete: isDelete,
        isNew: isNew,
        oldEntity: oldEntity,
        newEntity: newEntity,
      );

  static bool _canWrite({
    required String key,
    required String id,
    required bool isDelete,
    required bool isNew,
    dynamic oldEntity,
    dynamic newEntity,
  }) {
    if (isDelete) {
      switch (key) {
        case 'users':
          return writerIsSuperAdmin; // حذف مستخدم = المالك بس
        case 'userAccess':
          return writerIsSuperAdmin; // حذف سجل وصول = المالك بس
        case 'banRecords':
          return writerIsAdmin ||
              (writerModPerms['banUsers'] ?? false);
        case 'chatRequests':
          return writerIsStaff;
        case 'groupDirectory':
          return writerIsStaff ||
              (oldEntity as Map?)?['createdBy'] == writerUserId;
        case 'statuses':
          return (oldEntity as Map?)?['userId'] == writerUserId;
        case 'pairBlocks':
          return true; // أي مسجّل
        default:
          return writerIsAdmin;
      }
    }
    switch (key) {
      case 'users':
        // الإنشاء: المستخدم نفسه بس، ومن غير أي حقل وصول حساس
        // (الدور والصلاحيات والحظر وسؤال الأمان في userAccess).
        if (isNew) {
          if (id != writerUserId) return false;
          final m = newEntity as Map?;
          if (m == null) return false;
          return !m.keys.any(_accessUserKeys.contains);
        }
        if (writerIsSuperAdmin) return true;
        if (id != writerUserId) return false;
        // تعديل بروفايله هو بس، ومن غير ما يغيّر أي حقل وصول
        // حساس أو حقل بيديره التطبيق/المالك (دي للمالك بس).
        const protected = [
          'role',
          'isBanned',
          'banReason',
          'banUntil',
          'isBlocked',
          'isMuted',
          'supportBlocked',
          'isHiddenFromUsers',
          'panelAccess',
          'modPermissions',
          'securityQuestion',
          'securityAnswer',
          'fcmTokens',
          'fcmTokenUpdatedAt',
          'features',
          'inviteCodeUsed',
          'inviteCodeId',
          'memberNumber',
          'isVerified',
          'joinedAt',
          'username',
          'previousUsernames',
        ];
        final oldMap = oldEntity as Map? ?? {};
        final newMap = newEntity as Map? ?? {};
        for (final f in protected) {
          if (jsonEncode(oldMap[f]) != jsonEncode(newMap[f])) {
            // استثناء واحد: تثبيت authUid لأول مرة (مستند قديم
            // من غيره) — القاعدة بتسمح بيه لو بيساوي الـ uid بتاعي.
            if (f == 'authUid' &&
                (oldMap[f] == null || oldMap[f] == '') &&
                newMap[f] != null &&
                newMap[f] != '') {
              continue;
            }
            return false;
          }
        }
        return true;
      case 'publicProfiles':
        // البروفايل العام: الإنشاء لصاحبه بالحقول العامة، والتعديل
        // لصاحبه بالحقول العامة من غير 'username' (اسم المستخدم
        // مقفول: المالك بس بيغيّره)، والحذف للمالك بس.
        if (isDelete) return writerIsSuperAdmin;
        if (isNew) {
          if (id != writerUserId) return false;
          final m = newEntity as Map?;
          if (m == null) return false;
          return m.keys.every(ChatUser.profileFieldNames.contains);
        }
        if (writerIsSuperAdmin) return true;
        if (id != writerUserId) return false;
        final changed = _changedKeys(oldEntity, newEntity);
        return changed.every(ChatUser.profileUpdateFieldNames.contains);
      case 'userAccess':
        // سجل الوصول: الإنشاء للمستخدم نفسه بس، بالافتراضي غير
        // المميّز — أو بوت المالك 'me' (المالك بيتأسس superAdmin).
        if (isNew) {
          if (id != writerUserId) return false;
          final m = newEntity as Map?;
          if (m == null) return false;
          final role = m['role'] as String?;
          if (role == 'superAdmin') return id == 'me';
          if (role != 'user') return false;
          if (m['panelAccess'] == true) return false;
          final perms = m['modPermissions'];
          if (perms is Map && perms.isNotEmpty) return false;
          for (final f in [
            'isBanned',
            'isBlocked',
            'isMuted',
            'supportBlocked',
            'isHiddenFromUsers',
          ]) {
            if (m[f] == true) return false;
          }
          if (m['banReason'] != null || m['banUntil'] != null) return false;
          // المميزات: فاضية، أو من كود دعوة (القاعدة بتتحقق
          // إنها مطابقة لمميزات الكود في السحابة).
          final feats = m['features'];
          if (feats is Map &&
              feats.isNotEmpty &&
              (m['inviteCodeUsed'] == null || m['inviteCodeUsed'] == '')) {
            return false;
          }
          return true;
        }
        if (writerIsSuperAdmin) return true;
        // مودريتور بصلاحية حظر: يعدّل حقول الحظر بس.
        if (writerModPerms['banUsers'] == true) {
          final changed = _changedKeys(oldEntity, newEntity);
          if (changed.isNotEmpty &&
              changed.every((k) => const [
                    'isBanned',
                    'banReason',
                    'banUntil',
                  ].contains(k))) {
            return true;
          }
        }
        // مودريتور بصلاحية كتم: يعدّل isMuted بس.
        if (writerModPerms['muteUsers'] == true) {
          final changed = _changedKeys(oldEntity, newEntity);
          if (changed.isNotEmpty && changed.every((k) => k == 'isMuted')) {
            return true;
          }
        }
        // المستخدم نفسه: توكنات الإشعارات بس.
        if (id == writerUserId) {
          final changed = _changedKeys(oldEntity, newEntity);
          if (changed.isNotEmpty &&
              changed.every((k) =>
                  k == 'fcmTokens' || k == 'fcmTokenUpdatedAt')) {
            return true;
          }
        }
        return false;
      case 'conversations':
        // مرآة قواعد conversations (firestore.rules) — أي كتابة
        // القواعد بتمنعها بتتخطى هنا عشان ما تبوّظش الدفعة.
        final convNew = newEntity as Map?;
        if (isNew) {
          if (writerIsStaff) return true;
          final members = convNew?['memberIds'];
          final isGlobal = convNew?['isGlobal'] == true;
          final isArchived = convNew?['isArchived'] == true;
          return members is List &&
              members.contains(writerUserId) &&
              !isGlobal &&
              !isArchived;
        }
        if (writerIsAdmin) return true;
        final oldMap = oldEntity as Map? ?? {};
        final newMap = convNew ?? {};
        final oldMembers = oldMap['memberIds'];
        final newMembers = newMap['memberIds'];
        if (oldMembers is! List || newMembers is! List) return false;
        if (!oldMembers.contains(writerUserId) ||
            !newMembers.contains(writerUserId)) {
          return false;
        }
        final changed = _changedKeys(oldEntity, newEntity);
        // إرسال رسالة (1.5.3+38): تغيير 'messages' بس مش تعديل
        // على مستند المحادثة — القواعد بتسمح لأي عضو ينشئ رسالة
        // باسمه في الـ subcollection، وميرج الميتا في
        // _pushConversation بيكتب نفس القيم (no-op) فمبيترفضش.
        // من غير الاستثناء ده أي مستخدم عادي مبيقدرش يبعت ولا
        // رسالة (عطل حي: mosta9 بيبعت والرسالة بتختفي بعد الريلود
        // من غير أي خطأ — القفل ده دخل في 1.4.10 مع قفل الحقول،
        // ورسالة mosta1 اللي في السحابة أقدم منه). الميتا بتتفصل
        // عن الرسايل: أي تغيير ميتا لسه بيتحكم بالقواعد اللي تحت.
        final metaChanged = changed.where((k) => k != 'messages').toSet();
        if (metaChanged.isEmpty) return true;
        // تغيير العضوية مسموح لصاحبه بس (يضيف/يشيل نفسه)،
        // ومن غير أي تغيير تاني في المستند.
        final added = newMembers.where((m) => !oldMembers.contains(m));
        final removed = oldMembers.where((m) => !newMembers.contains(m));
        final memberOnly = added.every((m) => m == writerUserId) &&
            removed.every((m) => m == writerUserId);
        if (memberOnly && metaChanged.every((k) => k == 'memberIds')) {
          return true;
        }
        // الميتا: التثبيت والكتم بس — والتثبيت للي معاه صلاحية
        // (طاقم، أو مودريتور، أو ميزة pinMessages).
        if (metaChanged.every((k) => k == 'pinnedMessageId' || k == 'isMuted')) {
          if (!metaChanged.contains('pinnedMessageId')) return true;
          return writerIsStaff ||
              writerRole == 'moderator' ||
              (writerFeatures['pinMessages'] ?? false);
        }
        return false;
      case 'pairBlocks':
      case 'chatRequests':
      case 'polls':
        return true; // أي مسجّل
      case 'tickets':
        if (isNew) return true;
        return writerIsAdmin ||
            (writerModPerms['replyTickets'] ?? false) ||
            (oldEntity as Map?)?['userId'] == writerUserId;
      case 'notifications':
        if (isNew) return true;
        return (oldEntity as Map?)?['targetUserId'] == writerUserId;
      case 'statuses':
        if (isNew) return true;
        return (oldEntity as Map?)?['userId'] == writerUserId;
      case 'reports':
        return isNew ||
            writerIsAdmin ||
            (writerModPerms['manageReports'] ?? false);
      case 'featureRequests':
        return isNew || writerIsAdmin;
      case 'activityLog':
      case 'pointsLog':
      case 'nameChangeHistory':
        return isNew; // مفيش قاعدة تعديل أصلاً — الإنشاء بس
      case 'banRecords':
        return writerIsAdmin || (writerModPerms['banUsers'] ?? false);
      case 'accessGrants':
        return writerIsSuperAdmin;
      case 'groupDirectory':
        if (isNew) {
          return writerIsStaff ||
              (newEntity as Map?)?['createdBy'] == writerUserId;
        }
        if (writerIsStaff) return true;
        // أي مسجّل يقدر يغيّر عدد الأعضاء بس، بمقدار 1
        // (انضمام/مغادرة) — أي تغيير تاني في المدخل مرفوض.
        final oldMap = Map<String, dynamic>.from(oldEntity as Map? ?? {});
        final newMap = Map<String, dynamic>.from(newEntity as Map? ?? {});
        final oldCount = oldMap.remove('memberCount');
        final newCount = newMap.remove('memberCount');
        if (jsonEncode(oldMap) != jsonEncode(newMap)) return false;
        final o = oldCount is int ? oldCount : 0;
        final n = newCount is int ? newCount : 0;
        return (n - o).abs() == 1;
      default:
        return writerIsAdmin;
    }
  }

  static Future<bool> pushDiff(
    Map<String, dynamic>? oldJson,
    Map<String, dynamic> newJson,
  ) async {
    if (!enabled) return true;
    await ensureUploadedLogIdsLoaded();
    try {
      final db = FirebaseBackend.firestore;
      var allOk = true;

      // القوائم — مقارنة لكل كيان على حدة، ودفعة مستقلة لكل
      // مجموعة (عشان رفض مجموعة واحدة — قواعد أمان مثلاً — ما
      // يبوّظش مزامنة باقي المجموعات).
      for (final entry in listCollections.entries) {
        final key = entry.key;
        final writer = _BatchWriter(db);
        final coll = db.collection(entry.value);
        final oldList = (oldJson?[key] as List?) ?? [];
        final newList = (newJson[key] as List?) ?? [];
        final oldById = {for (final e in oldList) _entityId(e): e};
        final newById = {for (final e in newList) _entityId(e): e};

        // السجلات الإلحاقية (نشاط/نقاط/تغيير أسماء) بتترفع مستند
        // مستند مش دفعة واحدة — شوف _pushAppendOnlyLogs.
        if (appendOnlyCollections.contains(key)) {
          if (!await _pushAppendOnlyLogs(
            coll: coll,
            oldById: oldById,
            newById: newById,
            key: key,
          )) {
            allOk = false;
          }
          continue;
        }

        for (final id in newById.keys) {
          final oldEntity = oldById[id];
          final newEntity = newById[id]!;
          if (oldEntity != null &&
              jsonEncode(oldEntity) == jsonEncode(newEntity)) {
            continue; // ما اتغيرش — مش محتاج كتابة.
          }
          // كتابة ممنوعة على الكاتب ده بتتخطى — عشان ما تبوّظش
          // الدفعة كلها (atomic) وتمنع كتابات مسموحة تانية.
          if (!_canWrite(
            key: key,
            id: id,
            isDelete: false,
            isNew: oldEntity == null,
            oldEntity: oldEntity,
            newEntity: newEntity,
          )) {
            continue;
          }
          if (key == 'conversations') {
            await _pushConversation(
              coll, writer, oldEntity, newEntity as Map<String, dynamic>,
            );
          } else {
            await writer.set(
              coll.doc(id),
              _toFirestoreMap(newEntity as Map<String, dynamic>),
            );
          }
        }
        for (final id in oldById.keys) {
          if (!newById.containsKey(id)) {
            // الهويات (مستخدمين/بروفايلات/وصول) مبتتمسحش أبداً
            // من الـ diff — الحذف بس بأمر إداري صريح (deleteUser)
            // بحذف مباشر. من غير الحارس ده أي عميل بقايمة محلية
            // ناقصة (بذرة تجريبية أو لقطة جزئية) بيمسح مستخدمين
            // حقيقيين من السحابة (عطل حي 1.5.3+39: 5 بروفايلات
            // + مستندات users + طلبات اتمسحت، واللوحة بقت شايفة
            // مستخدم واحد بس).
            if (key == 'users' ||
                key == 'publicProfiles' ||
                key == 'userAccess') {
              continue;
            }
            if (!_canWrite(
              key: key,
              id: id,
              isDelete: true,
              isNew: false,
              oldEntity: oldById[id],
            )) {
              continue;
            }
            await writer.delete(coll.doc(id));
          }
        }
        try {
          await writer.flush();
        } catch (e) {
          allOk = false;
          lastPushError = '[$key] $e';
          print('CloudSync: فشل رفع مجموعة $key: $e');
        }
      }

      // الإعدادات المفردة — دمج في مستند واحد (الأدمن بس —
      // كتابة مستخدم عادي للإعدادات مرفوضة وبتبوّظ الدفعة).
      final settingsWriter = _BatchWriter(db);
      final settingsChanged = <String, dynamic>{};
      for (final key in (writerIsAdmin ? settingsKeys : const <String>[])) {
        final oldVal = oldJson?[key];
        final newVal = newJson[key];
        if (jsonEncode(oldVal) != jsonEncode(newVal)) {
          // الأساس مفيهوش المفتاح والقيمة المحلية هي الافتراضي:
          // دي مش تغيير حقيقي — ده تحميل ناقص. متكتبهاش.
          if ((oldJson == null || !oldJson.containsKey(key)) &&
              jsonEncode(newVal) ==
                  jsonEncode(_settingsDefaults[key])) {
            continue;
          }
          settingsChanged[key] = newVal;
        }
      }
      if (settingsChanged.isNotEmpty) {
        await settingsWriter.set(
          db.collection(_settingsCollection).doc(_settingsDoc),
          _toFirestoreMap(settingsChanged),
          merge: true,
        );
      }


      try {
        await settingsWriter.flush();
      } catch (e) {
        allOk = false;
        lastPushError = '[settings] $e';
        print('CloudSync: فشل رفع الإعدادات: $e');
      }
      return allOk;
    } catch (e) {
      // فشل المزامنة مش بيوقّف التطبيق — الكاش المحلي هو الأساس
      // والمزامنة هتتعاد في أقرب حفظ تالي.
      lastPushError = e.toString();
      print('CloudSync: فشل الرفع: $e');
      return false;
    }
  }

  /// رفع السجلات الإلحاقية مستند مستند (مش دفعة واحدة): الدفعة
  /// ذرّية — رفض مستند واحد بيبوّظها كلها ومبيعرفناش أنهو مستند
  /// اللي اترفض، فالـ ids اللي نجحت مبتتسجّلش. الكتابة الفردية
  /// بتخلّي كل مستند يتسجّل لوحده: نجاح → uploaded، ورفض إذن
  /// (والإنشاء مسموح) → موجود أصلاً، وأي خطأ تاني → إعادة لاحقاً.
  /// الحذف مش موجود هنا أصلاً: _canWrite بيرجع false لأي حذف
  /// في المجموعات دي، فمفيش سجل إلحاقي بيتمسح من الـ diff.
  static Future<bool> _pushAppendOnlyLogs({
    required CollectionReference<Map<String, dynamic>> coll,
    required Map<String, dynamic> oldById,
    required Map<String, dynamic> newById,
    required String key,
  }) async {
    var allOk = true;
    var changed = false;
    for (final id in newById.keys) {
      final oldEntity = oldById[id];
      final newEntity = newById[id]!;
      if (oldEntity != null &&
          jsonEncode(oldEntity) == jsonEncode(newEntity)) {
        continue; // ما اتغيرش — مش محتاج كتابة.
      }
      if (shouldSkipLogUpload(key, id)) continue;
      if (!_canWrite(
        key: key,
        id: id,
        isDelete: false,
        isNew: oldEntity == null,
        oldEntity: oldEntity,
        newEntity: newEntity,
      )) {
        continue;
      }
      final outcome = await _writeSingleLogDoc(
        coll,
        id,
        newEntity as Map<String, dynamic>,
      );
      switch (outcome) {
        case LogUploadOutcome.uploaded:
        case LogUploadOutcome.alreadyExists:
          _markLogUploaded(id);
          changed = true;
          break;
        case LogUploadOutcome.retry:
          allOk = false;
          lastPushError = '[$key] فشل رفع السجل $id';
          print('CloudSync: فشل رفع سجل $key/$id — هيتعاد لاحقاً');
          break;
      }
    }
    if (changed) await _persistUploadedLogIds();
    return allOk;
  }

  static Future<LogUploadOutcome> _writeSingleLogDoc(
    CollectionReference<Map<String, dynamic>> coll,
    String id,
    Map<String, dynamic> entity,
  ) async {
    try {
      await coll.doc(id).set(_toFirestoreMap(entity));
      return LogUploadOutcome.uploaded;
    } catch (e) {
      return classifyLogWriteResult(
        e,
        createAllowed: lockdownCreateAllowed ?? false,
      );
    }
  }

  /// محادثة: الميتاداتا في مستند المحادثة، والرسائل مستندات مستقلة
  /// في الـ subcollection — عشان رسالتين من جهازين في نفس اللحظة
  /// ما يمسحوش بعض.
  static Future<void> _pushConversation(
    CollectionReference<Map<String, dynamic>> coll,
    _BatchWriter writer,
    dynamic oldEntity,
    Map<String, dynamic> newEntity,
  ) async {
    final convId = newEntity['id'] as String;
    final meta = Map<String, dynamic>.from(newEntity)..remove('messages');
    if (oldEntity != null) {
      // مستند موجود: العضوية مبتتكتبش كاملة أبداً — نسخة قديمة
      // ممكن تمسح أعضاء اتضافوا من جهاز تاني. الإضافات بس
      // بتتدفع بـ arrayUnion، والمسح له مساراته المباشرة.
      final oldIds = ((oldEntity as Map?)?['memberIds'] as List?)
              ?.map((e) => e.toString())
              .toSet() ??
          {};
      final newIds = (meta['memberIds'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          [];
      final added = newIds.where((id) => !oldIds.contains(id)).toList();
      meta.remove('memberIds');
      // الميتا بتتكتب بس لو اتغيرت فعلاً (1.5.3+38): كتابة no-op
      // لنفس القيم ممكن القواعد ترفضها (حقل null مقابل غايب في
      // المستند) فتبوّظ الدفعة كلها وتمنع الرسايل — والرسالة
      // نفسها مش محتاجة أي كتابة على مستند المحادثة.
      final oldMeta = Map<String, dynamic>.from(oldEntity ?? {})
        ..remove('messages')
        ..remove('memberIds');
      final metaChanged = meta.keys.any(
          (k) => jsonEncode(oldMeta[k]) != jsonEncode(meta[k]));
      if (metaChanged) {
        await writer.set(
          coll.doc(convId),
          _toFirestoreMap(meta),
          merge: true,
        );
      }
      if (added.isNotEmpty) {
        await writer.set(
          coll.doc(convId),
          {'memberIds': FieldValue.arrayUnion(added)},
          merge: true,
        );
      }
    } else {
      // مستند جديد (أو غايب من الأساس): لازم نعرف الأول هل هو
      // جديد فعلاً ولا غايب من الأساس بس (عطل حي 1.5.3+39:
      // محادثة خاصة جديدة مبتظهرش للطرف التاني أبداً).
      // الميتا من غير memberIds بتترفض من قاعدة الإنشاء (لازم
      // الأعضاء فيها اسم المنشئ) فالدفعة كلها بتفشل والمستند
      // مبيتنشئش — والمنشئ بيشوفه محلياً بس.
      // - جديد فعلاً: كتابة كاملة (ميتا + أعضاء) في عملية
      //   واحدة — قاعدة الإنشاء بتشوف memberIds فبتسمح.
      //   آمنة لأن المستند جديد (مفيش أعضاء تتمسح).
      // - موجود فعلاً (أساس ناقص): مسار الدمج القديم — الميتا
      //   بدمج من غير memberIds، والعضوية إضافات بس بـ arrayUnion
      //   (بذرة محلية قديمة «me» كانت بتمسح كل الأعضاء من
      //   السحابة بكتابة كاملة — عطل حي 1.5.2).
      bool exists = false;
      try {
        exists = (await coll.doc(convId).get()).exists;
      } catch (_) {
        // القراءة اترفضت = المستند موجود ومش عضويتي — المسار الآمن.
        exists = true;
      }
      if (!exists) {
        await writer.set(
          coll.doc(convId),
          _toFirestoreMap(meta),
          merge: false,
        );
      } else {
        final metaNoMembers = Map<String, dynamic>.from(meta)
          ..remove('memberIds');
        await writer.set(
          coll.doc(convId),
          _toFirestoreMap(metaNoMembers),
          merge: true,
        );
        final ids = (meta['memberIds'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [];
        if (ids.isNotEmpty) {
          await writer.set(
            coll.doc(convId),
            {'memberIds': FieldValue.arrayUnion(ids)},
            merge: true,
          );
        }
      }
    }
    final msgsRef = coll.doc(convId).collection('messages');
    final oldMsgs = (oldEntity?['messages'] as List?) ?? [];
    final newMsgs = (newEntity['messages'] as List?) ?? [];
    final oldById = {for (final m in oldMsgs) _entityId(m): m};
    final newById = {for (final m in newMsgs) _entityId(m): m};
    for (final id in newById.keys) {
      final oldMsg = oldById[id];
      final newMsg = newById[id]!;
      if (oldMsg != null && jsonEncode(oldMsg) == jsonEncode(newMsg)) {
        continue;
      }
      // إنشاء رسالة باسم حد تاني ممنوع — بيتخطى عشان ما يبوّظش الدفعة.
      if (oldMsg == null &&
          !writerIsAdmin &&
          (newMsg as Map?)?['senderId'] != writerUserId) {
        continue;
      }
      // تعديل رسالة حد تاني ممنوع — بيتخطى عشان ما يبوّظش الدفعة.
      if (oldMsg != null &&
          !_writerCanActOnOthersMessages &&
          (oldMsg as Map?)?['senderId'] != writerUserId) {
        continue;
      }
      await writer.set(
        msgsRef.doc(id),
        _toFirestoreMap(newMsg as Map<String, dynamic>),
      );
    }
    for (final id in oldById.keys) {
      if (!newById.containsKey(id)) {
        final oldMsg = oldById[id];
        if (!_writerCanActOnOthersMessages &&
            (oldMsg as Map?)?['senderId'] != writerUserId) {
          continue;
        }
        await writer.delete(msgsRef.doc(id));
      }
    }
  }

  /// معرّف الكيان من الـ JSON (id ← code ← deviceId).
  static String _entityId(dynamic entity) {
    final map = entity as Map<String, dynamic>;
    return (map['id'] ?? map['code'] ?? map['deviceId'] ?? '').toString();
  }

  /// Firestore مش بيقبل قيم null جوه بعض الأنواع المتداخلة — التنظيف ده
  /// بيحوّل أي خريطة JSON عادية لخريطة صالحة للكتابة.
  static Map<String, dynamic> _toFirestoreMap(Map<String, dynamic> map) {
    return Map<String, dynamic>.from(map);
  }

  // ================= الاستماع اللحظي =================


  /// بدء الاستماع على كل المجموعات: أي تغيير من أي جهاز بينادي
  /// onRemoteChange (بعد debounce قصير عشان التغييرات المتتالية).
  /// بترجع الاشتراكات — لازم stopListeners() عند إغلاق المخزن.
  /// انضمام مباشر لمحادثة (arrayUnion على memberIds) — من غير
  /// الـ set الكامل اللي الـ diff بيعمله: الـ set على مستند
  /// موجود بيتقيّم كـ update، والقواعد بتمنع الـ update لغير
  /// العضو، فالانضمام لازم يبقى تحديث بيضيف نفسي بس.
  /// للجروب المقفول لازم محاولة انضمام (attempt) بكلمة المرور
  /// الصح — القواعد بتتحقق منها قبل ما تسمح.
  /// بيرجع خريطة المحادثة الكاملة (مع رسايلها) من السحابة
  /// لو نجح، أو null لو اترفض.
  static Future<Map<String, dynamic>?> joinConversation({
    required String convId,
    required String userId,
    String? passwordAttempt,
  }) async {
    if (!enabled) return null;
    final uid = FirebaseBackend.currentUid ?? '';
    final attempt = (passwordAttempt ?? '').trim();
    var attemptWritten = false;
    try {
      if (attempt.isNotEmpty && uid.isNotEmpty) {
        await FirebaseBackend.firestore
            .collection('conversations')
            .doc(convId)
            .collection('joinAttempts')
            .doc(uid)
            .set({
          'userId': userId,
          'passwordAttempt': attempt,
          'createdAt': DateTime.now().toIso8601String(),
        });
        attemptWritten = true;
      }
      await FirebaseBackend.updateDoc('conversations', convId, {
        'memberIds': FieldValue.arrayUnion([userId]),
      });
    } catch (_) {
      if (attemptWritten) {
        try {
          await FirebaseBackend.firestore
              .collection('conversations')
              .doc(convId)
              .collection('joinAttempts')
              .doc(uid)
              .delete();
        } catch (_) {}
      }
      return null;
    }
    if (attemptWritten) {
      try {
        await FirebaseBackend.firestore
            .collection('conversations')
            .doc(convId)
            .collection('joinAttempts')
            .doc(uid)
            .delete();
      } catch (_) {}
    }
    // اقرا المحادثة بعد الانضمام (بقيت عضو فمسموح).
    try {
      final doc = await FirebaseBackend.firestore
          .collection('conversations')
          .doc(convId)
          .get();
      if (!doc.exists) return null;
      final map = _sanitizeMap(doc.data()!);
      map['id'] = doc.id;
      final msgsSnap = await FirebaseBackend.firestore
          .collection('conversations')
          .doc(convId)
          .collection('messages')
          .get();
      map['messages'] = msgsSnap.docs
          .map((d) => {..._sanitizeMap(d.data()), 'id': d.id})
          .toList();
      return map;
    } catch (_) {
      return null;
    }
  }

  /// مغادرة محادثة مباشرة (arrayRemove) — من غير ما تمر على pushDiff.
  /// بترجع true لو اتنفذت، false لو اترفضت (قواعد/شبكة).
  static Future<bool> leaveConversation({
    required String convId,
    required String userId,
  }) async {
    if (!enabled) return false;
    try {
      await FirebaseBackend.updateDoc('conversations', convId, {
        'memberIds': FieldValue.arrayRemove([userId]),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// قراءة تصريح واحد بالكود مباشرة (من غير list) — للمستخدم
  /// العادي اللي القواعد بتمنعه يعمل list على accessGrants.
  /// الكود نفسه هو السر: لازم تعرفه عشان تطلبه.
  static Future<Map<String, dynamic>?> getAccessGrantByCode(
      String code) async {
    if (!enabled) return null;
    try {
      final doc = await FirebaseBackend.firestore
          .collection('accessGrants')
          .doc(code.trim().toUpperCase())
          .get();
      if (!doc.exists) return null;
      final map = _sanitizeMap(doc.data()!);
      map['id'] = doc.id;
      return map;
    } catch (_) {
      return null;
    }
  }

  /// تسجيل استخدام تصريح مباشرة (usesCount +1) — من غير pushDiff
  /// (اللي بيرفض كتابة غير السوبر أدمن على accessGrants).
  /// القواعد بتسمح بيها بس لو التغيير هو الاستخدام وبس.
  static Future<bool> recordGrantUse({
    required String grantId,
    required int usesCount,
    required String lastUsedAt,
    required String lastUsedBy,
  }) async {
    if (!enabled) return false;
    try {
      await FirebaseBackend.updateDoc('accessGrants', grantId, {
        'usesCount': usesCount,
        'lastUsedAt': lastUsedAt,
        'lastUsedBy': lastUsedBy,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// قراءة كود أدمن لمرة واحدة مباشرة بالكود (من غير list) —
  /// للمستخدم الجديد اللي القواعد بتمنعه يعمل list على adminCodes.
  static Future<Map<String, dynamic>?> getAdminCode(String code) async {
    if (!enabled) return null;
    try {
      final doc = await FirebaseBackend.firestore
          .collection('adminCodes')
          .doc(code.trim().toUpperCase())
          .get();
      if (!doc.exists) return null;
      final map = _sanitizeMap(doc.data()!);
      map['id'] = doc.id;
      return map;
    } catch (_) {
      return null;
    }
  }

  /// استهلاك كود أدمن (حذف مباشر) — بعد إنشاء الحساب بيه.
  /// القواعد بتسمح بالحذف للي معاه الكود (الكود نفسه هو السر).
  static Future<bool> consumeAdminCode(String code) async {
    if (!enabled) return false;
    try {
      await FirebaseBackend.firestore
          .collection('adminCodes')
          .doc(code.trim().toUpperCase())
          .delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  static void startListeners(
    void Function() onRemoteChange, [
    List<String> conversationIds = const [],
    void Function(String convId, Map<String, dynamic> msg)?
        onMessageDoc,
    void Function(String convId, String msgId)? onMessageRemoved,
    String? userId,
    bool isStaff = false,
    bool isAdmin = false,
    // تغيير بيانات محادثة (عنوان/أعضاء/آخر رسالة): تحديث خفيف
    // للبيانات الوصفية بس — مش إعادة قراءة كاملة (كانت بتاكل
    // الكوتا: كل رسالة كانت بتعيد قراءة كل المجموعات + كل
    // رسايل كل المحادثات عند كل جهاز متصل).
    void Function()? onConversationsChanged,
  ]) {
    if (!enabled) return;
    stopListeners();
    final db = FirebaseBackend.firestore;

    void notify() {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 600), () {
        onRemoteChange();
      });
    }

    // onError: مجموعة مقفولة (بلاغات/سجل نشاط قبل الدخول) بترفض
    // الاستماع — بنتجاهل الرفض، والمجموعة بتتقرا بعد الدخول.
    void ignoreError(Object _) {}
    for (final coll in listCollections.values) {
      // المحادثات ليها استماع مفلتر لوحدها تحت (خصوصية) —
      // الاستماع على كل المجموعة من غير شرط بيترفض.
      if (coll == 'conversations') continue;
      // الإشعارات ليها استماع مفلتر لوحدها تحت — نفس السبب.
      if (coll == 'notifications') continue;
      // سجلات النشاط والنقاط إلحاقية وبتتقرا عند التحميل بس؛
      // الاستماع ليها كان بيفعّل إعادة قراءة كاملة على كل قيد.
      if (coll == 'activityLog' || coll == 'pointsLog') continue;
      _subscriptions.add(
        db.collection(coll).snapshots().listen(
              (_) => notify(),
              onError: ignoreError,
            ),
      );
    }
    // الاستماع على المحادثات — بنفس فلتر الخصوصية (استعلام
    // مفلتر للعادي، والطاقم بيسمع الكل). التغيير هنا بيروّح
    // للتحديث الخفيف (بيانات وصفية بس) مش لإعادة القراءة الكاملة.
    void onConv(_) {
      if (onConversationsChanged != null) {
        onConversationsChanged();
      } else {
        notify();
      }
    }

    if (isStaff) {
      _subscriptions.add(
        db.collection('conversations').snapshots().listen(
              onConv,
              onError: ignoreError,
            ),
      );
    } else if (userId != null && userId.isNotEmpty) {
      _subscriptions.add(
        db
            .collection('conversations')
            .where('memberIds', arrayContains: userId)
            .snapshots()
            .listen(onConv, onError: ignoreError),
      );
      _subscriptions.add(
        db
            .collection('conversations')
            .where('isGlobal', isEqualTo: true)
            .snapshots()
            .listen(onConv, onError: ignoreError),
      );
    }
    // الإشعارات — بنفس فلتر الخصوصية: الأدمن بيسمع الكل،
    // والطاقم بيسمع إشعاراته + إشعارات الإدارة، والعادي
    // بيسمع إشعاراته + الإشعارات العامة (targetUserId null).
    if (isAdmin) {
      _subscriptions.add(
        db.collection('notifications').snapshots().listen(
              (_) => notify(),
              onError: ignoreError,
            ),
      );
    } else if (userId != null && userId.isNotEmpty) {
      _subscriptions.add(
        db
            .collection('notifications')
            .where('targetUserId', isEqualTo: userId)
            .snapshots()
            .listen((_) => notify(), onError: ignoreError),
      );
      _subscriptions.add(
        db
            .collection('notifications')
            .where('targetUserId', isEqualTo: null)
            .snapshots()
            .listen((_) => notify(), onError: ignoreError),
      );
      if (isStaff) {
        _subscriptions.add(
          db
              .collection('notifications')
              .where('category', isEqualTo: 'staff')
              .snapshots()
              .listen((_) => notify(), onError: ignoreError),
        );
      }
    }
    // رسائل كل محادثة — استماع مباشر لكل subcollection.
    // (الـ collectionGroup كان مرفوض من القواعد زي القراءة،
    // فالاستماع الحي للرسايل كان ميت — ده اللي خلّى الرسالة
    // توصل السحابة بس متظهرش عند الطرف التاني لحظياً).
    // كل تغيير بيتسلّم للمخزن فوراً (تدريجي) — من غير ما
    // نستنى إعادة القراءة الكاملة اللي بتاخد عشرات الثواني.
    for (final convId in conversationIds) {
      _subscriptions.add(
        db
            .collection('conversations')
            .doc(convId)
            .collection('messages')
            .snapshots()
            .listen(
              (snap) {
                if (onMessageDoc != null || onMessageRemoved != null) {
                  for (final change in snap.docChanges) {
                    if (change.type == DocumentChangeType.removed) {
                      onMessageRemoved?.call(convId, change.doc.id);
                    } else {
                      onMessageDoc?.call(
                        convId,
                        {
                          ..._sanitizeMap(change.doc.data()!),
                          'id': change.doc.id,
                        },
                      );
                    }
                  }
                }
                // من غير notify() عمداً: الرسالة اتطبّقت تدريجياً
                // فوق، وإعادة القراءة الكاملة هنا كانت بتاكل الكوتا
                // على كل رسالة. بيانات المحادثة الوصفية (آخر رسالة)
                // بتوصل من استماع المحادثات نفسه (تحديث خفيف).
              },
              onError: ignoreError,
            ),
      );
    }
    _subscriptions.add(
      db
          .collection(_settingsCollection)
          .doc(_settingsDoc)
          .snapshots()
          .listen(
            (_) => notify(),
            onError: ignoreError,
          ),
    );
  }

  /// إيقاف كل الاستماعات.
  /// رسايل محادثة أجدد من وقت معيّن (ISO) — الفحص الدوري
  /// لشبكة أمان الاستماع الحي. بيرجع [] لو مفيش جديد أو لو
  /// القراءة اترفضت. المقارنة نصّية على ISO 8601 (ترتيبها
  /// الزمني هو الترتيب الأبجدي) والتطبيق التدريجي بالمعرّف
  /// بيمنع التكرار.
  static Future<List<Map<String, dynamic>>> pollNewMessages(
    String convId,
    String afterTimeIso,
  ) async {
    if (!enabled) return [];
    try {
      final snap = await FirebaseBackend.firestore
          .collection('conversations')
          .doc(convId)
          .collection('messages')
          .where('time', isGreaterThan: afterTimeIso)
          .get();
      return snap.docs
          .map((d) => {..._sanitizeMap(d.data()), 'id': d.id})
          .toList();
    } catch (_) {
      return [];
    }
  }

  static void stopListeners() {
    _debounceTimer?.cancel();
    for (final s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();
  }
}

/// كاتب دفعات (batch) بيعمل commit تلقائي كل 400 عملية ويفتح batch
/// جديدة — عشان حد الـ 500 عملية بتاع Firestore ما يتكسرش أبداً.
class _BatchWriter {
  _BatchWriter(this._db) : _batch = _db.batch();

  final FirebaseFirestore _db;
  WriteBatch _batch;
  int _opCount = 0;

  Future<void> set(
    DocumentReference<Map<String, dynamic>> ref,
    Map<String, dynamic> data, {
    bool merge = false,
  }) async {
    _batch.set(ref, data, merge ? SetOptions(merge: true) : null);
    _opCount += 1;
    await _flushIfNeeded();
  }

  Future<void> delete(DocumentReference<Map<String, dynamic>> ref) async {
    _batch.delete(ref);
    _opCount += 1;
    await _flushIfNeeded();
  }

  Future<void> _flushIfNeeded() async {
    if (_opCount >= 400) await flush();
  }

  Future<void> flush() async {
    if (_opCount == 0) return;
    await _batch.commit();
    _batch = _db.batch();
    _opCount = 0;
  }
}
