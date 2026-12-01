// models.dart — نماذج بيانات التطبيق كلها: المستخدم والرسالة والمحادثة،
// التذكرة والبلاغ والإشعار، الشارة والنقطة والمكافأة، الحظر وحظر الجهاز،
// أكواد الدعوة والاستطلاع والحالة وطلبات المراسلة وتفعيل المزايا.
// كل نموذج بيعرف يتحوّل لـ JSON ويرجع منه، عشان الحفظ المحلي.
// ملاحظة: النسخة الحالية محاكاة محلية — نفس النماذج دي هي اللي هتتبعت
// للسيرفر (مثلاً Firebase) بعدين من غير تغيير في الواجهة.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../core/constants.dart';

// ================= التعدادات (enums) والأقسام المخفية =================

/// دور المستخدم وصلاحياته — هرم صلاحيات:
/// superAdmin (أدمن رئيسي واحد فقط — محمود) > admin (معيّن) >
/// moderator (مشرف) > user (مستخدم عادي).
enum UserRole { superAdmin, admin, moderator, user }

/// حالة الرسالة (لعلامات القراءة): اتبعتت / اتسلمت / اتقرأت.
enum MessageStatus { sent, delivered, read }

/// نوع الرسالة.
enum MessageType { text, image, voice, announcement, poll }

/// حالة تذكرة خدمة العملاء.
/// جديدة / عند الـ AI / بانتظار الأدمن / قيد المعالجة / تم الحل / مغلقة.
enum TicketStatus { open, ai, inProgress, waitingAdmin, resolved, closed }

/// الأقسام اللي الأدمن يقدر يخفيها عن مستخدم معيّن.
/// 'groups' = المجموعات، 'support' = خدمة العملاء،
/// 'newChat' = بدء محادثات جديدة، 'notifications' = الإشعارات.
class HiddenSections {
  HiddenSections._();

  static const String groups = 'groups';
  static const String support = 'support';
  static const String newChat = 'newChat';
  static const String notifications = 'notifications';

  static const Map<String, String> names = {
    groups: 'المجموعات',
    support: 'خدمة العملاء',
    newChat: 'بدء محادثات جديدة',
    notifications: 'الإشعارات',
  };
}

// ================= المستخدم =================

/// مستخدم من مستخدمي التطبيق.
class ChatUser {
  ChatUser({
    required this.id,
    required this.name,
    this.role = UserRole.user,
    this.isOnline = false,
    this.lastSeenAt, // آخر مرة كان فاتح فيها التطبيق (آخر ظهور)
    this.presenceAt, // آخر نبضة حضور عامة — بتتشاف من الكل
    this.isBlocked = false,
    this.isMuted = false,
    this.username = '',
    List<String>? previousUsernames, // أسماء مستخدم قديمة (محجوزة)
    this.password = '',
    this.securityQuestion = 'ما اسم أول مدرسة التحقت بها؟',
    this.securityAnswer = 'النيل',
    // --- الحظر الكامل من الوصول للتطبيق (يمنع الدخول أصلاً) ---
    this.isBanned = false,
    this.banReason,
    this.banUntil, // null = حظر دائم، ولو فيه تاريخ = حظر مؤقت لحد التاريخ ده
    // قفل الدعم على المحظور: true = ما يقدرش يكلم خدمة العملاء
    // ولا يبعت اعتراض (خيار الأدمن عند تطبيق الحظر).
    this.supportBlocked = false,
    // --- التوثيق والإخفاء وحظر المحادثات (تحكم دقيق من الأدمن) ---
    this.isVerified = false, // علامة التوثيق (صح زرقاء)
    // --- إخفاء الأدمن الرئيسي لنفسه من قائمة المستخدمين ---
    this.isHiddenFromUsers =
        false, // true = الأدمن الرئيسي مخفي نفسه من القوائم
    this.notificationsMuted =
        false, // true = الأدمن قافل الإشعارات عن المستخدم ده
    this.hideLuxuryLook =
        false, // true = المالك مخفي مظهره الفخم (بيبان مستخدم عادي)
    this.avatarFrame =
        'auto', // شكل الإطار الفخم: auto = حسب الدور، أو gold/royal/platinum/emerald/crimson/ocean
    List<String>?
        blockedChatWithIds, // أشخاص ممنوع يكلمهم (حظر محادثة بين اتنين)
    List<String>? hiddenSections, // أقسام مخفية عنه (مجموعات/دعم/...)
    // --- البروفايل الكامل ---
    this.bio = '', // نبذة/حالة
    DateTime? joinedAt, // تاريخ الانضمام
    this.memberNumber = '', // رقم العضوية
    this.avatarColorValue, // لون الصورة (null = لون تلقائي من الاسم)
    this.whoCanSeePhoto = 'everyone', // everyone | contacts | nobody
    this.whoCanSeeStatus = 'everyone',
    this.whoCanSeeLastSeen = 'everyone',
    List<String>? personalBlockedIds, // أشخاص حظرتهم بنفسي
    List<String>? unlockedGroupIds, // مجموعات مقفولة بكلمة مرور فتحتها قبل كده
    List<String>? badgeIds, // الشارات اللي معايا
    List<String>?
        dismissedBroadcastIds, // معرّفات بث شافه وقفله (البث بيظهر مرة واحدة بس)
    this.joinedViaInvite = false,
    this.inviteCodeUsed,
    this.authUid = '', // معرّف Firebase Auth — ربط الهوية (بيتثبت عند التسجيل ومبيتغيّرش)
    this.inviteCodeId = '', // معرّف مستند كود الدعوة (للتحقق من المميزات في القواعد)
    // --- بصمة الجهاز: آخر جهاز دخل منه المستخدم ---
    // معرّف الجهاز اللي سجّل منه الدخول آخر مرة — الأدمن بيحظر
    // الجهاز ده لما يختار "حظر جهازه" من صفحة المستخدم.
    this.lastDeviceId,
    Map<String, bool>? features,
    // --- صلاحيات المودريتور الفردية (المالك بس يمنحها/يسحبها) ---
    // panelAccess = يقدر يفتح لوحة التحكم أصلاً (المودريتور ممنوع
    // منها افتراضياً)؛ modPermissions = صلاحية واحدة واحدة (حظر /
    // حذف رسايل / كتم / بلاغات / تذاكر). الأدمن المعيّن والمالك
    // مش محتاجين الحقول دي (صلاحياتهم من الدور نفسه).
    this.panelAccess = false,
    Map<String, bool>? modPermissions,
    // --- النقاط والمكافآت ---
    this.points = 0, // رصيد النقاط الحالي
    this.pointsToday = 0, // نقاط الرسايل اللي اتجمعت النهاردة (للسقف اليومي)
    this.pointsTodayDate, // تاريخ يوم pointsToday بصيغة yyyy-mm-dd
    this.lastDailyBonusDate, // آخر يوم خد فيه مكافأة الدخول اليومي
    List<String>? fcmTokens, // توكنات إشعارات Push لأجهزة المستخدم
    this.fcmTokenUpdatedAt, // آخر تحديث لتوكن الإشعارات
    // بروفايل مفقود من السحابة (1.5.3+46): سطر محلي مشتق بس —
    // مبيتخزنش ولا بيترفع (مش في toJson/fromJson)؛ بيتبني في
    // _loadFromMap من سجلات الوصول وعضويات المحادثات.
    this.isProfileMissing = false,
  })  : joinedAt = joinedAt ?? DateTime(2026, 1, 1),
        personalBlockedIds = personalBlockedIds ?? [],
        unlockedGroupIds = unlockedGroupIds ?? [],
        badgeIds = badgeIds ?? [],
        dismissedBroadcastIds = dismissedBroadcastIds ?? [],
        fcmTokens = fcmTokens ?? [],
        previousUsernames = previousUsernames ?? [],
        blockedChatWithIds = blockedChatWithIds ?? [],
        hiddenSections = hiddenSections ?? [],
        features = features ??
            {
              // المزايا المقفولة افتراضياً للمستخدم العادي —
              // الأدمن هو اللي بيفتحها لكل مستخدم من لوحة التحكم.
              // والمزايا دي مفعّلة افتراضياً (الأدمن يقدر يقفلها لو حب):
              // تخصيص الشكل، حفظ الرسائل، الحالات.
              AppConstants.featureImages: false,
              AppConstants.featureGroups: false,
              AppConstants.featureVoice: false,
              AppConstants.featurePin: false,
              AppConstants.featureEphemeral: false,
              AppConstants.featureCustomTheme: true,
              AppConstants.featureSavedMessages: true,
              AppConstants.featureStatuses: true,
            },
        modPermissions = modPermissions ?? {};

  final String id; // معرّف ثابت مبيتغيّرش (بيتربط بيه كل حاجة: رسايل، حظر، شارات...)
  String name; // الاسم الظاهر في المحادثات والقوائم (قابل للتغيير من البروفايل)
  UserRole role; // الدور: أدمن رئيسي / أدمن / مشرف / مستخدم عادي
  bool isOnline; // فاتح التطبيق دلوقتي ولا لأ (بيتحدث مع الدخول والخروج)
  DateTime? lastSeenAt; // آخر ظهور — بيتحدث مع كل دخول وكل رسالة
  DateTime? presenceAt; // آخر نبضة حضور عامة — بتتحدث كل دقيقتين وإنت فاتح التطبيق، والباقي بيشوفها
  // --- حساب الدخول (نسخة تجريبية محلية — كلمة السر نص عادي) ---
  // ملاحظة أمان: في نسخة الإنتاج لازم التشفير والسيرفر؛ هنا محلي للتجربة بس.
  String username; // اسم مستخدم فريد للدخول
  List<String> previousUsernames; // أسماء مستخدم قديمة: محجوزة (محدش يسجلها)، والدخول بيجرّب إيميلها لو الإيميل الجديد مش لاقي حساب Auth
  String password; // كلمة سر الحساب
  String securityQuestion; // سؤال أمان لإعادة تعيين كلمة السر
  String securityAnswer;
  bool isBlocked; // محظور من إرسال الرسايل (لكن بيدخل التطبيق عادي)
  bool isMuted; // مكتوم: رسايله توصل من غير إشعار
  bool isBanned; // محظور بالكامل: ما يقدرش يدخل التطبيق أصلاً
  String? banReason; // سبب الحظر (بيظهر للمستخدم في شاشة "تم حظرك")
  DateTime? banUntil; // نهاية الحظر المؤقت، أو null للحظر الدائم
  bool supportBlocked; // الأدمن قفل عليه التواصل مع الدعم والاعتراض
  bool isVerified; // موثّق: علامة صح زرقاء جنب اسمه
  bool isHiddenFromUsers; // الأدمن الرئيسي مخفي نفسه من قائمة المستخدمين
  bool notificationsMuted; // الأدمن قافل الإشعارات عن المستخدم ده
  bool hideLuxuryLook; // المالك مخفي مظهره الفخم (بيبان مستخدم عادي)
  String avatarFrame; // شكل الإطار الفخم حوالين الصورة
  List<String> blockedChatWithIds; // معرّفات أشخاص ممنوع يكلمهم
  List<String> hiddenSections; // مفاتيح أقسام مخفية عنه من لوحة الأدمن
  String bio; // نبذة/حالة قصيرة
  DateTime joinedAt; // تاريخ الانضمام
  String memberNumber; // رقم العضوية (مثال: #1001)
  int? avatarColorValue; // لون خلفية الصورة (null = تلقائي)
  String whoCanSeePhoto; // everyone | contacts | nobody
  String whoCanSeeStatus;
  String whoCanSeeLastSeen;
  List<String> personalBlockedIds; // أشخاص حظرتهم بنفسي (قائمة المحظورين عندي)
  List<String> unlockedGroupIds; // مجموعات مقفولة بكلمة مرور فتحتها قبل كده
  List<String> badgeIds; // الشارات اللي معايا (ممنوحة يدوياً أو بشروط)
  List<String> dismissedBroadcastIds; // بث شافه المستخدم وقفله — مش هيظهر تاني
  bool joinedViaInvite; // دخل التطبيق بكود دعوة (بيظهر في بروفايله)
  String? inviteCodeUsed; // الكود اللي دخل بيه (لو فيه)
  String authUid; // معرّف Firebase Auth (uid) — بيتربط بيه مستند authUsers
  String inviteCodeId; // معرّف مستند كود الدعوة اللي دخل بيه (لو فيه)
  String? lastDeviceId; // آخر جهاز دخل منه (بصمة الجهاز المحلية)
  Map<String, bool> features; // المزايا المفعّلة ليه (صور/مجموعات/صوتي)
  bool panelAccess; // المودريتور: المالك مدّيه إذن يفتح لوحة التحكم (افتراضياً ممنوع)
  Map<String, bool> modPermissions; // صلاحيات المودريتور الفردية (حظر/حذف/كتم/بلاغات/تذاكر)
  // --- النقاط والمكافآت ---
  int points; // رصيد النقاط الحالي
  int pointsToday; // نقاط الرسايل اللي اتجمعت النهاردة (للسقف اليومي)
  String? pointsTodayDate; // تاريخ يوم pointsToday بصيغة yyyy-mm-dd
  String? lastDailyBonusDate; // آخر يوم خد فيه مكافأة الدخول اليومي
  List<String> fcmTokens; // توكنات FCM — برّه الموديل كانت بتتمسح مع كل رفع
  String? fcmTokenUpdatedAt; // آخر تحديث لتوكن الإشعارات (ISO string)
  bool isProfileMissing; // بروفايله مش موجود في السحابة (سطر لوحة تحكم مشتق — محلي بس)

  /// أول حرف من الاسم (للأفاتار).
  String get initial =>
      name.isNotEmpty ? String.fromCharCode(name.runes.first) : '؟';

  /// هل الحظر لسه ساري دلوقتي؟ (بيخلص لوحده لما مدة الحظر المؤقت تعدّي).
  bool get isCurrentlyBanned {
    if (!isBanned) return false;
    if (banUntil == null) return true; // حظر دائم
    return DateTime.now().isBefore(banUntil!);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role.name,
        'isOnline': isOnline,
        'lastSeenAt': lastSeenAt?.toIso8601String(),
        'isBlocked': isBlocked,
        'isMuted': isMuted,
        'username': username,
        'previousUsernames': previousUsernames,
        'password': password,
        'securityQuestion': securityQuestion,
        'securityAnswer': securityAnswer,
        'isBanned': isBanned,
        'banReason': banReason,
        'banUntil': banUntil?.toIso8601String(),
        'supportBlocked': supportBlocked,
        'isVerified': isVerified,
        'isHiddenFromUsers': isHiddenFromUsers,
        'notificationsMuted': notificationsMuted,
        'hideLuxuryLook': hideLuxuryLook,
        'avatarFrame': avatarFrame,
        'blockedChatWithIds': blockedChatWithIds,
        'hiddenSections': hiddenSections,
        'bio': bio,
        'joinedAt': joinedAt.toIso8601String(),
        'memberNumber': memberNumber,
        'avatarColorValue': avatarColorValue,
        'whoCanSeePhoto': whoCanSeePhoto,
        'whoCanSeeStatus': whoCanSeeStatus,
        'whoCanSeeLastSeen': whoCanSeeLastSeen,
        'personalBlockedIds': personalBlockedIds,
        'unlockedGroupIds': unlockedGroupIds,
        'badgeIds': badgeIds,
        'dismissedBroadcastIds': dismissedBroadcastIds,
        'joinedViaInvite': joinedViaInvite,
        'inviteCodeUsed': inviteCodeUsed,
        'authUid': authUid,
        'lastDeviceId': lastDeviceId,
        'features': features,
        'panelAccess': panelAccess,
        'modPermissions': modPermissions,
        'points': points,
        'pointsToday': pointsToday,
        'pointsTodayDate': pointsTodayDate,
        'lastDailyBonusDate': lastDailyBonusDate,
        'fcmTokens': fcmTokens,
        'fcmTokenUpdatedAt': fcmTokenUpdatedAt,
      };

  /// الحقول الحساسة للوصول — دي مش بتتخزّن في مستند users العام
  /// خالص (بيتقرا من أي مسجّل)، دي في مجموعة userAccess المنفصلة
  /// (قراءتها لصاحبها والطاقم بس، وكتابتها للمالك بس). أي حقل هنا
  /// لو وصل في مستند users (نسخة قديمة) بيتجاهل عند التحميل.
  static const Set<String> accessFieldNames = {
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

  /// حقول البروفايل العام المسموح أي مسجّل يقراها — دي بس اللي
  /// في مجموعة publicProfiles (الاسم المعروض والصورة ورقم العضوية
  /// والحالة والأونلاين وإعدادات مين يشوف إيه). لا قوايم حظر ولا
  /// lastSeenAt ولا نقاط ولا authUid — دي خاصة بصاحبها بس.
  static const Set<String> profileFieldNames = {
    'id', 'name', 'username', 'avatarColorValue', 'avatarFrame',
    'memberNumber', 'isOnline', 'presenceAt', 'bio', 'isVerified', 'badgeIds',
    'whoCanSeePhoto', 'whoCanSeeStatus', 'whoCanSeeLastSeen',
    // joinedAt بقى حقل عام (1.5.3+37): من غيره نسخة البروفايل
    // بتاخد الافتراضي 2026-01-01 وبتتحسب «قديمة» غلط.
    'joinedAt',
  };

  /// حقول البروفايل العام اللي صاحب البروفايل نفسه يقدر يعدّلها —
  /// زي profileFieldNames من غير 'username' (اسم المستخدم مقفول:
  /// المالك بس بيغيّره من اللوحة، 1.5.3+40).
  static const Set<String> profileUpdateFieldNames = {
    'id', 'name', 'avatarColorValue', 'avatarFrame',
    'memberNumber', 'isOnline', 'presenceAt', 'bio', 'isVerified', 'badgeIds',
    'whoCanSeePhoto', 'whoCanSeeStatus', 'whoCanSeeLastSeen',
    'joinedAt',
  };

  /// نسخة البروفايل العام المختصرة — اللي بتتكتب في مستند
  /// publicProfiles/{id} (أي مسجّل يقدر يقراها).
  Map<String, dynamic> toProfileJson() => {
        'id': id,
        'name': name,
        'username': username,
        'avatarColorValue': avatarColorValue,
        'avatarFrame': avatarFrame,
        'memberNumber': memberNumber,
        'isOnline': isOnline,
        'presenceAt': presenceAt?.toIso8601String(),
        'bio': bio,
        'isVerified': isVerified,
        'badgeIds': badgeIds,
        'whoCanSeePhoto': whoCanSeePhoto,
        'whoCanSeeStatus': whoCanSeeStatus,
        'whoCanSeeLastSeen': whoCanSeeLastSeen,
        // تاريخ الانضمام لازم يبقى في البروفايل العام: من غيره أي
        // نسخة مبنية من البروفايل بس (مستند users مش في اللقطة)
        // بتاخد الافتراضي 2026-01-01 فبيتحسب «قديم» غلط وبياخد
        // شارة «قديم العضوية» بعد يوم واحد (عطل حي 1.5.2: mosta9).
        'joinedAt': joinedAt.toIso8601String(),
      };

  /// نسخة البروفايل العام — اللي بتتكتب في مستند users (من غير
  /// باسورد ومن غير أي حقل وصول حساس).
  Map<String, dynamic> toPublicJson() {
    final m = toJson()..remove('password');
    for (final f in accessFieldNames) {
      m.remove(f);
    }
    return m;
  }

  /// سجل الوصول — اللي بيتكتب في مستند userAccess/{id} (الدور
  /// والصلاحيات والحظر وسؤال الأمان والمزايا).
  Map<String, dynamic> toAccessJson() => {
        'id': id,
        'role': role.name,
        'panelAccess': panelAccess,
        'modPermissions': modPermissions,
        'isBanned': isBanned,
        'banReason': banReason,
        'banUntil': banUntil?.toIso8601String(),
        'isBlocked': isBlocked,
        'isMuted': isMuted,
        'supportBlocked': supportBlocked,
        'isHiddenFromUsers': isHiddenFromUsers,
        'securityQuestion': securityQuestion,
        'securityAnswer': securityAnswer,
        'fcmTokens': fcmTokens,
        'fcmTokenUpdatedAt': fcmTokenUpdatedAt,
        'features': features,
        'inviteCodeUsed': inviteCodeUsed,
        'inviteCodeId': inviteCodeId,
      };

  /// طبّق سجل وصول (من userAccess) على المستخدم ده — دي الطريقة
  /// الوحيدة اللي الدور والصلاحيات والحظر بيتاخدوا بيها. لو مفيش
  /// سجل (خريطة فاضية — كاش قديم قبل التقسيم) بيتساب زي ما هو.
  void applyAccessJson(Map<String, dynamic> access) {
    if (access.isEmpty) return;
    role = UserRole.values.firstWhere(
      (r) => r.name == access['role'],
      orElse: () => UserRole.user,
    );
    panelAccess = access['panelAccess'] as bool? ?? false;
    modPermissions =
        (access['modPermissions'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, v as bool));
    isBanned = access['isBanned'] as bool? ?? false;
    banReason = access['banReason'] as String?;
    banUntil = access['banUntil'] != null
        ? DateTime.parse(access['banUntil'] as String)
        : null;
    isBlocked = access['isBlocked'] as bool? ?? false;
    isMuted = access['isMuted'] as bool? ?? false;
    supportBlocked = access['supportBlocked'] as bool? ?? false;
    isHiddenFromUsers = access['isHiddenFromUsers'] as bool? ?? false;
    if (access.containsKey('securityQuestion')) {
      securityQuestion =
          access['securityQuestion'] as String? ?? securityQuestion;
    }
    if (access.containsKey('securityAnswer')) {
      securityAnswer = access['securityAnswer'] as String? ?? securityAnswer;
    }
    if (access.containsKey('fcmTokens')) {
      fcmTokens = (access['fcmTokens'] as List? ?? []).cast<String>();
    }
    if (access.containsKey('fcmTokenUpdatedAt')) {
      fcmTokenUpdatedAt = access['fcmTokenUpdatedAt'] as String?;
    }
    if (access.containsKey('features')) {
      features = (access['features'] as Map<String, dynamic>? ?? {})
          .map((k, v) => MapEntry(k, v as bool));
    }
    if (access.containsKey('inviteCodeUsed')) {
      inviteCodeUsed = access['inviteCodeUsed'] as String?;
    }
    if (access.containsKey('inviteCodeId')) {
      inviteCodeId = access['inviteCodeId'] as String? ?? '';
    }
  }

  factory ChatUser.fromJson(Map<String, dynamic> json) {
    return ChatUser(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      role: UserRole.values.firstWhere(
        (r) => r.name == json['role'],
        orElse: () => UserRole.user,
      ),
      isOnline: json['isOnline'] as bool? ?? false,
      lastSeenAt: json['lastSeenAt'] == null
          ? null
          : DateTime.parse(json['lastSeenAt'] as String),
      presenceAt: json['presenceAt'] == null
          ? null
          : DateTime.parse(json['presenceAt'] as String),
      isBlocked: json['isBlocked'] as bool? ?? false,
      isMuted: json['isMuted'] as bool? ?? false,
      username: json['username'] as String? ?? '',
      previousUsernames:
          (json['previousUsernames'] as List? ?? []).cast<String>(),
      password: json['password'] as String? ?? '',
      securityQuestion:
          json['securityQuestion'] as String? ?? 'ما اسم أول مدرسة التحقت بها؟',
      securityAnswer: json['securityAnswer'] as String? ?? 'النيل',
      isBanned: json['isBanned'] as bool? ?? false,
      banReason: json['banReason'] as String?,
      supportBlocked: json['supportBlocked'] as bool? ?? false,
      banUntil: json['banUntil'] != null
          ? DateTime.parse(json['banUntil'] as String)
          : null,
      isVerified: json['isVerified'] as bool? ?? false,
      isHiddenFromUsers: json['isHiddenFromUsers'] as bool? ?? false,
      notificationsMuted: json['notificationsMuted'] as bool? ?? false,
      hideLuxuryLook: json['hideLuxuryLook'] as bool? ?? false,
      avatarFrame: json['avatarFrame'] as String? ?? 'auto',
      blockedChatWithIds:
          (json['blockedChatWithIds'] as List? ?? []).cast<String>(),
      hiddenSections: (json['hiddenSections'] as List? ?? []).cast<String>(),
      dismissedBroadcastIds:
          (json['dismissedBroadcastIds'] as List? ?? []).cast<String>(),
      bio: json['bio'] as String? ?? '',
      joinedAt: json['joinedAt'] != null
          ? DateTime.parse(json['joinedAt'] as String)
          : DateTime(2026, 1, 1),
      memberNumber: json['memberNumber'] as String? ?? '',
      avatarColorValue: json['avatarColorValue'] as int?,
      whoCanSeePhoto: json['whoCanSeePhoto'] as String? ?? 'everyone',
      whoCanSeeStatus: json['whoCanSeeStatus'] as String? ?? 'everyone',
      whoCanSeeLastSeen: json['whoCanSeeLastSeen'] as String? ?? 'everyone',
      personalBlockedIds:
          (json['personalBlockedIds'] as List? ?? []).cast<String>(),
      unlockedGroupIds:
          (json['unlockedGroupIds'] as List? ?? []).cast<String>(),
      badgeIds: (json['badgeIds'] as List? ?? []).cast<String>(),
      joinedViaInvite: json['joinedViaInvite'] as bool? ?? false,
      inviteCodeUsed: json['inviteCodeUsed'] as String?,
      authUid: json['authUid'] as String? ?? '',
      inviteCodeId: json['inviteCodeId'] as String? ?? '',
      lastDeviceId: json['lastDeviceId'] as String?,
      points: json['points'] as int? ?? 0,
      pointsToday: json['pointsToday'] as int? ?? 0,
      pointsTodayDate: json['pointsTodayDate'] as String?,
      lastDailyBonusDate: json['lastDailyBonusDate'] as String?,
      fcmTokens: (json['fcmTokens'] as List? ?? []).cast<String>(),
      fcmTokenUpdatedAt: json['fcmTokenUpdatedAt'] as String?,
      features: (json['features'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, v as bool),
      ),
      panelAccess: json['panelAccess'] as bool? ?? false,
      modPermissions:
          (json['modPermissions'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, v as bool),
      ),
    );
  }
}

// ================= النقاط والمكافآت =================

/// مكافأة يعرّفها الأدمن ويبدّلها المستخدم بنقاطه:
/// النوع إما شارة (rewardValue = معرّف الشارة) أو ميزة
/// (rewardValue = مفتاح الميزة، زي sendImages).
class Reward {
  Reward({
    required this.id,
    required this.title,
    this.description = '',
    this.icon = '🎁',
    required this.cost,
    required this.rewardType, // 'badge' أو 'feature'
    required this.rewardValue,
    this.isActive = true,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  String title;
  String description;
  String icon;
  int cost;
  String rewardType;
  String rewardValue;
  bool isActive;
  DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'icon': icon,
        'cost': cost,
        'rewardType': rewardType,
        'rewardValue': rewardValue,
        'isActive': isActive,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Reward.fromJson(Map<String, dynamic> json) {
    return Reward(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      icon: json['icon'] as String? ?? '🎁',
      cost: json['cost'] as int? ?? 0,
      rewardType: json['rewardType'] as String? ?? 'badge',
      rewardValue: json['rewardValue'] as String? ?? '',
      isActive: json['isActive'] as bool? ?? true,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
    );
  }
}

/// قيد في سجل النقاط: كسب (+) أو صرف (−) أو تعديل أدمن.
class PointsEntry {
  PointsEntry({
    required this.id,
    required this.userId,
    required this.amount, // موجب = كسب، سالب = صرف/خصم
    required this.reason,
    DateTime? time,
  }) : time = time ?? DateTime.now();

  final String id;
  final String userId;
  final int amount;
  final String reason;
  final DateTime time;

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'amount': amount,
        'reason': reason,
        'time': time.toIso8601String(),
      };

  factory PointsEntry.fromJson(Map<String, dynamic> json) {
    return PointsEntry(
      id: json['id'] as String,
      userId: json['userId'] as String? ?? '',
      amount: json['amount'] as int? ?? 0,
      reason: json['reason'] as String? ?? '',
      time: json['time'] != null
          ? DateTime.parse(json['time'] as String)
          : DateTime.now(),
    );
  }
}

// ================= حظر الجهاز وسجل الحظر =================

/// حظر جهاز شامل: بصمة جهاز مسجّلة مايقدرش صاحبها يفتح التطبيق
/// تاني من نفس الجهاز ولا يعمل حساب جديد — حتى لو غيّر الحساب.
/// [bannedUntil] null = دائم.
class DeviceBan {
  DeviceBan({
    required this.id,
    required this.deviceId,
    this.userId = '',
    this.userName = '',
    required this.reason,
    DateTime? bannedAt,
    this.bannedUntil,
    this.bannedBy = '',
  }) : bannedAt = bannedAt ?? DateTime.now();

  final String id;
  final String deviceId; // بصمة الجهاز المحظور
  final String userId; // المستخدم اللي اتحظر جهازه (فاضي = حظر جهاز مباشر)
  final String userName;
  final String reason;
  final DateTime bannedAt;
  final DateTime? bannedUntil;
  final String bannedBy;

  /// هل الحظر لسه ساري؟ (المؤقت بيفك لوحده لما مدته تعدّي).
  bool get isActive =>
      bannedUntil == null || DateTime.now().isBefore(bannedUntil!);

  Map<String, dynamic> toJson() => {
        'id': id,
        'deviceId': deviceId,
        'userId': userId,
        'userName': userName,
        'reason': reason,
        'bannedAt': bannedAt.toIso8601String(),
        'bannedUntil': bannedUntil?.toIso8601String(),
        'bannedBy': bannedBy,
      };

  factory DeviceBan.fromJson(Map<String, dynamic> json) {
    return DeviceBan(
      id: json['id'] as String,
      deviceId: json['deviceId'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      userName: json['userName'] as String? ?? '',
      reason: json['reason'] as String? ?? '',
      bannedAt: json['bannedAt'] != null
          ? DateTime.parse(json['bannedAt'] as String)
          : DateTime.now(),
      bannedUntil: json['bannedUntil'] != null
          ? DateTime.parse(json['bannedUntil'] as String)
          : null,
      bannedBy: json['bannedBy'] as String? ?? '',
    );
  }
}

/// سجل حظر: كل مرة الأدمن يحظر أو يفك حظر حد بتتسجل هنا،
/// عشان لوحة الأدمن تعرض سجل أسباب الحظر كامل (مين، ليه، إمتى، لحد إمتى).
class BanRecord {
  BanRecord({
    required this.id,
    required this.userId,
    required this.userName,
    required this.reason,
    required this.bannedAt,
    this.bannedUntil, // null = دائم
    required this.bannedBy,
    this.isActive = true,
    this.unbannedAt,
  });

  final String id;
  final String userId;
  final String userName;
  final String reason;
  final DateTime bannedAt;
  final DateTime? bannedUntil;
  final String bannedBy; // اسم اللي حظر (الأدمن)
  bool isActive; // لسه ساري ولا اتفك؟
  DateTime? unbannedAt; // إمتى اتفك الحظر (لو اتفك)

  /// وصف مدة الحظر للعرض.
  String get durationLabel => bannedUntil == null ? 'حظر دائم' : 'حظر مؤقت';

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'userName': userName,
        'reason': reason,
        'bannedAt': bannedAt.toIso8601String(),
        'bannedUntil': bannedUntil?.toIso8601String(),
        'bannedBy': bannedBy,
        'isActive': isActive,
        'unbannedAt': unbannedAt?.toIso8601String(),
      };

  factory BanRecord.fromJson(Map<String, dynamic> json) {
    return BanRecord(
      id: json['id'] as String,
      userId: json['userId'] as String,
      userName: json['userName'] as String,
      reason: json['reason'] as String,
      bannedAt: DateTime.parse(json['bannedAt'] as String),
      bannedUntil: json['bannedUntil'] != null
          ? DateTime.parse(json['bannedUntil'] as String)
          : null,
      bannedBy: json['bannedBy'] as String,
      isActive: json['isActive'] as bool? ?? true,
      unbannedAt: json['unbannedAt'] != null
          ? DateTime.parse(json['unbannedAt'] as String)
          : null,
    );
  }
}

// ================= الرسايل والمحادثات =================

/// رسالة واحدة داخل محادثة.
class ChatMessage {
  ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.time,
    this.type = MessageType.text,
    this.status = MessageStatus.sent,
    this.replyToId,
    this.replyToText,
    this.reaction,
    this.isDeleted = false,
    this.isEdited = false,
    this.expiresAt,
    this.pollId,
    this.isStarred = false,
    this.readAt,
    this.isAnonymous = false, // اتبعتت كمجهول في الشات العالمي
    this.senderName, // لقطة اسم المرسل وقت الإرسال (عشان الاسم الجديد
    // يظهر في الرسائل الجديدة بس، والقديمة تفضل باسمها وقتها)
    this.mediaUrl, // رابط الميديا (Storage) أو data URL base64
    // (لما Storage مش متاح) — للصور والصوت بس
    this.mediaId, // معرّف مستند الميديا المنفصل (media docs) — null للرسايل القديمة
    this.mediaDurationSec, // مدة الرسالة الصوتية بالثواني
  });

  final String id;
  final String senderId;
  String text;
  final DateTime time;
  MessageType type;
  MessageStatus status;
  String? replyToId;
  String? replyToText;
  String? reaction; // إيموجي واحد: ❤️ 👍 😂 😮 😢
  bool isDeleted;
  bool isEdited;
  DateTime? expiresAt; // رسالة مؤقتة: بتختفي لوحدها بعد الوقت ده
  String? pollId; // لو الرسالة دي استطلاع، معرّف الاستطلاع
  bool isStarred; // رسالة مميزة (محفوظة عندي)
  DateTime? readAt; // وقت القراءة (لما الطرف التاني يقرأها)
  bool isAnonymous; // مجهول: تظهر للباقيين باسم "مجهول" من غير
  // صورة ولا اسم — لكن عند الأدمن تظهر بهوية صاحبها الحقيقية
  // مع علامة إنها كانت مجهولة (senderId الحقيقي محفوظ دايماً).
  String? senderName; // اسم المرسل وقت ما بعت الرسالة
  String? mediaUrl; // رابط صورة/صوت الرسالة (https من Storage،
  // أو data:...;base64 لما Storage مش متاح — بيتخزّن جوه
  // مستند الرسالة نفسه في Firestore)
  String? mediaId; // معرّف مستند الميديا في
  // conversations/{convId}/media/{mediaId} — للرسايل الجديدة
  // (القديمة بتستخدم mediaUrl بس، وبتفضل شغالة زي ما هي)
  int? mediaDurationSec; // مدة الرسالة الصوتية بالثواني (للصوت بس)

  /// هل الرسالة مؤقتة ولسه ما انتهتش؟
  bool get isEphemeral => expiresAt != null;

  /// النص اللي يظهر في الفقاعة (لو اتحذفت يظهر "تم حذف هذه الرسالة").
  String get displayText => isDeleted ? 'تم حذف هذه الرسالة' : text;

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'text': text,
        'time': time.toIso8601String(),
        'type': type.name,
        'status': status.name,
        'replyToId': replyToId,
        'replyToText': replyToText,
        'reaction': reaction,
        'isDeleted': isDeleted,
        'isEdited': isEdited,
        'expiresAt': expiresAt?.toIso8601String(),
        'pollId': pollId,
        'isStarred': isStarred,
        'readAt': readAt?.toIso8601String(),
        'isAnonymous': isAnonymous,
        'senderName': senderName,
        'mediaUrl': mediaUrl,
        'mediaId': mediaId,
        'mediaDurationSec': mediaDurationSec,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      text: json['text'] as String? ?? '',
      time: json['time'] == null
          ? DateTime.now()
          : DateTime.parse(json['time'] as String),
      type: MessageType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => MessageType.text,
      ),
      status: MessageStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => MessageStatus.sent,
      ),
      replyToId: json['replyToId'] as String?,
      replyToText: json['replyToText'] as String?,
      reaction: json['reaction'] as String?,
      isDeleted: json['isDeleted'] as bool? ?? false,
      isEdited: json['isEdited'] as bool? ?? false,
      expiresAt: json['expiresAt'] != null
          ? DateTime.parse(json['expiresAt'] as String)
          : null,
      pollId: json['pollId'] as String?,
      isStarred: json['isStarred'] as bool? ?? false,
      readAt: json['readAt'] != null
          ? DateTime.parse(json['readAt'] as String)
          : null,
      isAnonymous: json['isAnonymous'] as bool? ?? false,
      senderName: json['senderName'] as String?,
      mediaUrl: json['mediaUrl'] as String?,
      mediaId: json['mediaId'] as String?,
      mediaDurationSec: json['mediaDurationSec'] as int?,
    );
  }
}


/// مستند ميديا منفصل: صورة أو صوت لرسالة واحدة، بيتخزّن في
/// `conversations/{convId}/media/{mediaId}` بدل ما يتحط base64
/// جوه مستند الرسالة نفسه — فالرسالة تفضل خفيفة، والميديا
/// بتتجاب بس لما الرسالة تتعرض (قراءة كسولة، مش جماعية).
/// الحجم الأقصى مفروض من السيرفر نفسه في القواعد (المستند ≤ 1MB).
class ChatMediaDoc {
  ChatMediaDoc({
    required this.id,
    required this.convId,
    required this.messageId,
    required this.senderId,
    required this.kind,
    required this.contentType,
    required this.data,
    required this.sizeBytes,
    this.durationSec,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// أقصى حجم بايتات خام في مستند ميديا واحد (1MB — سقف مستند Firestore).
  static const int maxDocBytes = 1024 * 1024;

  /// أقصى طول لسلسلة base64 (base64 بتاع 1MB ≈ 1,398,104 حرف).
  static const int maxBase64Chars = 1400000;

  /// هل البايتات دي تنفع تتخزّن كمستند ميديا؟
  static bool fitsBytes(int bytes) => bytes > 0 && bytes <= maxDocBytes;

  final String id; // معرّف المستند (= معرّف الرسالة)
  final String convId;
  final String messageId;
  final String senderId;
  final String kind; // 'image' أو 'audio'
  final String contentType; // 'image/jpeg' أو 'audio/webm'
  final String data; // base64 خام من غير بادئة data:
  final int sizeBytes; // حجم البايتات الخام (قبل base64)
  final int? durationSec; // مدة الصوت بالثواني (للصوت بس)
  final DateTime createdAt;

  /// رابط data: جاهز للعرض/التشغيل (Image.network / AudioElement).
  String get dataUrl => 'data:$contentType;base64,$data';

  /// البايتات الخام (بعد فك base64).
  Uint8List get bytes => base64Decode(data);

  Map<String, dynamic> toJson() => {
        'id': id,
        'convId': convId,
        'messageId': messageId,
        'senderId': senderId,
        'kind': kind,
        'contentType': contentType,
        'data': data,
        'sizeBytes': sizeBytes,
        'durationSec': durationSec,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ChatMediaDoc.fromJson(Map<String, dynamic> json) {
    return ChatMediaDoc(
      id: json['id'] as String? ?? '',
      convId: json['convId'] as String? ?? '',
      messageId: json['messageId'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      kind: json['kind'] as String? ?? 'image',
      contentType: json['contentType'] as String? ?? 'image/jpeg',
      data: json['data'] as String? ?? '',
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      durationSec: (json['durationSec'] as num?)?.toInt(),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : null,
    );
  }
}

/// محادثة: فردية (عضوين) أو جماعية (مجموعة).
class Conversation {
  Conversation({
    required this.id,
    required this.title,
    required this.memberIds,
    this.isGroup = false,
    List<ChatMessage>? messages,
    this.isTyping = false,
    this.pinnedMessageId,
    this.isMuted = false,
    this.isArchived = false,
    Map<String, bool>? featureOverrides,
    this.isGlobal = false, // الشات العالمي: غرفة عامة واحدة لكل المستخدمين
    this.groupPasswordHash, // hash كلمة مرور قفل المجموعة (null = مش مقفولة) — النص الصريح عمره ما بيتخزن
  })  : featureOverrides = featureOverrides ?? {},
        messages = messages ?? [];

  final String id;
  String title; // اسم المحادثة الظاهر في القايمة (اسم الشخص أو اسم المجموعة)
  List<String> memberIds; // معرّفات الأعضاء (في الفردية: اتنين، وفي المجموعة: الكل)
  bool isGroup;
  bool isGlobal; // true = الشات العالمي 🌍 (كل المستخدمين أعضاء فيه)
  List<ChatMessage> messages;
  String? pinnedMessageId; // الرسالة المثبّتة (بتفضل ظاهرة فوق المحادثة)
  bool isMuted; // كتم إشعارات المحادثة دي (إعداد لكل محادثة)
  bool isArchived; // في الأرشيف (مخفية من القائمة الرئيسية)
  Map<String, bool> featureOverrides; // مزايا خاصة بالمجموعة دي
  // (مثال: صور مفتوحة في المجموعة دي بس حتى لو مقفولة للشخص)
  String? groupPasswordHash; // hash كلمة مرور قفل المجموعة (الأدمن بيحطها) — SHA-256 مملّح ومكرر

  /// مؤشر "يكتب الآن..." — محاكاة محلية، بيتشغّل لما يوصل رد تلقائي.
  bool isTyping;

  /// الرسالة المثبّتة (لو فيه).
  ChatMessage? get pinnedMessage {
    if (pinnedMessageId == null) return null;
    for (final m in messages) {
      if (m.id == pinnedMessageId) return m;
    }
    return null;
  }

  /// آخر رسالة غير محذوفة (للعرض في قائمة المحادثات).
  ChatMessage? get lastMessage {
    for (var i = messages.length - 1; i >= 0; i--) {
      if (!messages[i].isDeleted) return messages[i];
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'memberIds': memberIds,
        'isGroup': isGroup,
        'isGlobal': isGlobal,
        'messages': messages.map((m) => m.toJson()).toList(),
        'pinnedMessageId': pinnedMessageId,
        'isMuted': isMuted,
        'isArchived': isArchived,
        'groupPasswordHash': groupPasswordHash,
        'featureOverrides': featureOverrides,
      };

  factory Conversation.fromJson(Map<String, dynamic> json) {
    return Conversation(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      memberIds: (json['memberIds'] as List? ?? []).cast<String>(),
      isGroup: json['isGroup'] as bool? ?? false,
      isGlobal: json['isGlobal'] as bool? ?? false,
      messages: (json['messages'] as List? ?? [])
          .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
          .toList(),
      pinnedMessageId: json['pinnedMessageId'] as String?,
      isMuted: json['isMuted'] as bool? ?? false,
      isArchived: json['isArchived'] as bool? ?? false,
      groupPasswordHash: json['groupPasswordHash'] as String? ??
          json['groupPassword'] as String?, // القديم نص صريح — بيتهجّر لـ hash أول مرة يفتح المالك
      featureOverrides:
          (json['featureOverrides'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, v as bool),
      ),
    );
  }
}

// ================= تذاكر خدمة العملاء =================

/// رسالة داخل تذكرة خدمة عملاء.
class TicketMessage {
  TicketMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.time,
    this.fromSupport = false,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String text;
  final DateTime time;
  final bool fromSupport; // true = رد من الأدمن/المشرف

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'senderName': senderName,
        'text': text,
        'time': time.toIso8601String(),
        'fromSupport': fromSupport,
      };

  factory TicketMessage.fromJson(Map<String, dynamic> json) {
    return TicketMessage(
      id: json['id'] as String,
      senderId: json['senderId'] as String,
      senderName: json['senderName'] as String,
      text: json['text'] as String,
      time: DateTime.parse(json['time'] as String),
      fromSupport: json['fromSupport'] as bool? ?? false,
    );
  }
}

/// تذكرة خدمة عملاء: المستخدم يبعت شكوى/استفسار، والأدمن يرد عليها.
class SupportTicket {
  SupportTicket({
    required this.id,
    required this.userId,
    required this.userName,
    required this.title,
    this.status = TicketStatus.open,
    required this.createdAt,
    List<TicketMessage>? messages,
    this.isPriority = false,
    this.aiSummary,
    this.assignedToId,
    this.assignedToName,
    this.category, // نوع التذكرة: "اعتراض على الحظر"، "مشكلة عامة"... إلخ
    this.featureRequestId, // طلب ميزة مرتبط (لو التذكرة دي طلب تفعيل ميزة)
    this.closeReason, // سبب قفل التذكرة (بيظهر للمستخدم مع قرار القفل)
    this.chatLockedForUser = false, // الدعم قفل الكتابة على المستخدم في التذكرة دي
    this.assignedAt, // وقت تحويل التذكرة لشخص من الدعم
  }) : messages = messages ?? [];

  final String id;
  final String userId;
  final String userName;
  String title;
  TicketStatus status;
  final DateTime createdAt;
  List<TicketMessage> messages;
  bool isPriority; // أولوية في خدمة العملاء (من شارة أو من الأدمن)
  String? aiSummary; // ملخص المساعد الذكي للمشكلة (عند التحويل للأدمن)
  String? assignedToId; // المشرف اللي التذكرة متحولة ليه (لو فيه)
  String? assignedToName;
  String? category; // نوع التذكرة (مثلاً: اعتراض على الحظر)
  String? featureRequestId; // id طلب الميزة المرتبط (إن وُجد)
  String? closeReason; // سبب قفل التذكرة (بيظهر للمستخدم مع قرار القفل)
  bool chatLockedForUser; // الدعم قفل الكتابة على المستخدم في التذكرة دي
  DateTime? assignedAt; // وقت تحويل التذكرة لشخص من الدعم

  /// المستخدم بعت رسالته ولسه مستني رد الدعم: مايبعتش رسالة تانية
  /// في التذكرة دي لحد ما حد من المشرفين/المالك يرد عليه بنفسه.
  /// (رد المساعد الذكي مش بيفتح الباب — لازم رد إنسان من الدعم).
  bool get userWaitsForStaffReply {
    if (status == TicketStatus.closed || status == TicketStatus.resolved) {
      return false;
    }
    if (messages.isEmpty) return false;
    // آخر رسالة "حقيقية" (من المستخدم أو من إنسان في الدعم أو من
    // المساعد) — رسايل النظام (تحويل/قفل/فتح) بتتجاهل، عشان
    // قفل/فتح المحادثة ما يغيّرش حالة الانتظار لوحده.
    final last = messages.lastWhere(
      (m) => m.senderId != 'system',
      orElse: () => messages.last,
    );
    // رد إنسان من الدعم بس هو اللي بيفتح الباب — رد المساعد الذكي
    // مش بيعتبر رد.
    final staffReplied = last.fromSupport && last.senderId != 'ai';
    return !staffReplied;
  }

  /// التذكرة اتحولت لشخص معيّن من الدعم ولسه مستنية رده هو:
  /// بيظهر للمستخدم «جاري التحويل إلى فلان — في انتظار رده».
  bool get waitsForAssigneeReply {
    if (assignedToId == null) return false;
    if (status == TicketStatus.closed || status == TicketStatus.resolved) {
      return false;
    }
    final since = assignedAt ?? createdAt;
    // رد إنسان من الدعم بعد التحويل (مش رد المساعد الذكي ولا رسايل النظام).
    final replied = messages.any((m) =>
        m.fromSupport &&
        m.senderId != 'ai' &&
        m.senderId != 'system' &&
        m.time.isAfter(since));
    return !replied;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'userName': userName,
        'title': title,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
        'isPriority': isPriority,
        'aiSummary': aiSummary,
        'assignedToId': assignedToId,
        'assignedToName': assignedToName,
        'category': category,
        'featureRequestId': featureRequestId,
        'closeReason': closeReason,
        'chatLockedForUser': chatLockedForUser,
        'assignedAt': assignedAt?.toIso8601String(),
      };

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: json['id'] as String,
      userId: json['userId'] as String,
      userName: json['userName'] as String,
      title: json['title'] as String,
      status: TicketStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => TicketStatus.open,
      ),
      createdAt: DateTime.parse(json['createdAt'] as String),
      messages: (json['messages'] as List)
          .map((m) => TicketMessage.fromJson(m as Map<String, dynamic>))
          .toList(),
      isPriority: json['isPriority'] as bool? ?? false,
      aiSummary: json['aiSummary'] as String?,
      assignedToId: json['assignedToId'] as String?,
      assignedToName: json['assignedToName'] as String?,
      category: json['category'] as String?,
      featureRequestId: json['featureRequestId'] as String?,
      closeReason: json['closeReason'] as String?,
      chatLockedForUser: json['chatLockedForUser'] as bool? ?? false,
      assignedAt: json['assignedAt'] == null
          ? null
          : DateTime.parse(json['assignedAt'] as String),
    );
  }
}

// ================= الإشعارات =================

/// إشعار داخل التطبيق (بيظهر في صفحة الإشعارات وجرس الرئيسية).
/// [targetUserId]: null = الإشعار للكل، أو معرّف مستخدم واحد بس
/// اللي يشوفه. [isForced]: إشعار إجباري — يظهر في نص الشاشة
/// بملء الشاشة فوق أي حاجة لحد ما المستخدم يقراه ويأكّد.
class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.time,
    this.isRead = false,
    this.kind = 'message', // message | read | ticket | system | badge | forced
    this.targetType, // 'conversation' | 'ticket' | 'badges' | 'forced' | null
    this.targetId, // معرّف المحادثة/التذكرة اللي الإشعار يودّي ليها
    this.targetUserId, // null = للكل
    this.isForced = false,
    this.category =
        'personal', // 'personal' = إشعاراتي (للكل أو ليا بس) | 'staff' = إشعارات الإدارة (المشرفين والمالك بس)
  });

  final String id;
  final String title;
  final String body;
  final DateTime time;
  bool isRead;
  final String kind;
  final String? targetType;
  final String? targetId;
  final String? targetUserId;
  final bool isForced;
  final String category; // 'personal' | 'staff'

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'time': time.toIso8601String(),
        'isRead': isRead,
        'kind': kind,
        'targetType': targetType,
        'targetId': targetId,
        'targetUserId': targetUserId,
        'isForced': isForced,
        'category': category,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      title: json['title'] as String,
      body: json['body'] as String,
      time: DateTime.parse(json['time'] as String),
      isRead: json['isRead'] as bool? ?? false,
      kind: json['kind'] as String? ?? 'message',
      targetType: json['targetType'] as String?,
      targetId: json['targetId'] as String?,
      targetUserId: json['targetUserId'] as String?,
      isForced: json['isForced'] as bool? ?? false,
      category: json['category'] as String? ?? 'personal',
    );
  }
}

// ================= حظر محادثة بين اتنين =================

/// حظر محادثة بين شخصين محددين: الاتنين ما يقدروش يكلموا بعض،
//  حتى لو كل واحد فيهم يقدر يكلم باقي الناس عادي.
class PairBlock {
  PairBlock({
    required this.id,
    required this.userAId,
    required this.userAName,
    required this.userBId,
    required this.userBName,
    required this.reason,
    required this.createdAt,
    this.isActive = true,
  });

  final String id;
  final String userAId;
  final String userAName;
  final String userBId;
  final String userBName;
  final String reason;
  final DateTime createdAt;
  bool isActive;

  Map<String, dynamic> toJson() => {
        'id': id,
        'userAId': userAId,
        'userAName': userAName,
        'userBId': userBId,
        'userBName': userBName,
        'reason': reason,
        'createdAt': createdAt.toIso8601String(),
        'isActive': isActive,
      };

  factory PairBlock.fromJson(Map<String, dynamic> json) {
    return PairBlock(
      id: json['id'] as String,
      userAId: json['userAId'] as String,
      userAName: json['userAName'] as String,
      userBId: json['userBId'] as String,
      userBName: json['userBName'] as String,
      reason: json['reason'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      isActive: json['isActive'] as bool? ?? true,
    );
  }
}

// ================= تنبيهات وبث الأدمن =================

/// تنبيه بارز من الأدمن يظهر على شاشة مستخدم معيّن (أو الكل):
/// رسالة إجبارية باينة فوق كل حاجة لحد ما الأدمن يلغيها.
class AdminNotice {
  AdminNotice({
    required this.id,
    this.targetUserId, // null = لكل المستخدمين
    this.targetUserName,
    required this.text,
    required this.createdAt,
    this.isActive = true,
  });

  final String id;
  final String? targetUserId;
  final String? targetUserName;
  final String text;
  final DateTime createdAt;
  bool isActive;

  Map<String, dynamic> toJson() => {
        'id': id,
        'targetUserId': targetUserId,
        'targetUserName': targetUserName,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'isActive': isActive,
      };

  factory AdminNotice.fromJson(Map<String, dynamic> json) {
    return AdminNotice(
      id: json['id'] as String,
      targetUserId: json['targetUserId'] as String?,
      targetUserName: json['targetUserName'] as String?,
      text: json['text'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      isActive: json['isActive'] as bool? ?? true,
    );
  }
}

/// بث/إعلان من الأدمن: رسالة توصل مباشرة لكل المستخدمين أو لمستخدم محدد،
//  وتظهر بشكل مميز وفخم في الرئيسية + إشعار داخل التطبيق.
class AdminBroadcast {
  AdminBroadcast({
    required this.id,
    this.targetUserId, // null = بث للكل
    this.targetUserName,
    required this.text,
    required this.createdAt,
    required this.fromAdminName,
  });

  final String id;
  final String? targetUserId;
  final String? targetUserName;
  final String text;
  final DateTime createdAt;
  final String fromAdminName;

  Map<String, dynamic> toJson() => {
        'id': id,
        'targetUserId': targetUserId,
        'targetUserName': targetUserName,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'fromAdminName': fromAdminName,
      };

  factory AdminBroadcast.fromJson(Map<String, dynamic> json) {
    return AdminBroadcast(
      id: json['id'] as String,
      targetUserId: json['targetUserId'] as String?,
      targetUserName: json['targetUserName'] as String?,
      text: json['text'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      fromAdminName: json['fromAdminName'] as String,
    );
  }
}

// ================= البلاغات =================

/// بلاغ من مستخدم عن رسالة أو شخص — الأدمن يراجعه ويقرر (حذف/حظر/تجاهل).
class Report {
  Report({
    required this.id,
    required this.reporterId,
    required this.reporterName,
    required this.targetType, // 'message' أو 'user' أو 'general' (مشكلة عامة)
    required this.targetId,
    required this.targetUserId,
    required this.targetUserName,
    this.messageText,
    required this.reason, // السبب (فئة مختارة: إساءة/محتوى/احتيال/...)
    this.description, // إيه المشكلة؟ شرح المستخدم بالتفصيل
    required this.createdAt,
    this.status = 'pending', // pending | resolved | dismissed
    this.actionTaken,
    this.adminReply, // رد الأدمن للمُبلِّغ — بيظهر للمُبلِّغ هو بس
    this.reviewedBy,
  });

  final String id;
  final String reporterId;
  final String reporterName;
  final String targetType;
  final String targetId;
  final String targetUserId;
  final String targetUserName;
  final String? messageText;
  final String reason;
  final String? description;
  final DateTime createdAt;
  String status;
  String? actionTaken;
  String? adminReply;
  String? reviewedBy;

  Map<String, dynamic> toJson() => {
        'id': id,
        'reporterId': reporterId,
        'reporterName': reporterName,
        'targetType': targetType,
        'targetId': targetId,
        'targetUserId': targetUserId,
        'targetUserName': targetUserName,
        'messageText': messageText,
        'reason': reason,
        'description': description,
        'createdAt': createdAt.toIso8601String(),
        'status': status,
        'actionTaken': actionTaken,
        'adminReply': adminReply,
        'reviewedBy': reviewedBy,
      };

  factory Report.fromJson(Map<String, dynamic> json) {
    return Report(
      id: json['id'] as String,
      reporterId: json['reporterId'] as String,
      reporterName: json['reporterName'] as String,
      targetType: json['targetType'] as String,
      targetId: json['targetId'] as String,
      targetUserId: json['targetUserId'] as String,
      targetUserName: json['targetUserName'] as String,
      messageText: json['messageText'] as String?,
      reason: json['reason'] as String,
      description: json['description'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      status: json['status'] as String? ?? 'pending',
      actionTaken: json['actionTaken'] as String?,
      adminReply: json['adminReply'] as String?,
      reviewedBy: json['reviewedBy'] as String?,
    );
  }
}

// ================= سجل النشاط =================

/// سجل نشاط: كل إجراء يعمله الأدمن أو المشرف بيتسجل بالتاريخ.
class ActivityLogEntry {
  ActivityLogEntry({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.action,
    required this.details,
    required this.time,
  });

  final String id;
  final String actorId;
  final String actorName;
  final String action;
  final String details;
  final DateTime time;

  Map<String, dynamic> toJson() => {
        'id': id,
        'actorId': actorId,
        'actorName': actorName,
        'action': action,
        'details': details,
        'time': time.toIso8601String(),
      };

  factory ActivityLogEntry.fromJson(Map<String, dynamic> json) {
    return ActivityLogEntry(
      id: json['id'] as String,
      actorId: json['actorId'] as String,
      actorName: json['actorName'] as String,
      action: json['action'] as String,
      details: json['details'] as String,
      time: DateTime.parse(json['time'] as String),
    );
  }
}

// ================= الرسايل المجدولة =================

/// رسالة مجدولة: إعلان يتبعت تلقائياً في وقت معيّن (للكل أو لمستخدم محدد).
class ScheduledMessage {
  ScheduledMessage({
    required this.id,
    required this.text,
    this.targetUserId,
    this.targetUserName,
    required this.scheduledAt,
    required this.createdBy,
    this.isSent = false,
  });

  final String id;
  final String text;
  final String? targetUserId;
  final String? targetUserName;
  final DateTime scheduledAt;
  final String createdBy;
  bool isSent;

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'targetUserId': targetUserId,
        'targetUserName': targetUserName,
        'scheduledAt': scheduledAt.toIso8601String(),
        'createdBy': createdBy,
        'isSent': isSent,
      };

  factory ScheduledMessage.fromJson(Map<String, dynamic> json) {
    return ScheduledMessage(
      id: json['id'] as String,
      text: json['text'] as String,
      targetUserId: json['targetUserId'] as String?,
      targetUserName: json['targetUserName'] as String?,
      scheduledAt: DateTime.parse(json['scheduledAt'] as String),
      createdBy: json['createdBy'] as String,
      isSent: json['isSent'] as bool? ?? false,
    );
  }
}

// ================= الشارات =================

/// تعريف شارة: اسم وأيقونة ولون وشكل وشروط الحصول عليها ومزاياها.
//  الشروط: 'messages' (عدد رسائل)، 'days' (مدة عضوية بالأيام)،
//  'manual' (منح مباشر من الأدمن بس). المزايا: صور/مجموعات/صوتي/
//  أولوية دعم/حد رسائل أعلى — الأدمن بيحددها من لوحة التحكم.
class BadgeDef {
  BadgeDef({
    required this.id,
    required this.name,
    this.icon = '🏅',
    this.colorValue = 0xFFFFA000,
    this.shape = 'star', // star | crown | shield | flame
    this.conditionType = 'manual',
    this.conditionValue = 0,
    Map<String, bool>? perks,
    this.extraMessageLimit = 0,
    this.nameStyle = 'normal', // normal | gold | glow
  }) : perks = perks ??
            {
              'sendImages': false,
              'createGroups': false,
              'voiceMessages': false,
              'prioritySupport': false,
            };

  final String id;
  String name;
  String icon;
  int colorValue;
  String shape;
  String conditionType;
  int conditionValue;
  Map<String, bool> perks;
  int extraMessageLimit; // رسائل إضافية في الدقيقة لصاحب الشارة
  String nameStyle;

  /// وصف شرط الحصول على الشارة (بيظهر في التطبيق).
  String get conditionLabel {
    switch (conditionType) {
      case 'messages':
        return 'ابعت $conditionValue رسالة أو أكتر';
      case 'days':
        return 'عضو من $conditionValue يوم أو أكتر';
      case 'manual':
        return 'منح مباشر من الأدمن';
      default:
        return 'بدون شرط محدد';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'colorValue': colorValue,
        'shape': shape,
        'conditionType': conditionType,
        'conditionValue': conditionValue,
        'perks': perks,
        'extraMessageLimit': extraMessageLimit,
        'nameStyle': nameStyle,
      };

  factory BadgeDef.fromJson(Map<String, dynamic> json) {
    return BadgeDef(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      icon: json['icon'] as String? ?? '🏅',
      colorValue: json['colorValue'] as int? ?? 0xFFFFA000,
      shape: json['shape'] as String? ?? 'star',
      conditionType: json['conditionType'] as String? ?? 'manual',
      conditionValue: json['conditionValue'] as int? ?? 0,
      perks: (json['perks'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, v as bool),
      ),
      extraMessageLimit: json['extraMessageLimit'] as int? ?? 0,
      nameStyle: json['nameStyle'] as String? ?? 'normal',
    );
  }
}

// ================= أكواد الدعوة =================

/// كود دعوة: بيدخّل مستخدم جديد للتطبيق (لو الدخول بالدعوة مطلوب)،
/// وممكن يفتحله مزايا أو يمنحه شارة مبدئية من أول ما يدخل.
/// الكود ليه حد استخدامات (maxUses) وتاريخ انتهاء اختياري،
/// وبيتلغي لو الأدمن وقّفه أو خلصت استخداماته أو انتهى تاريخه.
class InviteCode {
  InviteCode({
    required this.id,
    required this.code,
    required this.createdBy,
    required this.createdAt,
    this.isActive = true,
    this.maxUses = 1,
    this.usesCount = 0,
    this.usedBy,
    this.usedAt,
    Map<String, bool>? features, // المميزات اللي الكود بيفتحها
    this.badgeId, // شارة مبدئية للي يدخل بالكود (اختياري)
    this.expiresAt, // تاريخ انتهاء الكود (null = من غير انتهاء)
    List<String>? usedByNames, // مين استخدم الكود (لصفحة الأدمن)
  })  : features = features ?? {},
        usedByNames = usedByNames ?? [];

  final String id;
  final String code; // الكود نفسه اللي المستخدم بيكتبه في شاشة الدخول (مثال: CHAT-2026)
  final String createdBy; // اسم الأدمن اللي عمل الكود
  final DateTime createdAt;
  bool isActive; // الأدمن يقدر يوقّف الكود من غير ما يمسحه
  int maxUses; // أقصى عدد استخدامات مسموح (1 = لشخص واحد)
  int usesCount; // كام مرة اتستخدم لحد دلوقتي
  String? usedBy; // معرّف آخر مستخدم دخل بالكود (null = لسه ما اتستخدمش)
  DateTime? usedAt; // إمتى اتستخدم آخر مرة (null = لسه ما اتستخدمش)
  Map<String, bool> features; // مزايا بيفتحها الكود للي يدخل بيه
  String? badgeId; // شارة مبدئية للي يدخل بالكود (null = من غير شارة)
  DateTime? expiresAt; // تاريخ انتهاء الكود (null = من غير انتهاء)
  List<String> usedByNames; // أسماء اللي استخدموا الكود (لصفحة الأدمن)

  /// هل الكود لشخص واحد ولا لمجموعة؟ (حسب عدد الاستخدامات المسموح).
  String get scopeLabel =>
      maxUses <= 1 ? 'لشخص واحد' : 'لمجموعة (حتى $maxUses)';

  /// هل الكود لسه صالح للاستخدام؟ (فعّال + ما خلصش + ما انتهاش تاريخه).
  bool get isUsable {
    if (!isActive || usesCount >= maxUses) return false;
    if (expiresAt != null && DateTime.now().isAfter(expiresAt!)) {
      return false;
    }
    return true;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'createdBy': createdBy,
        'createdAt': createdAt.toIso8601String(),
        'isActive': isActive,
        'maxUses': maxUses,
        'usesCount': usesCount,
        'usedBy': usedBy,
        'usedAt': usedAt?.toIso8601String(),
        'features': features,
        'badgeId': badgeId,
        'expiresAt': expiresAt?.toIso8601String(),
        'usedByNames': usedByNames,
      };

  factory InviteCode.fromJson(Map<String, dynamic> json) {
    return InviteCode(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      createdBy: json['createdBy'] as String? ?? '',
      createdAt: json['createdAt'] == null
          ? DateTime.now()
          : DateTime.parse(json['createdAt'] as String),
      isActive: json['isActive'] as bool? ?? true,
      maxUses: json['maxUses'] as int? ?? 1,
      usesCount: json['usesCount'] as int? ?? 0,
      usedBy: json['usedBy'] as String?,
      usedAt: json['usedAt'] != null
          ? DateTime.parse(json['usedAt'] as String)
          : null,
      features: (json['features'] as Map<String, dynamic>? ?? {}).map(
        (k, v) => MapEntry(k, v as bool),
      ),
      badgeId: json['badgeId'] as String?,
      expiresAt: json['expiresAt'] != null
          ? DateTime.parse(json['expiresAt'] as String)
          : null,
      usedByNames: (json['usedByNames'] as List? ?? []).cast<String>(),
    );
  }
}

// ================= الإغلاق الكامل (Lockdown) =================

/// تحويل مرن لقيمة تاريخ من Firestore: Timestamp (من القراءة
/// المباشرة — عنده toDate) أو نص ISO (من الكاش المحلي) أو millis.
DateTime? _parseLockdownDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) {
    try {
      return DateTime.parse(v);
    } catch (_) {
      return null;
    }
  }
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  try {
    return (v as dynamic).toDate() as DateTime?;
  } catch (_) {}
  return null;
}

/// حالة الإغلاق الكامل (مستند واحد lockdown/state — غيابه = مفتوح).
class LockdownState {
  LockdownState({
    this.enabled = false,
    this.enabledAt,
    this.enabledBy = '',
  });

  bool enabled;
  DateTime? enabledAt;
  String enabledBy;

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'enabledAt': enabledAt?.toIso8601String(),
        'enabledBy': enabledBy,
      };

  factory LockdownState.fromJson(Map<String, dynamic> json) {
    return LockdownState(
      enabled: json['enabled'] as bool? ?? false,
      enabledAt: _parseLockdownDate(json['enabledAt']),
      enabledBy: json['enabledBy'] as String? ?? '',
    );
  }
}

/// كود دخول أثناء الإغلاق (مستند lockdownCodes/{code} — الـ id هو
/// الكود نفسه). الكود لشخص واحد: أول استخدام بيربطه بالمستخدم
/// (boundUserId) فمينفعش مستخدم تاني يستخدمه، ونفس المستخدم يقدر
/// يستخدمه على كل أجهزته.
class LockdownCode {
  LockdownCode({
    required this.id,
    required this.code,
    required this.createdBy,
    required this.createdAt,
    this.expiresAt,
    this.boundUserId,
    this.revoked = false,
    this.revokedAt,
    this.note = '',
  });

  final String id;
  final String code; // الكود نفسه اللي المستخدم بيكتبه
  final String createdBy; // معرّف المالك اللي عمل الكود
  final DateTime createdAt;
  DateTime? expiresAt; // null = دائم (من غير انتهاء)
  String? boundUserId; // null = لسه ما اتستخدمش
  bool revoked;
  DateTime? revokedAt;
  String note;

  /// أبجدية الكود: من غير الحروف/الأرقام المتلخبطة (0/O/1/I/L).
  static const String _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static const int codeLength = 12;

  /// توليد كود عشوائي آمن (12 حرف).
  static String generate() {
    final r = Random.secure();
    return List.generate(
      codeLength,
      (_) => _alphabet[r.nextInt(_alphabet.length)],
    ).join();
  }

  /// هل الكود انتهى تاريخه؟ (الدائم مش بينتهي).
  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  /// هل الكود صالح للاستخدام؟ (مش ملغي ومش منتهي ولسه ما اتربطش).
  bool get isUsable => !revoked && !isExpired && boundUserId == null;

  String get statusLabel {
    if (revoked) return 'ملغي 🚫';
    if (isExpired) return 'منتهي ⏰';
    if (boundUserId != null) return 'مستخدم 👤';
    return 'نشط ✅';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'createdBy': createdBy,
        'createdAt': createdAt.toIso8601String(),
        'expiresAt': expiresAt?.toIso8601String(),
        'boundUserId': boundUserId,
        'revoked': revoked,
        'revokedAt': revokedAt?.toIso8601String(),
        'note': note,
      };

  factory LockdownCode.fromJson(Map<String, dynamic> json) {
    return LockdownCode(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      createdBy: json['createdBy'] as String? ?? '',
      createdAt: _parseLockdownDate(json['createdAt']) ?? DateTime.now(),
      expiresAt: _parseLockdownDate(json['expiresAt']),
      boundUserId: json['boundUserId'] as String?,
      revoked: json['revoked'] as bool? ?? false,
      revokedAt: _parseLockdownDate(json['revokedAt']),
      note: json['note'] as String? ?? '',
    );
  }
}

/// منحة دخول لمستخدم أثناء الإغلاق (مستند lockdownAccess/{userId}).
/// المنحة غير قابلة للتعديل — الإلغاء بيتم من الكود نفسه (revoked).
class LockdownAccess {
  LockdownAccess({
    required this.userId,
    required this.codeId,
    required this.grantedAt,
    this.expiresAt,
  });

  final String userId;
  final String codeId;
  final DateTime grantedAt;
  DateTime? expiresAt; // null = دائم (مطابق لتاريخ انتهاء الكود)

  /// هل المنحة انتهت؟ (الدائمة مش بتنتهي).
  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  /// الوقت المتبقي على انتهاء المنحة (null = دائم).
  Duration? get remaining => expiresAt?.difference(DateTime.now());

  Map<String, dynamic> toJson() => {
        'id': userId,
        'userId': userId,
        'codeId': codeId,
        'grantedAt': grantedAt.toIso8601String(),
        'expiresAt': expiresAt?.toIso8601String(),
      };

  factory LockdownAccess.fromJson(Map<String, dynamic> json) {
    return LockdownAccess(
      userId: json['userId'] as String? ?? '',
      codeId: json['codeId'] as String? ?? '',
      grantedAt: _parseLockdownDate(json['grantedAt']) ?? DateTime.now(),
      expiresAt: _parseLockdownDate(json['expiresAt']),
    );
  }
}

/// محاولات كود غلط لمستخدم (مستند lockdownAttempts/{userId}).
/// كل 5 محاولات فاشلة → قفل 15 دقيقة. العدّاد تراكمي (القواعد
/// بتمنع تصفيره من التطبيق — كل محاولة بتزود 1 بس).
class LockdownAttempts {
  LockdownAttempts({
    required this.userId,
    this.failedCount = 0,
    this.lockedUntil,
    this.lastAttemptAt,
  });

  final String userId;
  int failedCount;
  DateTime? lockedUntil;
  DateTime? lastAttemptAt;

  static const int maxAttempts = 5;
  static const Duration lockDuration = Duration(minutes: 15);

  /// هل المحاولات مقفولة دلوقتي؟
  bool get isLocked =>
      lockedUntil != null && DateTime.now().isBefore(lockedUntil!);

  /// كام محاولة فاضلة قبل القفل (0 لو مقفول).
  int get remainingAttempts {
    if (isLocked) return 0;
    return maxAttempts - (failedCount % maxAttempts);
  }

  Map<String, dynamic> toJson() => {
        'id': userId,
        'userId': userId,
        'failedCount': failedCount,
        'lockedUntil': lockedUntil?.toIso8601String(),
        'lastAttemptAt': lastAttemptAt?.toIso8601String(),
      };

  factory LockdownAttempts.fromJson(Map<String, dynamic> json) {
    return LockdownAttempts(
      userId: json['userId'] as String? ?? '',
      failedCount: json['failedCount'] as int? ?? 0,
      lockedUntil: _parseLockdownDate(json['lockedUntil']),
      lastAttemptAt: _parseLockdownDate(json['lastAttemptAt']),
    );
  }
}

// ================= الاستطلاعات =================

/// خيار واحد في الاستطلاع (نص + مين صوّت عليه).
class PollOption {
  PollOption({required this.text, List<String>? voterIds})
      : voterIds = voterIds ?? [];

  final String text;
  List<String> voterIds; // معرّفات المستخدمين اللي صوّتوا على الخيار ده

  Map<String, dynamic> toJson() => {'text': text, 'voterIds': voterIds};

  factory PollOption.fromJson(Map<String, dynamic> json) {
    return PollOption(
      text: json['text'] as String,
      voterIds: (json['voterIds'] as List? ?? []).cast<String>(),
    );
  }
}

/// استطلاع/تصويت داخل محادثة: سؤال + خيارات، والمستخدمين يصوتوا.
class Poll {
  Poll({
    required this.id,
    required this.conversationId,
    required this.messageId,
    required this.question,
    required this.options,
    required this.createdBy,
    required this.createdAt,
    this.isClosed = false,
  });

  final String id;
  final String conversationId; // المحادثة اللي الاستطلاع اتبعت فيها
  final String messageId; // الرسالة اللي شايلة الاستطلاع (نوعها poll)
  final String question;
  List<PollOption> options;
  final String createdBy;
  final DateTime createdAt;
  bool isClosed;

  /// إجمالي الأصوات.
  int get totalVotes => options.fold(0, (sum, o) => sum + o.voterIds.length);

  /// صوّت المستخدم ده على أي خيار؟ (رقم الخيار أو null).
  int? myVote(String userId) {
    for (var i = 0; i < options.length; i++) {
      if (options[i].voterIds.contains(userId)) return i;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'conversationId': conversationId,
        'messageId': messageId,
        'question': question,
        'options': options.map((o) => o.toJson()).toList(),
        'createdBy': createdBy,
        'createdAt': createdAt.toIso8601String(),
        'isClosed': isClosed,
      };

  factory Poll.fromJson(Map<String, dynamic> json) {
    return Poll(
      id: json['id'] as String,
      conversationId: json['conversationId'] as String,
      messageId: json['messageId'] as String,
      question: json['question'] as String,
      options: (json['options'] as List)
          .map((o) => PollOption.fromJson(o as Map<String, dynamic>))
          .toList(),
      createdBy: json['createdBy'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      isClosed: json['isClosed'] as bool? ?? false,
    );
  }
}

// ================= الرسايل الإجبارية من الأدمن =================

/// رسالة أدمن إجبارية: توقف الشاشة وتظهر بملء الشاشة بنص الأدمن،
//  ولازم المستخدم يقراها ويضغط تأكيد عشان يكمل استخدام التطبيق.
//  ممكن تتبعت لشخص معيّن أو للتطبيق كله.
class ForcedMessage {
  ForcedMessage({
    required this.id,
    required this.text,
    this.targetUserId, // null = للكل
    this.targetUserName,
    required this.createdAt,
    required this.createdBy,
    List<String>? acknowledgedBy,
  }) : acknowledgedBy = acknowledgedBy ?? [];

  final String id;
  final String text;
  final String? targetUserId;
  final String? targetUserName;
  final DateTime createdAt;
  final String createdBy; // اسم الأدمن اللي بعت الرسالة الإجبارية
  List<String> acknowledgedBy; // مين أكّد إنه قراها

  /// هل المستخدم ده لسه ما أكّدش الرسالة دي؟
  bool isPendingFor(String userId) {
    if (targetUserId != null && targetUserId != userId) return false;
    return !acknowledgedBy.contains(userId);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'targetUserId': targetUserId,
        'targetUserName': targetUserName,
        'createdAt': createdAt.toIso8601String(),
        'createdBy': createdBy,
        'acknowledgedBy': acknowledgedBy,
      };

  factory ForcedMessage.fromJson(Map<String, dynamic> json) {
    return ForcedMessage(
      id: json['id'] as String,
      text: json['text'] as String,
      targetUserId: json['targetUserId'] as String?,
      targetUserName: json['targetUserName'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      createdBy: json['createdBy'] as String,
      acknowledgedBy: (json['acknowledgedBy'] as List? ?? []).cast<String>(),
    );
  }
}

// ================= الحالات =================

/// حالة (Story): نص بخلفية ملوّنة بتختفي لوحدها بعد 24 ساعة.
class StatusPost {
  StatusPost({
    required this.id,
    required this.userId,
    required this.userName,
    required this.text,
    this.colorValue = 0xFF00796B,
    required this.createdAt,
  }) : expiresAt = createdAt.add(const Duration(hours: 24)); // الحالة بتعيش 24 ساعة بس من وقت إنشائها

  final String id;
  final String userId;
  final String userName;
  final String text;
  final int colorValue; // لون خلفية الحالة
  final DateTime createdAt;
  final DateTime expiresAt; // بتتحسب تلقائياً: وقت الإنشاء + 24 ساعة

  /// هل لسه سارية؟ (ما عدّاش عليها 24 ساعة).
  bool get isActive => DateTime.now().isBefore(expiresAt);

  /// الوقت المتبقي قبل الاختفاء (بالساعات).
  int get hoursLeft => expiresAt.difference(DateTime.now()).inHours;

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'userName': userName,
        'text': text,
        'colorValue': colorValue,
        'createdAt': createdAt.toIso8601String(),
      };

  factory StatusPost.fromJson(Map<String, dynamic> json) {
    return StatusPost(
      id: json['id'] as String,
      userId: json['userId'] as String,
      userName: json['userName'] as String,
      text: json['text'] as String,
      colorValue: json['colorValue'] as int? ?? 0xFF00796B,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

// ================= طلبات المراسلة =================

/// حالة طلب المراسلة: مستني / اتقبل / اترفض بالحظر.
enum ChatRequestStatus { pending, accepted, blocked }

/// طلب مراسلة: مستخدم يبعت لشخص تاني طلب عشان يفتحوا شات خاص.
/// التاني يوافق (يتفتح شات خاص) أو يرفض بالحظر (المرسل يتحظر فوراً
/// وما يقدرش يبعت تاني).
class ChatRequest {
  ChatRequest({
    required this.id,
    required this.fromUserId,
    required this.fromUserName,
    required this.toUserId,
    required this.toUserName,
    this.status = ChatRequestStatus.pending,
    required this.createdAt,
  });

  final String id;
  final String fromUserId;
  final String fromUserName;
  final String toUserId;
  final String toUserName;
  ChatRequestStatus status;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'fromUserId': fromUserId,
        'fromUserName': fromUserName,
        'toUserId': toUserId,
        'toUserName': toUserName,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ChatRequest.fromJson(Map<String, dynamic> json) {
    return ChatRequest(
      id: json['id'] as String,
      fromUserId: json['fromUserId'] as String,
      fromUserName: json['fromUserName'] as String,
      toUserId: json['toUserId'] as String,
      toUserName: json['toUserName'] as String,
      status: ChatRequestStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => ChatRequestStatus.pending,
      ),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

// ================= سجل تغيير الأسماء =================

/// سجل تغيير اسم مستخدم: الاسم القديم والجديد والتاريخ.
/// الأدمن يشوفه في صفحة المستخدم عنده في لوحة التحكم.
class NameChangeRecord {
  NameChangeRecord({
    required this.id,
    required this.userId,
    required this.userName,
    required this.oldName,
    required this.newName,
    required this.changedAt,
  });

  final String id;
  final String userId;
  final String userName; // اسم المستخدم الحالي (وقت التغيير)
  final String oldName;
  final String newName;
  final DateTime changedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'userName': userName,
        'oldName': oldName,
        'newName': newName,
        'changedAt': changedAt.toIso8601String(),
      };

  factory NameChangeRecord.fromJson(Map<String, dynamic> json) {
    return NameChangeRecord(
      id: json['id'] as String,
      userId: json['userId'] as String,
      userName: json['userName'] as String,
      oldName: json['oldName'] as String,
      newName: json['newName'] as String,
      changedAt: DateTime.parse(json['changedAt'] as String),
    );
  }
}

// ================= طلبات تفعيل المزايا =================

/// طلب تفعيل ميزة مقفولة: المستخدم بيطلبه من "حسابي"،
/// والأدمن بيوافق أو بيرفض، والرد بيوصل للمستخدم في الإشعارات.
/// (status: pending | approved | rejected)
class FeatureRequest {
  FeatureRequest({
    required this.id,
    required this.userId,
    required this.userName,
    required this.feature,
    this.status = 'pending',
    required this.createdAt,
    this.decidedAt,
    this.adminReply,
    this.ticketId,
  });

  final String id;
  final String userId;
  final String userName;
  final String feature; // مفتاح الميزة (مثال: createGroups)
  String status; // 'pending' | 'approved' | 'rejected' | 'ignored'
  final DateTime createdAt;
  DateTime? decidedAt;
  String? adminReply; // رد الأدمن (سبب الرفض/التجاهل أو ملاحظة الموافقة)
  String? ticketId; // تذكرة الدعم المرتبطة بالطلب

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'userName': userName,
        'feature': feature,
        'status': status,
        'createdAt': createdAt.toIso8601String(),
        'decidedAt': decidedAt?.toIso8601String(),
        'adminReply': adminReply,
        'ticketId': ticketId,
      };

  factory FeatureRequest.fromJson(Map<String, dynamic> json) {
    return FeatureRequest(
      id: json['id'] as String,
      userId: json['userId'] as String,
      userName: json['userName'] as String,
      feature: json['feature'] as String,
      status: json['status'] as String? ?? 'pending',
      createdAt: DateTime.parse(json['createdAt'] as String),
      decidedAt: json['decidedAt'] == null
          ? null
          : DateTime.parse(json['decidedAt'] as String),
      adminReply: json['adminReply'] as String?,
      ticketId: json['ticketId'] as String?,
    );
  }
}

/// تصريح دخول مؤقت للوحة التحكم: المالك بينشئ كود وبيحدد
/// الصلاحيات اللي صاحبه يقدر يعملها (من الـ 11 صلاحية القابلة
/// للمنح — إدارة الأدوار وتغيير الإعدادات للمالك بس دايماً)،
/// وعدد مرات الاستخدام (1 = مرة واحدة، 0 = غير محدود)، ومدة
/// الصلاحية (null = علطول لحد ما المالك يلغيه).
/// صاحب التصريح بيدخل اللوحة بالكود من غير ما يبقى أدمن،
/// وبيشوف بس التبويبات اللي صلاحياته تسمح بيها، والباقي
/// مقفول عنده — وأي محاولة لعمل حاجة برّه صلاحياته بتترفض
/// في المخزن نفسه.
class AdminAccessGrant {
  AdminAccessGrant({
    required this.id,
    required this.code,
    required this.permissions,
    this.maxUses = 1,
    this.usesCount = 0,
    this.expiresAt,
    required this.createdBy,
    DateTime? createdAt,
    this.revoked = false,
    this.lastUsedAt,
    this.lastUsedBy,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String code;

  /// الصلاحيات الممنوحة (مفتاح الصلاحية → مسموح ولا لأ).
  final Map<String, bool> permissions;

  /// أقصى عدد مرات دخول (0 = غير محدود).
  final int maxUses;

  /// عدد مرات الدخول اللي اتستخدمت فعلاً.
  int usesCount;

  /// نهاية الصلاحية (null = بدون انتهاء).
  final DateTime? expiresAt;

  final String createdBy;
  final DateTime createdAt;

  /// المالك لغاه يدوياً.
  bool revoked;

  DateTime? lastUsedAt;
  String? lastUsedBy;

  /// انتهت مدته؟
  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  /// خلّص عدد مراته؟
  bool get isExhausted => maxUses > 0 && usesCount >= maxUses;

  /// صالح للاستخدام دلوقتي؟ (مش ملغي ولا منتهي ولا مستنفد)
  bool get isUsable => !revoked && !isExpired && !isExhausted;

  /// وصف مختصر للمدة المتبقية (للعرض في اللوحة).
  String get validityLabel {
    if (revoked) return 'ملغي ⛔';
    if (isExpired) return 'منتهي ⏰';
    if (isExhausted) return 'خلّص مراته 🔢';
    if (expiresAt == null) return 'علطول (لحد الإلغاء) ♾️';
    final left = expiresAt!.difference(DateTime.now());
    if (left.inDays >= 1) return 'فاضل ${left.inDays} يوم';
    if (left.inHours >= 1) return 'فاضل ${left.inHours} ساعة';
    return 'فاضل ${left.inMinutes} دقيقة';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'permissions': permissions,
        'maxUses': maxUses,
        'usesCount': usesCount,
        'expiresAt': expiresAt?.toIso8601String(),
        'createdBy': createdBy,
        'createdAt': createdAt.toIso8601String(),
        'revoked': revoked,
        'lastUsedAt': lastUsedAt?.toIso8601String(),
        'lastUsedBy': lastUsedBy,
      };

  factory AdminAccessGrant.fromJson(Map<String, dynamic> json) {
    final perms = <String, bool>{};
    final raw = json['permissions'];
    if (raw is Map) {
      for (final e in raw.entries) {
        perms[e.key.toString()] = e.value == true;
      }
    }
    return AdminAccessGrant(
      id: json['id'] as String,
      code: json['code'] as String,
      permissions: perms,
      maxUses: json['maxUses'] as int? ?? 1,
      usesCount: json['usesCount'] as int? ?? 0,
      expiresAt: json['expiresAt'] != null
          ? DateTime.parse(json['expiresAt'] as String)
          : null,
      createdBy: json['createdBy'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'] as String)
          : DateTime.now(),
      revoked: json['revoked'] as bool? ?? false,
      lastUsedAt: json['lastUsedAt'] != null
          ? DateTime.parse(json['lastUsedAt'] as String)
          : null,
      lastUsedBy: json['lastUsedBy'] as String?,
    );
  }
}

/// مدخل في دليل الجروبات العامة (v1.4.7) — اللي بيخلي أي مستخدم
/// يقدر يكتشف الجروبات وينضم لها من غير ما يكون عضو أصلاً
/// (قواعد الخصوصية بتمنع قراءة محادثات مش عضو فيها، فالدليل
/// هو القايمة العامة الوحيدة: عنوان + عدد أعضاء + مقفولة ولا لأ).
class GroupDirectoryEntry {
  final String convId;
  final String title;
  final int memberCount;
  final bool isLocked;
  final String createdBy;
  final String createdAt;

  const GroupDirectoryEntry({
    required this.convId,
    required this.title,
    this.memberCount = 0,
    this.isLocked = false,
    required this.createdBy,
    required this.createdAt,
  });

  GroupDirectoryEntry copyWith(
          {int? memberCount, bool? isLocked, String? title}) =>
      GroupDirectoryEntry(
        convId: convId,
        title: title ?? this.title,
        memberCount: memberCount ?? this.memberCount,
        isLocked: isLocked ?? this.isLocked,
        createdBy: createdBy,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': convId,
        'convId': convId,
        'title': title,
        'memberCount': memberCount,
        'isLocked': isLocked,
        'createdBy': createdBy,
        'createdAt': createdAt,
      };

  factory GroupDirectoryEntry.fromJson(Map<String, dynamic> json) {
    return GroupDirectoryEntry(
      convId: json['convId'] as String? ?? json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      memberCount: json['memberCount'] as int? ?? 0,
      isLocked: json['isLocked'] as bool? ?? false,
      createdBy: json['createdBy'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}
