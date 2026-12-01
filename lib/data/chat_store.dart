// chat_store.dart — المخزن المركزي للتطبيق (ChangeNotifier).
// مسؤول عن: تحميل وحفظ كل البيانات — Firestore هو المصدر الحقيقي
// (عبر cloud_sync.dart) وSharedPreferences كاش أوفلاين،
// إرسال/تعديل/حذف الرسايل، الإشعارات،
// التذاكر، الأدوار والمزايا، والحظر الكامل والمؤقت.
// ملاحظة: من v1.4.0 السيرفر حقيقي (Firebase) — الحفظ بيروح
// للسحابة عبر cloud_sync.dart من غير تغيير في الواجهة.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../core/password_hash.dart';
import '../logic/chat_logic.dart';
import '../models/models.dart';
import '../services/web_notifications.dart';
import '../services/push_payload.dart';
import '../services/push_service.dart';
import '../services/presence_visibility.dart';
import 'demo_data.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/firebase_backend.dart';
import 'cloud_sync.dart';

/// نتيجة محاولة إرسال رسالة (عشان الواجهة تعرض سبب المنع بوضوح).
enum SendResult {
  ok,
  blockedWord,
  userBlocked,
  userBanned,
  empty,
  pairBlocked,
  peerBlocked, // الشخص التاني حظرك شخصياً (أو إنت حظرته)
  spamLink, // فيها رابط والروابط ممنوعة
  duplicate, // تكرار نفس الرسالة
  rateLimited, // عدّى حد الرسائل في الدقيقة
  featureLocked, // الميزة المطلوبة (مؤقتة مثلاً) مقفولة عندك
  globalBanned, // محظور من الشات العالمي بس
  mediaTooBig, // ملف الميديا أكبر من الحد (1MB / دقيقتين للصوت) — لازم يتصغّر
  mediaQuota, // الكوتا اليومية خلصت أثناء رفع الميديا — جرّب بكرة
  mediaFailed, // فشل رفع الميديا (شبكة/صلاحيات) — جرّب تاني
  failed, // فشل غير متوقع أثناء الإرسال — لازم المستخدم يشوف خطأ
}

/// نتيجة محاولة الانضمام لمجموعة.
enum JoinGroupResult {
  /// انضم بنجاح.
  ok,
  /// كلمة المرور غلط (أو الجروب مقفول ومفيش كلمة مرور).
  wrongPassword,
  /// فشل تاني (شبكة/سحابة) — جرّب تاني.
  failed,
  /// عضو فيها أصلاً.
  alreadyMember,
}

/// نتيجة محاولة استرداد كود دخول أثناء الإغلاق.
enum LockdownRedeemResult {
  ok, // دخل بنجاح
  empty, // الكود فاضي
  wrongCode, // الكود مش موجود
  expired, // الكود انتهى تاريخه
  revoked, // الكود ملغي
  alreadyUsed, // الكود مربوط بمستخدم تاني
  attemptsLocked, // محاولات غلط كتير — مقفول 15 دقيقة
  failed, // فشل غير متوقع (شبكة/سحابة)
}

class ChatStore extends ChangeNotifier with WidgetsBindingObserver {
  /// للاختبارات بس: لو true، load() بيزرع البيانات التجريبية
  /// (المستخدمين والمحادثات الوهمية) بدل الحالة الحقيقية.
  /// التطبيق الحقيقي بيشتغل دايماً بـ false.
  final bool demoSeed;
  ChatStore({this.demoSeed = false});
/// لسه بيحمّل البيانات من التخزين؟ الواجهة بتستنى دي
/// قبل ما تعرض الشاشات — true لحد ما load() تخلص.
  bool isLoading = true;

  /// آخر نسخة متزامنة مع السحابة (الأساس للـ diff والـ merge) —
  /// من غير المفاتيح المحلية. null = لسه ما اتزامناش.
  Map<String, dynamic>? _lastCloudJson;

  /// مؤقّت debounce لرفع الفرق للسحابة بعد الحفظ.
  Timer? _cloudPushTimer;

  /// المستخدم الحالي اللي فاتح التطبيق — مفيش مستخدم افتراضي:
  /// لازم كل واحد يدخل بحسابه هو من شاشة الدخول، والقيمة الفاضية
  /// معناها مفيش جلسة (التطبيق بيفتح على شاشة الدخول).
  /// فيه مبدّل مستخدم في الرئيسية للتجربة: لو اخترت مستخدم محظور
  /// هتشوف شاشة "تم حظرك" زي ما هيحصل على جهاز حقيقي.
  String currentUserId = '';

/// القوائم الأساسية للحالة كلها — دي اللي بتتحفظ في
/// SharedPreferences وبتتعبى من load() عند التشغيل:
/// المستخدمين والمحادثات والتذاكر والإشعارات.
  List<ChatUser> users = [];

  /// بروفايلات مفقودة من السحابة (1.5.3+46): سطور محلية مشتقة
  /// (من سجلات الوصول وعضويات المحادثات) بتظهر في لوحة التحكم
  /// بس — مش في `users` عشان الـ push مبيحاولش ينشئ مستندات
  /// لحد تاني (القواعد بتسمح بالإنشاء الذاتي بس).
  List<ChatUser> missingProfileUsers = [];

  /// آخر خريطة سجلات وصول اتقرت (لإعادة بناء المفقودين).
  Map<String, Map<String, dynamic>> _lastAccessById = {};

  /// قايمة لوحة التحكم: المستخدمين الحقيقيين + المفقودين.
  List<ChatUser> get panelUsers => [...users, ...missingProfileUsers];

  List<Conversation> conversations = [];
  List<GroupDirectoryEntry> groupDirectory = []; // دليل الجروبات العامة (v1.4.7)
  List<SupportTicket> tickets = [];
  List<AppNotification> notifications = [];
  int _notificationSeq = 0; // عدّاد يخلي معرّف كل إشعار فريد
/// سجل الحظر الكامل (المؤقت والدائم) — بيتفحص عند الدخول
/// وعند الإرسال؛ الحظر المؤقت بيتفك لوحده لما مدته تعدّي.
  List<BanRecord> banRecords = [];
  List<PairBlock> pairBlocks = []; // حظر محادثة بين اتنين محددين
  // محظورين من الشات العالمي بس (يقدروا يستخدموا باقي التطبيق عادي).
  List<String> globalBannedIds = [];
  // طلبات المراسلة: لازم قبول الطرف التاني قبل ما يتفتح شات خاص.
  List<ChatRequest> chatRequests = [];
  // سجل تغييرات الأسماء (القديم/الجديد/التاريخ) — للأدمن.
  List<NameChangeRecord> nameChangeHistory = [];

  /// تغيير اسمي من إعدادات البروفايل: بيتسجل في سجل تغييرات الاسم
  /// (القديم والجديد والتاريخ) وبيسمع فوراً في كل مكان — البروفايل
  /// والشات العالمي والمحادثات — لأن العرض بيجيب الاسم الحي من
  /// الحساب. الرسائل الجديدة بتاخد الاسم الجديد (لقطة senderName)،
  /// والرسائل القديمة بتفضل بالاسم اللي اتبعتت بيه.
  /// بيرجع رسالة خطأ أو null لو نجح.
  Future<String?> changeMyName(String newName) async {
    final clean = newName.trim();
    if (clean.isEmpty) return 'اكتب اسم';
    if (clean.length < 2) return 'الاسم قصير أوي';
    if (clean == me.name) return null;
    final old = me.name;
    me.name = clean;
    nameChangeHistory.insert(
      0,
      NameChangeRecord(
        id: 'nc_${DateTime.now().millisecondsSinceEpoch}',
        userId: currentUserId,
        userName: clean,
        oldName: old,
        newName: clean,
        changedAt: DateTime.now(),
      ),
    );
    await _saveAndNotify();
    return null;
  }

  /// سجل تغييرات اسم مستخدم معين (لصفحة المستخدم عند الأدمن).
  List<NameChangeRecord> nameHistoryOf(String userId) =>
      nameChangeHistory.where((r) => r.userId == userId).toList();

  /// عنوان المحادثة للعرض: الشات العالمي بعنوانه، والمحادثة الفردية
  /// باسم الطرف التاني الحي (من حسابه — فتغيير الاسم يسمع فوراً)،
  /// والمجموعة بعنوانها المحفوظ.
  String displayTitle(Conversation conv) {
    if (conv.isGlobal) return 'الشات العالمي 🌍';
    if (!conv.isGroup) {
      final otherId = conv.memberIds.firstWhere(
        (id) => id != currentUserId,
        orElse: () => '',
      );
      if (otherId.isNotEmpty) return userName(otherId);
    }
    return conv.title;
  }

  /// هل المستخدم الحالي أدمن (رئيسي أو معيّن)؟ — الأدمن بيشوف
  /// الرسائل المجهولة بهوية صاحبها الحقيقية + علامة "مجهول".
  bool get isAdminViewer =>
      me.role == UserRole.superAdmin || me.role == UserRole.admin;

  // ================= الإغلاق الكامل (Lockdown) =================

  /// حالة الإغلاق (من مستند lockdown/state) — null = لسه ما اتقريتش.
  LockdownState? lockdownState;

  /// هل حالة الإغلاق اتعرفت؟ (قبل أول قراءة منعتبرش الموقع مقفول
  /// عشان الواجهة متطردش المستخدم قبل ما تعرف).
  bool lockdownStateKnown = false;

  /// منحتي للدخول أثناء الإغلاق (null = مفيش منحة).
  LockdownAccess? myLockdownAccess;

  /// الكود المربوط بمنحتي (عشان نعرف اتلغى/انتهى فوراً).
  LockdownCode? myLockdownCode;

  StreamSubscription? _lockdownStateSub;
  StreamSubscription? _lockdownAccessSub;
  StreamSubscription? _lockdownCodeSub;
  String _lockdownListenedUserId = '';

  /// هل دوري معفي من الإغلاق؟ (المالك/الأدمن/المودريتور — بالدور).
  bool get isLockdownExempt {
    if (users.isEmpty || currentUserId.isEmpty) return false;
    final r = me.role;
    return r == UserRole.superAdmin ||
        r == UserRole.admin ||
        r == UserRole.moderator;
  }

  /// هل أنا مطرود من الموقع دلوقتي؟ (الإغلاق شغال + مش معفي +
  /// مفيش منحة صالحة). قبل ما حالة الإغلاق تتعرف → false.
  bool get isLockedOut {
    if (currentUserId.isEmpty) return false;
    if (!lockdownStateKnown) return false;
    if (lockdownState?.enabled != true) return false;
    if (isLockdownExempt) return false;
    final acc = myLockdownAccess;
    if (acc == null || acc.isExpired) return true;
    return false;
  }

  /// تاريخ انتهاء منحتي (null = دائم أو مفيش منحة).
  DateTime? get lockdownGrantExpiresAt => myLockdownAccess?.expiresAt;

  /// هل المستخدم ده محظور من الشات العالمي؟
  bool isGlobalBanned(String userId) => globalBannedIds.contains(userId);
  List<AdminNotice> notices = []; // تنبيهات بارزة من الأدمن
  List<AdminBroadcast> broadcasts = []; // بث/إعلانات الأدمن
  List<Report> reports = []; // طابور البلاغات
  List<FeatureRequest> featureRequests = []; // طلبات تفعيل المزايا
  List<ActivityLogEntry> activityLog = []; // سجل نشاط الأدمن والمشرفين
  List<ScheduledMessage> scheduledMessages = []; // رسائل مجدولة
  List<InviteCode> inviteCodes = []; // أكواد الدعوة
  List<Poll> polls = []; // الاستطلاعات داخل المحادثات
  List<BadgeDef> badgeDefs = []; // تعريفات الشارات (الاسم/اللون/الشروط/المزايا)
  List<ForcedMessage> forcedMessages = []; // رسائل الأدمن الإجبارية
  // معرّفات الرسايل الإجبارية اللي المستخدم أكّد قراءتها على الجهاز
  // ده — محلي بس (مش بيتزامن) عشان التأكيد ميرجعش يضيع لو الدفع
  // للسحابة اتأخر أو فشل قبل ما التبويب يتقفل.
  Set<String> readForcedMessageIds = {};
  List<StatusPost> statuses = []; // الحالات (بتختفي بعد 24 ساعة)

  // ================= النقاط والمكافآت =================
  List<Reward> rewards = []; // مكافآت يعرّفها الأدمن ويبدّلها المستخدم بنقاطه
  List<PointsEntry> pointsLog = []; // سجل النقاط (كسب/صرف/تعديل أدمن)
  int pointsPerMessage = 1; // نقاط كل رسالة يبعتها المستخدم
  int pointsDailyLogin = 5; // مكافأة الدخول اليومي (مرة في اليوم)
  int pointsPerGroup = 10; // نقاط إنشاء مجموعة جديدة
  int pointsPerBadge = 20; // نقاط الحصول على شارة جديدة
  int pointsMessageDailyCap = 50; // أقصى نقاط رسايل في اليوم (ضد التفريخ)

  // ================= تخصيص الشكل للمستخدم العادي (بيتحفظ) =================
  int?
      userThemeColorValue; // لون التطبيق اللي اختاره المستخدم (null = لون الأدمن)
  bool bubbleRounded = true; // شكل الفقاعات: مستديرة أو مربعة

  /// مصفوفة صلاحيات الأدوار (الأدمن المعيّن والمشرف) — الأدمن الرئيسي
  /// يعدّلها من لوحة التحكم. الأدمن الرئيسي نفسه مش في المصفوفة:
  /// عنده كل الصلاحيات دايماً ومحدش يقدر يعدّل عليه.
  Map<String, Map<String, bool>> rolePermissions = Permissions.defaults();
  List<String> blockedWords = ['كلمة-سيئة'];

  // ================= الدخول بكود دعوة =================
  bool hasJoined = true; // الجهاز ده دخل قبل كده (تخطّي بوابة الدعوة)
  // الافتراضي: التسجيل مفتوح من غير كود — الأدمن يقدر يشترط كود
  // دعوة من اللوحة. لازم يفضل false هنا: لو تحميل السحابة وصل
  // ناقص (مستند الإعدادات لسه ما اتكتبش) والافتراضي true،
  // التسجيل بيتقفل تماماً قدام أي مستخدم جديد.
  bool inviteRequired = false;

  // ================= إعدادات حسابي (المستخدم العادي) =================
  bool darkMode = false; // الوضع الليلي
  bool notificationsEnabled = true; // الإشعارات داخل التطبيق
  bool notificationPermissionAsked = false; // اتسأل عن إذن إشعارات المتصفح؟
  bool browserNotificationsEnabled = false; // إشعارات المتصفح (خارج التطبيق)
  bool adminNotificationsOff = false; // الأدمن قافل الإشعارات عن الكل
  // باسوردات المستخدمين اللي دخلوا من الجهاز ده بس (عشان الدخول
  // الأوفلاين) — محلية فقط، مش بتتزامن للسحابة أبداً ولا بتتحط
  // في النسخة الاحتياطية. باسورد أي مستخدم تاني مش موجود هنا.
  Map<String, String> localPasswords = {};

  // ================= تخصيص التطبيق من الأدمن (من غير تعديل كود) =================
  String appName = 'شات';
  String welcomeMessage = 'أهلاً بيك في شات 👋 ابعت رسالة وابدأ المحادثة!';
  int primaryColorValue = 0xFF00796B; // لون التطبيق الأساسي
  String? appLogoBase64; // لوجو التطبيق (data URL لصورة مصغّرة بحد أقصى 256px) — من رفع الأدمن

  // ================= وضع الصيانة =================
  bool maintenanceMode = false;
/// الرسالة اللي بتظهر في شاشة الصيانة لما وضع الصيانة شغال.
  String maintenanceMessage =
      'التطبيق تحت الصيانة حالياً — هنرجع قريب إن شاء الله.';
  // الوقت المتوقع لرجوع التطبيق (لو الأدمن حدده) — بيظهر في شاشة الصيانة.
  DateTime? maintenanceReturnAt;
  // صيانة مجدولة: بداية ونهاية — المؤقت الدوري يفعّلها ويلغيها تلقائياً.
  DateTime? scheduledMaintenanceStart;
  DateTime? scheduledMaintenanceEnd;

  // ================= حظر الجهاز الشامل (النوع التالت من الحظر) =================
  // في النسخة المحلية: معرّف جهاز محلي محفوظ + علامة حظر محفوظة
  // على نفس الجهاز. الحظر ده شامل: التطبيق نفسه ما يتفتحش عند
  // المستخدم أبداً، وما يقدرش يعمل حساب جديد من نفس الجهاز —
  // الحظر مش على الحساب بس، ده على الجهاز.
  // ملاحظة: الحظر الشامل الحقيقي عبر إعادة التثبيت أو جهاز جديد
  // هيحتاج سيرفر بعدين (بصمة جهاز من السيرفر).
  String deviceId = ''; // معرّف الجهاز المحلي (بيتولد مرة واحدة ويتحفظ)
  // قائمة الأجهزة المحظورة: كل قيد بصمة جهاز + المستخدم اللي اتحظر
  // جهازه + السبب + المدة. الأدمن بيختار مستخدم ويحظر جهازه،
  // والجهاز ده ما يقدرش يفتح التطبيق تاني ولا يعمل حساب جديد.
  List<DeviceBan> deviceBans = [];

  /// أول حظر جهاز ساري على الجهاز ده (لو فيه).
  DeviceBan? get activeDeviceBanForThisDevice => deviceBans
      .where((b) => b.deviceId == deviceId && b.isActive)
      .firstOrNull;

  /// هل حظر الجهاز لسه ساري دلوقتي؟ (المؤقت بيفك لوحده لما مدته تعدّي).
  bool get isDeviceCurrentlyBanned => activeDeviceBanForThisDevice != null;

  /// سبب حظر الجهاز ده (بيظهر في شاشة الحظر).
  String? get deviceBanReason => activeDeviceBanForThisDevice?.reason;

  /// نهاية حظر الجهاز ده (null = دائم).
  DateTime? get deviceBanUntil => activeDeviceBanForThisDevice?.bannedUntil;

  /// اسم المستخدم اللي اتحظر جهازه ده (بيظهر في شاشة الحظر).
  String? get deviceBanUserName {
    final name = activeDeviceBanForThisDevice?.userName;
    return (name == null || name.isEmpty) ? null : name;
  }

  /// هل جهاز مستخدم معيّن محظور؟ (من بصمة آخر جهاز دخل منه).
  /// الحظر الشامل النشط على جهاز المستخدم ده — بيتطابق على
  /// معرّف المستخدم المسجّل في سجل الحظر (مش على آخر جهاز
  /// دخل منه بس، لأن المستخدم ممكن يتحظر جهازه من غير ما
  /// يكون دخل أصلاً فتبقى lastDeviceId فاضية).
  DeviceBan? userDeviceBan(ChatUser user) {
    return deviceBans
        .where((b) => b.isActive && b.userId == user.id)
        .firstOrNull;
  }

  // ================= حماية من السبام =================
  int maxMessagesPerMinute = 10; // حد الرسائل في الدقيقة
  bool blockLinks = true; // منع الروابط
  bool blockDuplicates = true; // منع تكرار نفس الرسالة

  /// أوقات إرسال المستخدم الحالي (في الذاكرة بس — لحد الرسائل في الدقيقة).
  final List<DateTime> _mySentTimes = [];

  /// مؤقت فحص الرسائل المجدولة (كل 20 ثانية).
  Timer? _schedulerTimer;

  // نبضة الحضور: كل دقيقتين وإنت فاتح التطبيق بس (مرئي/في
  // المقدمة). بتتوقف لما التطبيق يروح الخلفية أو يتقفل، وبترجع
  // مع الرجوع. الكتابة للنبضة بس (مستند publicProfiles بتاعك —
  // حقل presenceAt)، ومفيش كتابة وإنت في الخلفية. ولو التاب
  // اتقفل من غير ما يوصل تعليم «غير متصل»، النبضة نفسها
  // بتقدّم بعد 5 دقايق فالكل بيشوفك غير متصل بـ «آخر ظهور».
  Timer? _presenceTimer;
  bool _presenceForeground = true;
  bool _presenceTrackingStarted = false;
  DateTime? _lastPresenceBeat;

/// لون التطبيق الأساسي — من إعدادات الأدمن (primaryColorValue).
  Color get primaryColor => Color(primaryColorValue);

  /// لون التطبيق الفعّال: لون المستخدم (لو اختار) وإلا لون الأدمن.
  Color get effectiveThemeColor =>
      Color(userThemeColorValue ?? primaryColorValue);
  /// المفاتيح العامة للمزايا (لو الأدمن قفل ميزة عالمياً بتتقفل على الكل).
  Map<String, bool> globalFeatures = {
    AppConstants.featureImages: true,
    AppConstants.featureGroups: true,
    AppConstants.featureVoice: true,
  };

/// المستخدم الحالي اللي فاتح التطبيق.
/// لو المعرف مش موجود (جلسة قديمة مثلاً) بيرجع أول مستخدم
/// احتياطاً عشان الواجهة متقعش — مش مستخدم حقيقي.
  ChatUser get me =>
      users.firstWhere((u) => u.id == currentUserId, orElse: () => users.first);

/// يجيب مستخدم بمعرّفه — ولو مش موجود بيرجع أول مستخدم
/// احتياطاً (عشان الواجهة متقعش)، مش معناها إنه هو نفس الشخص.
  ChatUser userById(String id) =>
      users.firstWhere((u) => u.id == id, orElse: () => users.first);

/// اسم مستخدم بمعرّفه — اختصار لـ userById(id).name.
  String userName(String id) => userById(id).name;

  /// هل المستخدم الحالي محظور حظر كامل ساري؟ (شاشة "تم حظرك").
  bool get isCurrentUserBanned => isUserBanned(me);

  // ================= التحميل والحفظ =================

/// تحميل كل بيانات التطبيق من SharedPreferences عند التشغيل.
/// لو أول مرة ومفيش بيانات محفوظة، بيزرع بيانات تجريبية
/// (_seedDemo) وبعدها بيفك الحظر المؤقت المنتهي ويفعّل
/// مكافأة الدخول اليومي ويشغّل المؤقت الدوري.
  /// تعبئة كل حقول المخزن من خريطة JSON (نفس شكل _save) — مستخدمة
  /// من التحميل المحلي ومن التحميل السحابي ومن الدمج، فالمصدرين
  /// متطابقين. touch=false بتمنع لمس النشاط والحفظ (لما الدمج
  /// السحابي يعيد التعبئة — الكاش بيتحدث صراحة بعدها).
  Future<void> _loadFromMap(
    Map<String, dynamic> data, {
    bool touch = true,
  }) async {
    // الدليل العام (1.4.9): أي مسجّل يقرا بروفايلات الكل من
    // publicProfiles بس — مستند users الخاص بيتقرا لصاحبه بس
    // (والطاقم يقرا الكل). الكاش المحلي القديم مفيهوش
    // publicProfiles فالدليل بيتاخد من users نفسها.
    final profilesRaw = data['publicProfiles'] as List?;
    final usersRaw = data['users'] as List? ?? [];
    users = (profilesRaw ?? usersRaw)
        .map((e) => ChatUser.fromJson(e as Map<String, dynamic>))
        .toList();
    // الحقول الخاصة من مستند users (قوايم الحظر/النقاط/الإعدادات)
    // بتتركّب فوق البروفايل للي اتقرا مستنده (أنا، أو الكل للطاقم).
    for (final e in usersRaw) {
      final full = ChatUser.fromJson(e as Map<String, dynamic>);
      final i = users.indexWhere((u) => u.id == full.id);
      if (i >= 0) {
        // النبضة العامة (presenceAt) موجودة في البروفايل العام
        // بس — مستند users الخاص مفيهوش الحقل ده، فالاستبدال
        // هنا كان بيمسح النبضة وبيخلي الكل يبان متصل بالعلم
        // القديم (عطل حي 1.5.3+50: المالك وحسابات مقفولة من
        // ساعات باينين «متصل الآن»). بنحافظ على نبضة البروفايل.
        full.presenceAt = users[i].presenceAt;
        users[i] = full;
      } else if (profilesRaw != null) {
        users.add(full);
      }
    }
    // التقسيم الأمني (1.4.8): الدور والصلاحيات والحظر وسؤال الأمان
    // والمزايا بتتاخد من userAccess بس — أي قيمة من دي في مستند
    // users (نسخة قديمة) بتتجاهل. سجل الوصول الغايب (كاش قديم)
    // بيتساب زي ما هو لحد ما توصل نسخة السحابة.
    final accessList = (data['userAccess'] as List? ?? []);
    final accessById = <String, Map<String, dynamic>>{
      for (final a in accessList)
        if (a is Map<String, dynamic>) (a['id'] as String? ?? ''): a,
    };
    for (final u in users) {
      final access = accessById[u.id];
      if (access != null) u.applyAccessJson(access);
    }
    conversations = (data['conversations'] as List)
        .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
        .toList();
    _lastAccessById = accessById;
    groupDirectory = (data['groupDirectory'] as List? ?? [])
        .map((e) => GroupDirectoryEntry.fromJson(e as Map<String, dynamic>))
        .toList();

    tickets = (data['tickets'] as List)
        .map((e) => SupportTicket.fromJson(e as Map<String, dynamic>))
        .toList();
    notifications = (data['notifications'] as List)
        .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
        .toList();
    banRecords = (data['banRecords'] as List? ?? [])
        .map((e) => BanRecord.fromJson(e as Map<String, dynamic>))
        .toList();
    pairBlocks = (data['pairBlocks'] as List? ?? [])
        .map((e) => PairBlock.fromJson(e as Map<String, dynamic>))
        .toList();
    globalBannedIds =
        (data['globalBannedIds'] as List? ?? []).cast<String>();
    chatRequests = (data['chatRequests'] as List? ?? [])
        .map((e) => ChatRequest.fromJson(e as Map<String, dynamic>))
        .toList();
    nameChangeHistory = (data['nameChangeHistory'] as List? ?? [])
        .map((e) => NameChangeRecord.fromJson(e as Map<String, dynamic>))
        .toList();
    notices = (data['notices'] as List? ?? [])
        .map((e) => AdminNotice.fromJson(e as Map<String, dynamic>))
        .toList();
    broadcasts = (data['broadcasts'] as List? ?? [])
        .map((e) => AdminBroadcast.fromJson(e as Map<String, dynamic>))
        .toList();
    reports = (data['reports'] as List? ?? [])
        .map((e) => Report.fromJson(e as Map<String, dynamic>))
        .toList();
    featureRequests = (data['featureRequests'] as List? ?? [])
        .map((e) => FeatureRequest.fromJson(e as Map<String, dynamic>))
        .toList();
    activityLog = (data['activityLog'] as List? ?? [])
        .map((e) => ActivityLogEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    scheduledMessages = (data['scheduledMessages'] as List? ?? [])
        .map((e) => ScheduledMessage.fromJson(e as Map<String, dynamic>))
        .toList();
    inviteCodes = (data['inviteCodes'] as List? ?? [])
        .map((e) => InviteCode.fromJson(e as Map<String, dynamic>))
        .toList();
    polls = (data['polls'] as List? ?? [])
        .map((e) => Poll.fromJson(e as Map<String, dynamic>))
        .toList();
    badgeDefs = (data['badgeDefs'] as List? ?? [])
        .map((e) => BadgeDef.fromJson(e as Map<String, dynamic>))
        .toList();
    forcedMessages = (data['forcedMessages'] as List? ?? [])
        .map((e) => ForcedMessage.fromJson(e as Map<String, dynamic>))
        .toList();
    statuses = (data['statuses'] as List? ?? [])
        .map((e) => StatusPost.fromJson(e as Map<String, dynamic>))
        .toList();
    rewards = (data['rewards'] as List? ?? [])
        .map((e) => Reward.fromJson(e as Map<String, dynamic>))
        .toList();
    pointsLog = (data['pointsLog'] as List? ?? [])
        .map((e) => PointsEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    pointsPerMessage = data['pointsPerMessage'] as int? ?? 1;
    pointsDailyLogin = data['pointsDailyLogin'] as int? ?? 5;
    pointsPerGroup = data['pointsPerGroup'] as int? ?? 10;
    pointsPerBadge = data['pointsPerBadge'] as int? ?? 20;
    pointsMessageDailyCap = data['pointsMessageDailyCap'] as int? ?? 50;
    userThemeColorValue = data['userThemeColorValue'] as int?;
    bubbleRounded = data['bubbleRounded'] as bool? ?? true;
    rolePermissions =
        (data['rolePermissions'] as Map<String, dynamic>? ?? {})
            .map((role, perms) => MapEntry(
                  role,
                  (perms as Map<String, dynamic>)
                      .map((k, v) => MapEntry(k, v as bool)),
                ));
    if (rolePermissions.isEmpty) {
      rolePermissions = Permissions.defaults();
    }
    // دمج أي صلاحيات جديدة من الافتراضي (نسخ محفوظة قديمة
    // ممكن تكون ناقصة صلاحية اتضافت بعدين) — من غير ما
    // نغيّر قيمة متعمدة (putIfAbsent بس للناقص).
    final freshPerms = Permissions.defaults();
    for (final role in freshPerms.keys) {
      rolePermissions.putIfAbsent(role, () => {});
      for (final entry in freshPerms[role]!.entries) {
        rolePermissions[role]!.putIfAbsent(entry.key, () => entry.value);
      }
    }
    hasJoined = data['hasJoined'] as bool? ?? true;
    // الافتراضي false لنفس السبب: تحميل ناقص مايقفلش التسجيل.
    inviteRequired = data['inviteRequired'] as bool? ?? false;
    darkMode = data['darkMode'] as bool? ?? false;
    notificationsEnabled = data['notificationsEnabled'] as bool? ?? true;
    notificationPermissionAsked =
        data['notificationPermissionAsked'] as bool? ?? false;
    browserNotificationsEnabled =
        data['browserNotificationsEnabled'] as bool? ?? false;
    adminNotificationsOff = data['adminNotificationsOff'] as bool? ?? false;
    localPasswords =
        (data['localPasswords'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, v.toString()));
    readForcedMessageIds = {
      ...(data['readForcedMessageIds'] as List? ?? []).map((e) => e.toString())
    };
    // رجّع باسوردات الجهاز ده لكل مستخدم (الدخول الأوفلاين) —
    // الباسوردات مش بتتحفظ في قايمة المستخدمين نفسها أبداً.
    for (final u in users) {
      u.password = localPasswords[u.id] ?? '';
    }
    appName = data['appName'] as String? ?? 'شات';
    welcomeMessage = data['welcomeMessage'] as String? ??
        'أهلاً بيك في شات 👋 ابعت رسالة وابدأ المحادثة!';
    primaryColorValue = data['primaryColorValue'] as int? ?? 0xFF00796B;
    appLogoBase64 = data['appLogoBase64'] as String?;
    maintenanceMode = data['maintenanceMode'] as bool? ?? false;
    maintenanceMessage = data['maintenanceMessage'] as String? ??
        'التطبيق تحت الصيانة حالياً — هنرجع قريب إن شاء الله.';
    maintenanceReturnAt = data['maintenanceReturnAt'] == null
        ? null
        : DateTime.parse(data['maintenanceReturnAt'] as String);
    scheduledMaintenanceStart = data['scheduledMaintenanceStart'] == null
        ? null
        : DateTime.parse(data['scheduledMaintenanceStart'] as String);
    scheduledMaintenanceEnd = data['scheduledMaintenanceEnd'] == null
        ? null
        : DateTime.parse(data['scheduledMaintenanceEnd'] as String);
    deviceId = data['deviceId'] as String? ?? '';
    if (deviceId.isEmpty) {
      // أول مرة: توليد معرّف جهاز محلي ويتحفظ (للحظر الشامل).
      deviceId = 'dev_${DateTime.now().millisecondsSinceEpoch}';
    }
    deviceBans = (data['deviceBans'] as List? ?? [])
        .map((e) => DeviceBan.fromJson(e as Map<String, dynamic>))
        .toList();
    // ترحيل من النظام القديم (علامة واحدة): لو كان الجهاز محظور
    // بالنظام القديم، حوّله لقيد في قائمة الأجهزة المحظورة.
    if (data['deviceBanned'] == true && deviceBans.isEmpty) {
      final oldUntil = data['deviceBanUntil'] == null
          ? null
          : DateTime.parse(data['deviceBanUntil'] as String);
      deviceBans.add(DeviceBan(
        id: 'db_legacy',
        deviceId: deviceId,
        reason: data['deviceBanReason'] as String? ??
            'حظر جهاز من إدارة التطبيق',
        bannedUntil: oldUntil,
      ));
    }
    maxMessagesPerMinute = data['maxMessagesPerMinute'] as int? ?? 10;
    blockLinks = data['blockLinks'] as bool? ?? true;
    blockDuplicates = data['blockDuplicates'] as bool? ?? true;
    blockedWords = (data['blockedWords'] as List? ?? []).cast<String>();
    globalFeatures =
        (data['globalFeatures'] as Map<String, dynamic>? ?? {}).map(
      (k, v) => MapEntry(k, v as bool),
    );
    currentUserId = data['currentUserId'] as String? ?? '';
    sessionUserId = data['sessionUserId'] as String?;
    lastLoginAt = data['lastLoginAt'] == null
        ? null
        : DateTime.parse(data['lastLoginAt'] as String);
    oneTimeAdminCodes = (data['adminCodes'] as List? ?? []).map((e) {
      if (e is Map) {
        return e['code'] as String? ?? e['id'] as String? ?? '';
      }
      return e.toString();
    }).where((c) => c.isNotEmpty).toList();
    if (oneTimeAdminCodes.isEmpty) {
      // ترحيل من التخزين القديم (settings/admin).
      oneTimeAdminCodes =
          (data['oneTimeAdminCodes'] as List? ?? []).cast<String>();
    }
    accessGrants = (data['accessGrants'] as List? ?? [])
        .map((e) => AdminAccessGrant.fromJson(e as Map<String, dynamic>))
        .toList();
    activeGrantId = data['activeGrantId'] as String?;
    rememberMe = data['rememberMe'] as bool? ?? true;
    // الجلسة المحفوظة: لو "تذكرني" مفعّلة وفيه جلسة، نرجّع المستخدم ليها.
    if (rememberMe &&
        sessionUserId != null &&
        users.any((u) => u.id == sessionUserId)) {
      currentUserId = sessionUserId!;
    }
    // فتح التطبيق = نشاط: المستخدم اللي داخل يبان "متصل الآن"
    // وآخر ظهوره بيتحدث لدلوقتي.
    if (touch && hasSession) {
      _touchActivity();
      await _save();
    }
    // إعادة بناء البروفايلات المفقودة هنا في الآخر (1.5.3+47) —
    // لازم تتنادى بعد تحميل المحادثات النهائية (مش قبلها)، عشان
    // المرشحين اللي من العضوية بس (من غير سجل وصول) يتبنوا من
    // محادثات محدّثة مش من كاش قديم/فاضي.
    _rebuildMissingProfiles();
  }


  /// تحميل كل بيانات التطبيق عند التشغيل — السحابة أولاً (Firestore)
  /// لو متاحة، وبعدين الكاش المحلي، ولو أول مرة خالص بيانات تجريبية
  /// بتترفع للسحابة فوراً. بعد التحميل: بصمة جهاز حقيقية، واستماع
  /// لحظي للتغييرات من الأجهزة التانية، وبعدين فك الحظر المنتهي
  /// ومكافأة الدخول اليومي والمؤقت الدوري.
  /// حالة التشغيل (v1.4.7): لو تهيئة Firebase أو تحميل البيانات
  /// علّق (نت بطيء/مقطوع)، التطبيق بيفتح من الكاش وبيعرض رسالة
  /// وزرار إعادة محاولة — بدل الشاشة البيضاء.
  String? bootError;
  bool bootSlow = false;

  /// تشغيل التطبيق (v1.4.7): لازم يتنادى من main() من غير await —
  /// الواجهة بتترسم أولاً (شاشة تحميل)، والتهيئة والتحميل بيحصلوا
  /// في الخلفية بمهلة محددة. لو حاجة علّقت، bootError بتتملي
  /// وشاشة التحميل بتعرض رسالة وزرار إعادة محاولة، وload() اللي
  /// لسه شغال في الخلفية هيحدّث الحالة لما يخلص.
  Future<void> boot() async {
    bootError = null;
    bootSlow = false;
    isLoading = true;
    notifyListeners();
    // التهيئة بمهلة 30 ثانية ومحاولة تانية (أول تشغيل بارد
    // من شبكة بطيئة ممكن يعدّي الـ 15 ثانية القديمة).
    var initOk = false;
    for (var attempt = 0; attempt < 2 && !initOk; attempt++) {
      try {
        await FirebaseBackend.init().timeout(const Duration(seconds: 30));
        initOk = true;
      } on TimeoutException catch (_) {
        if (attempt == 1) {
          bootError = 'تعذّر الاتصال بالسيرفر (انتهت المهلة)';
        }
      } catch (e) {
        bootError = 'تعذّر الاتصال بالسيرفر: $e';
        break;
      }
    }
    try {
      await load().timeout(const Duration(seconds: 60));
    } on TimeoutException catch (_) {
      // التحميل لسه شغال في الخلفية وهيحدّث الحالة لما يخلص؛
      // بنسيب شاشة التحميل تعرض رسالة الخطأ وزرار المحاولة.
      bootSlow = true;
      bootError ??= 'تحميل البيانات بطيء — جرّب تاني أو كمّل من النسخة المحفوظة.';
      notifyListeners();
      return;
    }
    // load() خلص (من السحابة أو الكاش) — التطبيق شغال؛ أي خطأ
    // بوت مؤقت (مهلة) بيتمسح عشان البانر ميفضلش يظهر بعد ما
    // كل حاجة اشتغلت.
    bootError = null;
    bootSlow = false;
    if (isLoading) {
      isLoading = false;
      notifyListeners();
    }
  }

  /// المتابعة من غير اتصال — من زرار شاشة التحميل لما التهيئة
  /// تفشل: بيفتح التطبيق من الكاش/البيانات الأولية.
  void continueOffline() {
    isLoading = false;
    notifyListeners();
  }

  Future<void> load() async {
    // الكاش المحلي بيتقري الأول عشان مفاتيحه المحلية (الجلسة
    // والتفضيلات) تتحفظ وتتركّب فوق نسخة السحابة بعدين.
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(AppConstants.storageKey);
    Map<String, dynamic>? localCache;
    if (raw != null) {
      try {
        localCache = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {
        localCache = null;
      }
    }
    Map<String, dynamic>? cloudData;
    var skipCloudPush = false;
    Map<String, dynamic>? preLoginData;
    if (CloudSync.enabled) {
      // الجلسة المحفوظة (من الكاش) بتحدد هوية القارئ: التحميل
      // السحابي الكامل بيحصل للمستخدم الحالي بس، وبحساب دوره
      // المحفوظ (الطاقم يقرا الكل). من غير جلسة مفيش تحميل
      // سحابي كامل أصلاً (خصوصية) — الإعدادات العامة بس.
      final cachedUserId =
          (localCache?['currentUserId'] as String?) ?? '';
      var cachedIsStaff = false;
      var cachedIsAdmin = false;
      if (cachedUserId.isNotEmpty) {
        final cachedUsers = (localCache?['users'] as List?) ?? [];
        for (final u in cachedUsers) {
          final m = u as Map<String, dynamic>;
          if (m['id'] == cachedUserId) {
            cachedIsStaff =
                (m['role'] as String?) != null &&
                    (m['role'] as String) != 'user';
            cachedIsAdmin = (m['role'] as String?) == 'superAdmin' ||
                (m['role'] as String?) == 'admin';
            break;
          }
        }
        cloudData = await CloudSync.loadSnapshot(
          userId: cachedUserId,
          isStaff: cachedIsStaff,
          isAdmin: cachedIsAdmin,
        );
      } else {
        preLoginData = await CloudSync.loadPublicPreLogin();
      }
    }
    if (cloudData != null) {
      try {
        // الأساس للـ diff والـ merge لازم يتسجّل قبل التعبئة،
        // لأن التعبئة نفسها ممكن تحفظ (لمس النشاط).
        _lastCloudJson = _stripLocalKeys(cloudData);
        final loadMap = _withLocalKeys(cloudData, localCache);
        // لحد ما ترحيل البروفايلات يخلص (الكونسول): لو السحابة
        // لسه مفيهاش بروفايلات، الدليل بيتاخد من الكاش المحلي
        // عشان الشاشات متفضّاش — والأساس (_lastCloudJson) بيفضل
        // على حقيقته عشان الرفع ينشئ بروفايلي أنا.
        if ((loadMap['publicProfiles'] as List?)?.isEmpty ?? true) {
          final cachedUsers = localCache?['users'] as List?;
          if (cachedUsers != null && cachedUsers.isNotEmpty) {
            loadMap['publicProfiles'] = cachedUsers;
          }
        }
        await _loadFromMap(loadMap);
        // حدّث الكاش المحلي بالنسخة السحابية (للأوفلاين).
        await _saveLocal();
      } catch (_) {
        // نسخة سحابية بايظة: كمّل محلي من غير ما ترفع فوقها.
        cloudData = null;
        skipCloudPush = true;
      }
    }
    if (cloudData == null) {
      if (localCache == null) {
        if (demoSeed) {
          _seedDemo();
        } else {
          _seedInitial();
        }
      } else {
        try {
          await _loadFromMap(localCache);
        } catch (_) {
          // لو البيانات المحفوظة باظت، نرجع للحالة الأولية.
          if (demoSeed) {
            _seedDemo();
          } else {
            _seedInitial();
          }
        }
      }
      // بيانات عامة اتقريت من السحابة من غير جلسة (المستخدمون
      // عشان الدخول يلاقي الاسم + أكواد الدعوة + الإعدادات) —
      // بتتطبق على الحالة المحلية.
      if (preLoginData != null) {
        // بيانات ما قبل الدخول مش لازم توقّف التشغيل أبداً —
        // رمية هنا كانت بتمنع runApp خالص (شاشة بيضاء).
        try {
          _applyPreLoginData(preLoginData);
        } catch (_) {}
        // الأساس للـ diff: البيانات العامة اللي اتقريت قبل
        // الدخول بقت معروفة للجهاز — من غيرها الـ push بعد
        // التسجيل هيحاول ينشئ كل المستخدمين من الأول، والـ set
        // على مستند موجود (زي محمود) هيترفض كـ update ويبوّظ
        // الباتش كله (فالمستخدم الجديد ميوصلش للسحابة أبداً).
        _lastCloudJson = {
          ...?_lastCloudJson,
          ..._stripLocalKeys(preLoginData),
        };
      }
      // ارفع الحالة المحلية للسحابة (أول مزامنة / بذرة) — بس لما
      // يكون فيه مستخدم حقيقي (مش مجهول): البذرة المجهولة
      // بتتكتب من غير أدوار فبتترفض مجموعات الطاقم، والنسخة
      // الناقصة دي بتمنع دخول الأجهزة التانية (مفيش باسوردات).
      // الرفع بيتأجل لأول دخول حقيقي (الـ save اللي بعده بيرفعه كاملاً).
      final currentUser = FirebaseBackend.currentUserOrNull;
      final isRealUser =
          currentUser != null && !currentUser.isAnonymous;
      if (CloudSync.enabled && !skipCloudPush && isRealUser) {
        await _pushToCloud();
      }
    }
    // بصمة جهاز حقيقية (بدل المولّدة محلياً) لما السحابة شغالة،
    // مع استماع لحظي للتغييرات من الأجهزة التانية.
    if (CloudSync.enabled) {
      deviceId = await FirebaseBackend.deviceFingerprint();
      _applyConversationVisibility();
      _restartListeners();
      // حالة الإغلاق قبل أول رسمة للرئيسية — عشان المستخدم
      // المقفول ميشوفش الرئيسية لحظة قبل الطرد.
      await _fetchLockdownStateOnce();
    }

    _expireBans(); // فك الحظر المؤقت اللي مدته خلصت
    // ترحيل باسوردات الجروبات القديمة (نص صريح) لـ hash.
    await _migrateGroupPasswordHashes();
    // مسح إشعارات حسابي الاختبار القديمة (testuser18/19).
    await purgeStaleTestNotifications();
    _expireDeviceBan(); // فك حظر الجهاز المؤقت اللي مدته خلصت
    _purgeExpiredMessages(DateTime.now()); // مسح الرسائل المؤقتة المنتهية
    checkAndAwardBadges(); // منح الشارات المستحقة حسب الشروط
    _revokeWrongVeteranBadges(); // سحب شارة «قديم العضوية» الممنوحة بالغلط
    _stripDemoState(); // شيل أي بيانات تجريبية من كاش قديم
    // التحميل خلص (من السحابة أو الكاش): أي خطأ بوت مؤقت بيتمسح.
    bootError = null;
    bootSlow = false;
    isLoading = false;
    notifyListeners();
  }

/// زرع بيانات تجريبية (مستخدمين ومحادثات وتذاكر وإشعارات
/// وحظر) لأول تشغيل — من غيرها التطبيق هيفتح فاضي.
  void _seedDemo() {
    // معرّف الجهاز المحلي (بيتولد مرة واحدة ويتحفظ — للحظر الشامل).
    if (deviceId.isEmpty) {
      deviceId = 'dev_${DateTime.now().millisecondsSinceEpoch}';
    }
    users = demoUsers();
    conversations = demoConversations();
    tickets = demoTickets();
    notifications = demoNotifications();
    banRecords = demoBanRecords();
    pairBlocks = [];
    globalBannedIds = [];
    chatRequests = [];
    nameChangeHistory = [];
    oneTimeAdminCodes = [];
    accessGrants = [];
    activeGrantId = null;
    notices = [];
    broadcasts = demoBroadcasts();
    reports = [];
    featureRequests = [];
    activityLog = [
      ActivityLogEntry(
        id: 'log0',
        actorId: AppConstants.meId,
        actorName: 'محمود (أنت)',
        action: 'إنشاء التطبيق',
        details: 'تم إنشاء نسخة تجريبية محلية من تطبيق شات',
        time: DateTime.now(),
      ),
    ];
    scheduledMessages = [];
    inviteCodes = [
      InviteCode(
        id: 'inv0',
        code: 'CHAT-2026',
        createdBy: 'محمود (أنت)',
        createdAt: DateTime.now(),
        isActive: true,
        maxUses: 10, // لمجموعة — حتى 10 استخدامات
        // الكود ده بيدّي مميزات للي يدخل بيه + شارة برونزية مبدئية.
        features: {
          AppConstants.featureImages: true,
          AppConstants.featureVoice: true,
          AppConstants.featureGroups: true,
          AppConstants.featureStatuses: true,
        },
        badgeId: 'b_bronze',
      ),
    ];
    polls = [];
    badgeDefs = demoBadgeDefs();
    forcedMessages = [];
    deviceBans = [];
    rewards = demoRewards();
    pointsLog = [];
    pointsPerMessage = 1;
    pointsDailyLogin = 5;
    pointsPerGroup = 10;
    pointsPerBadge = 20;
    pointsMessageDailyCap = 50;
    statuses = [
      StatusPost(
        id: 'st0',
        userId: 'sara',
        userName: 'سارة علي',
        text: 'يوم جميل ☀️ أهلاً بيكم في شات!',
        colorValue: 0xFF7E57C2,
        createdAt: DateTime.now().subtract(const Duration(hours: 3)),
      ),
      StatusPost(
        id: 'st1',
        userId: 'ahmed',
        userName: 'أحمد محمد',
        text: 'القهوة النهاردة على حسابي ☕😄',
        colorValue: 0xFF1565C0,
        createdAt: DateTime.now().subtract(const Duration(hours: 1)),
      ),
    ];
    userThemeColorValue = null;
    bubbleRounded = true;
    rolePermissions = Permissions.defaults();
    hasJoined = true;
    inviteRequired = true;
    darkMode = false;
    notificationsEnabled = true;
    adminNotificationsOff = false;
    localPasswords = {for (final u in users) u.id: u.password};
    appName = 'شات';
    welcomeMessage = 'أهلاً بيك في شات 👋 ابعت رسالة وابدأ المحادثة!';
    primaryColorValue = 0xFF00796B;
    appLogoBase64 = null;
    maintenanceMode = false;
    maintenanceMessage = 'التطبيق تحت الصيانة حالياً — هنرجع قريب إن شاء الله.';
    maxMessagesPerMinute = 10;
    blockLinks = true;
    blockDuplicates = true;
    blockedWords = ['كلمة-سيئة'];
    globalFeatures = {
      AppConstants.featureImages: true,
      AppConstants.featureGroups: true,
      AppConstants.featureVoice: true,
    };
    // ⚠️ مفيش جلسة تلقائية: أي حد يفتح التطبيق لأول مرة يلاقي
    // شاشة الدخول ويدخل بحسابه هو — مش بيلاقي نفسه محمود (الأدمن).
    // الجلسة بتتكون بس لما حد يسجّل دخول بنفسه (أو يسجّل حساب جديد).
    currentUserId = '';
    sessionUserId = null;
    rememberMe = true;
  }

  /// البذرة الحقيقية: الحالة الأولية للتطبيق من غير أي بيانات وهمية.
  /// المالك (محمود) بس هو المستخدم الموجود، والشات العالمي فاضي،
  /// وأي حساب تاني بيتعمل من شاشة التسجيل. كتالوج الشارات والمكافآت
  /// وقواعد النقاط والأذونات إعدادات حقيقية فبتتزرع عادي.
  void _seedInitial() {
    if (deviceId.isEmpty) {
      deviceId = 'dev_${DateTime.now().millisecondsSinceEpoch}';
    }
    users = [ownerUser()];
    conversations = [
      Conversation(
        id: 'c_global',
        title: 'الشات العالمي 🌍',
        memberIds: [AppConstants.meId],
        isGroup: true,
        isGlobal: true,
        messages: [],
      ),
    ];
    tickets = [];
    notifications = [];
    banRecords = [];
    pairBlocks = [];
    globalBannedIds = [];
    chatRequests = [];
    nameChangeHistory = [];
    oneTimeAdminCodes = [];
    accessGrants = [];
    activeGrantId = null;
    notices = [];
    broadcasts = [];
    reports = [];
    featureRequests = [];
    activityLog = [
      ActivityLogEntry(
        id: 'log0',
        actorId: AppConstants.meId,
        actorName: 'محمود',
        action: 'إنشاء التطبيق',
        details: 'تم إنشاء التطبيق — أهلاً بيك يا محمود 👋',
        time: DateTime.now(),
      ),
    ];
    scheduledMessages = [];
    inviteCodes = [];
    groupDirectory = [];
    polls = [];
    badgeDefs = demoBadgeDefs();
    forcedMessages = [];
    deviceBans = [];
    rewards = demoRewards();
    pointsLog = [];
    pointsPerMessage = 1;
    pointsDailyLogin = 5;
    pointsPerGroup = 10;
    pointsPerBadge = 20;
    pointsMessageDailyCap = 50;
    statuses = [];
    userThemeColorValue = null;
    bubbleRounded = true;
    rolePermissions = Permissions.defaults();
    hasJoined = true;
    // التسجيل مفتوح لأي حد — الأدمن يقدر يشترط كود دعوة من اللوحة.
    inviteRequired = false;
    darkMode = false;
    notificationsEnabled = true;
    adminNotificationsOff = false;
    localPasswords = {AppConstants.meId: users.first.password};
    appName = 'شات';
    welcomeMessage = 'أهلاً بيك في شات 👋 ابعت رسالة وابدأ المحادثة!';
    primaryColorValue = 0xFF00796B;
    appLogoBase64 = null;
    maintenanceMode = false;
    maintenanceMessage = 'التطبيق تحت الصيانة حالياً — هنرجع قريب إن شاء الله.';
    maxMessagesPerMinute = 10;
    blockLinks = true;
    blockDuplicates = true;
    blockedWords = ['كلمة-سيئة'];
    globalFeatures = {
      AppConstants.featureImages: true,
      AppConstants.featureGroups: true,
      AppConstants.featureVoice: true,
    };
    currentUserId = '';
    sessionUserId = null;
    rememberMe = true;
  }

/// حفظ كل الحالة في SharedPreferences — JSON واحد كبير
/// تحت مفتاح التخزين (chat_app_data_v1).
  /// بناء خريطة JSON الكاملة للحالة (نفس اللي بتتحفظ محلياً).
  Map<String, dynamic> _buildSaveJson() {
    return {
      'users': users.map((u) {
        final m = u.toJson();
        m['password'] = '';
        return m;
      }).toList(),
      'userAccess': users.map((u) => u.toAccessJson()).toList(),
      'publicProfiles': users.map((u) => u.toProfileJson()).toList(),
      'conversations': conversations.map((c) => c.toJson()).toList(),
      'groupDirectory': groupDirectory.map((e) => e.toJson()).toList(),
      'tickets': tickets.map((t) => t.toJson()).toList(),
      'notifications': notifications.map((n) => n.toJson()).toList(),
      'banRecords': banRecords.map((b) => b.toJson()).toList(),
      'pairBlocks': pairBlocks.map((p) => p.toJson()).toList(),
      'globalBannedIds': globalBannedIds,
      'chatRequests': chatRequests.map((r) => r.toJson()).toList(),
      'nameChangeHistory': nameChangeHistory.map((r) => r.toJson()).toList(),
      'notices': notices.map((n) => n.toJson()).toList(),
      'broadcasts': broadcasts.map((b) => b.toJson()).toList(),
      'reports': reports.map((r) => r.toJson()).toList(),
      'featureRequests': featureRequests.map((r) => r.toJson()).toList(),
      'activityLog': activityLog.map((a) => a.toJson()).toList(),
      'scheduledMessages': scheduledMessages.map((s) => s.toJson()).toList(),
      'inviteCodes': inviteCodes.map((c) => c.toJson()).toList(),
      'polls': polls.map((p) => p.toJson()).toList(),
      'badgeDefs': badgeDefs.map((b) => b.toJson()).toList(),
      'forcedMessages': forcedMessages.map((f) => f.toJson()).toList(),
      'statuses': statuses.map((s) => s.toJson()).toList(),
      'rewards': rewards.map((r) => r.toJson()).toList(),
      'pointsLog': pointsLog.map((p) => p.toJson()).toList(),
      'pointsPerMessage': pointsPerMessage,
      'pointsDailyLogin': pointsDailyLogin,
      'pointsPerGroup': pointsPerGroup,
      'pointsPerBadge': pointsPerBadge,
      'pointsMessageDailyCap': pointsMessageDailyCap,
      'userThemeColorValue': userThemeColorValue,
      'bubbleRounded': bubbleRounded,
      'rolePermissions': rolePermissions,
      'hasJoined': hasJoined,
      'inviteRequired': inviteRequired,
      'darkMode': darkMode,
      'notificationsEnabled': notificationsEnabled,
      'notificationPermissionAsked': notificationPermissionAsked,
      'browserNotificationsEnabled': browserNotificationsEnabled,
      'adminNotificationsOff': adminNotificationsOff,
      'localPasswords': localPasswords,
      'readForcedMessageIds': readForcedMessageIds.toList(),
      'appName': appName,
      'welcomeMessage': welcomeMessage,
      'primaryColorValue': primaryColorValue,
      'appLogoBase64': appLogoBase64,
      'maintenanceMode': maintenanceMode,
      'maintenanceMessage': maintenanceMessage,
      'maintenanceReturnAt': maintenanceReturnAt?.toIso8601String(),
      'scheduledMaintenanceStart': scheduledMaintenanceStart?.toIso8601String(),
      'scheduledMaintenanceEnd': scheduledMaintenanceEnd?.toIso8601String(),
      'deviceId': deviceId,
      'deviceBans': deviceBans.map((b) => b.toJson()).toList(),
      'maxMessagesPerMinute': maxMessagesPerMinute,
      'blockLinks': blockLinks,
      'blockDuplicates': blockDuplicates,
      'blockedWords': blockedWords,
      'globalFeatures': globalFeatures,
      'currentUserId': currentUserId,
      'sessionUserId': rememberMe ? sessionUserId : null,
      'lastLoginAt': lastLoginAt?.toIso8601String(),
      'adminCodes': oneTimeAdminCodes.map((c) => {'id': c, 'code': c}).toList(),
      'accessGrants': accessGrants.map((g) => g.toJson()).toList(),
      'activeGrantId': activeGrantId,
      'rememberMe': rememberMe,
    };
  }

  /// حفظ نسخة الكاش المحلي بس (من غير سحابة).
  Future<void> _saveLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      AppConstants.storageKey,
      jsonEncode(_buildSaveJson()),
    );
  }

  /// خريطة الحالة من غير المفاتيح المحلية — دي اللي بتتقارن مع السحابة.
  Map<String, dynamic> _toCloudJson() {
    final data = _buildSaveJson();
    for (final key in CloudSync.localOnlyKeys) {
      data.remove(key);
    }
    // باسوردات المستخدمين عمرها ما تطلع السحابة (عند Firebase Auth)،
    // وحقول الوصول الحساسة (الدور/الصلاحيات/الحظر/سؤال الأمان)
    // بتطلع في userAccess بس — مستند users العام من غيرها.
    final usersJson = (data['users'] as List?) ?? [];
    // مستند users الخاص: الطاقم بيرفع الكل، والمستخدم العادي
    // مستنده هو بس — أي كتابة لمستند حد تاني مرفوضة من القواعد
    // وبتبوّظ الدفعة كلها.
    final scopedUsers = CloudSync.writerIsStaff
        ? usersJson
        : usersJson.where((u) {
            final m = u as Map<String, dynamic>;
            return (m['id'] as String?) == currentUserId;
          }).toList();
    data['users'] = scopedUsers.map((u) {
      final m = Map<String, dynamic>.from(u as Map<String, dynamic>);
      m.remove('password');
      for (final f in ChatUser.accessFieldNames) {
        m.remove(f);
      }
      return m;
    }).toList();
    // البروفايلات العامة: الدليل الكامل (القاعدة بتسمح لكل واحد
    // يكتب بروفايله هو بس؛ _canWrite بيتخطى الباقي).
    data['publicProfiles'] = users.map((u) => u.toProfileJson()).toList();
    return data;
  }

  /// نسخة من خريطة من غير المفاتيح المحلية (لأساس الـ diff والـ merge).
  Map<String, dynamic> _stripLocalKeys(Map<String, dynamic> data) {
    final copy = Map<String, dynamic>.from(data);
    for (final key in CloudSync.localOnlyKeys) {
      copy.remove(key);
    }
    return copy;
  }

  /// تركيب المفاتيح المحلية (الجلسة والتفضيلات) من الكاش المحلي
  /// فوق نسخة سحابية — السحابة مفيهاش المفاتيح دي أصلاً.
  Map<String, dynamic> _withLocalKeys(
    Map<String, dynamic> cloud,
    Map<String, dynamic>? localCache,
  ) {
    if (localCache == null) return cloud;
    final merged = Map<String, dynamic>.from(cloud);
    for (final key in CloudSync.localOnlyKeys) {
      if (localCache.containsKey(key)) merged[key] = localCache[key];
    }
    return merged;
  }

  /// حفظ كل الحالة في SharedPreferences — JSON واحد كبير
  /// تحت مفتاح التخزين (chat_app_data_v1) — وبعدها مزامنة
  /// الفرق للسحابة (debounced) لو Firebase شغال.
  Future<void> _save() async {
    await _saveLocal();
    _scheduleCloudPush();
  }

  /// جدولة رفع الفرق للسحابة (debounce نص ثانية) — الحفظات المتتالية
  /// بتتجمع في رفع واحد.
  void _scheduleCloudPush() {
    if (!CloudSync.enabled) return;
    _cloudPushTimer?.cancel();
    _cloudPushTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(_pushToCloud());
    });
  }

  /// رفع الفرق الحالي للسحابة وتحديث الأساس.
  /// الدور الحقيقي للمستخدم الحالي (من قائمة المستخدمين نفسها —
  /// مش من الـ me اللي بيرجع أول مستخدم لما مفيش جلسة).
  UserRole _realRole() {
    for (final u in users) {
      if (u.id == currentUserId) return u.role;
    }
    return UserRole.user;
  }

  // «من الطاقم» للقراءات السحابية = المالك/الأدمن، أو مودريتور
  // معاه إذن فتح اللوحة. مودريتور من غير الإذن بيتعامل كمستخدم
  // عادي (محادثاته بس + الشات العالمي).
  bool _realIsStaff() {
    final role = _realRole();
    if (role == UserRole.superAdmin || role == UserRole.admin) return true;
    if (role != UserRole.moderator) return false;
    for (final u in users) {
      if (u.id == currentUserId) return u.panelAccess;
    }
    return false;
  }

  /// فلتر الخصوصية (عميل): بعد أي تحميل/دمج سحابي، شيل من المخزن
  /// أي محادثة المستخدم الحالي مش طرف فيها (ولا شات عالمي ولا
  /// هو من الطاقم) — عشان نسخة الكاش المحلي القديمة (قبل الإصلاح)
  /// ما ترجّعش محادثات خاصة مش بتاعته. الدمج لوحده كان هيسيبها
  /// (بيعتبرها «جديد محلي»)، والقواعد في Firestore هي المنع
  /// الحقيقي؛ ده تنظيف للنسخة المحلية بس.
  void _applyConversationVisibility() {
    if (!CloudSync.enabled) return;
    final staff = _realIsStaff();
    final me = currentUserId;
    conversations.removeWhere(
      (c) => !CloudSync.isConversationVisibleTo(
        {'isGlobal': c.isGlobal, 'memberIds': c.memberIds},
        me,
        staff,
      ),
    );
  }

  /// بيانات عامة اتقريت من السحابة قبل الدخول (من غير جلسة):
  /// قائمة المستخدمين (بتندمج مع الكاش المحلي مع حفظ الباسوردات
  /// المحلية) + أكواد الدعوة + الإعدادات العامة — من غير ما
  /// تمس المحادثات أو أي قوائم تانية.
  void _applyPreLoginData(Map<String, dynamic> data) {
    final cloudUsers = data['users'];
    if (cloudUsers is List && cloudUsers.isNotEmpty) {
      final localJson = users.map((u) => u.toJson()).toList();
      final cloudJson = cloudUsers
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final merged = CloudSync.mergePublicUsers(
        localJson,
        cloudJson,
        keepLocalOnlyIds: localPasswords.keys.toSet(),
      );
      // مستند ناقص (من الكونسول مثلاً) بيتخطى بدل ما يرمي —
      // رمية واحدة هنا كانت بتفرّغ شاشة التطبيق كلها (v1.4.6).
      final parsed = <ChatUser>[];
      for (final e in merged) {
        try {
          final u = ChatUser.fromJson(e);
          if (u.id.isNotEmpty) parsed.add(u);
        } catch (_) {}
      }
      if (parsed.isNotEmpty) users = parsed;
    }
    final cloudCodes = data['inviteCodes'];
    if (cloudCodes is List) {
      final parsedCodes = <InviteCode>[];
      for (final e in cloudCodes) {
        try {
          parsedCodes.add(InviteCode.fromJson(e as Map<String, dynamic>));
        } catch (_) {}
      }
      inviteCodes = parsedCodes;
    }
    _applyPreLoginSettings(data);
  }

  /// إعدادات عامة اتقريت من السحابة قبل الدخول (من غير جلسة) —
  /// بتتطبق على الحالة المحلية من غير ما تمس أي قوائم.
  void _applyPreLoginSettings(Map<String, dynamic> s) {
    if (s.containsKey('inviteRequired')) {
      inviteRequired = s['inviteRequired'] as bool? ?? false;
    }
    if (s.containsKey('appName')) {
      appName = s['appName'] as String? ?? appName;
    }
    if (s.containsKey('welcomeMessage')) {
      welcomeMessage = s['welcomeMessage'] as String? ?? welcomeMessage;
    }
    if (s.containsKey('primaryColorValue')) {
      primaryColorValue =
          s['primaryColorValue'] as int? ?? primaryColorValue;
    }
    if (s.containsKey('appLogoBase64')) {
      appLogoBase64 = s['appLogoBase64'] as String?;
    }
    if (s.containsKey('maintenanceMode')) {
      maintenanceMode = s['maintenanceMode'] as bool? ?? false;
    }
    if (s.containsKey('maintenanceMessage')) {
      maintenanceMessage =
          s['maintenanceMessage'] as String? ?? maintenanceMessage;
    }
    if (s['maintenanceReturnAt'] != null) {
      maintenanceReturnAt =
          DateTime.tryParse(s['maintenanceReturnAt'] as String);
    }
  }

  Future<void> _pushToCloud() async {
    if (!CloudSync.enabled) return;
    // أثناء الإغلاق والمستخدم مطرود: الرفع بيتأجّل (مش بيفشل) —
    // الكتابة مرفوضة من القواعد أصلاً، فمحاولة الرفع ضوضاء بس.
    if (isLockedOut) return;
    // هوية الكاتب (الدور الحقيقي مش دور جلسة التصريح) — عشان
    // الرفع يتخطى الكتابات الممنوعة عليه بدل ما تبوّظ الدفعة.
    ChatUser? current;
    for (final u in users) {
      if (u.id == currentUserId) {
        current = u;
        break;
      }
    }
    CloudSync.writerUserId = current?.id;
    final role = current?.role ?? UserRole.user;
    // هوية الكاتب للتحكم في الكتابة: «طاقم» = مالك/أدمن، أو
    // مودريتور معاه إذن فتح اللوحة؛ وصلاحيات المودريتور الفردية
    // بتتاخد من سجله عشان الرفع يتخطى الممنوع عليه.
    CloudSync.writerIsStaff = role == UserRole.superAdmin ||
        role == UserRole.admin ||
        (role == UserRole.moderator && (current?.panelAccess ?? false));
    CloudSync.writerIsAdmin =
        role == UserRole.admin || role == UserRole.superAdmin;
    CloudSync.writerIsSuperAdmin = role == UserRole.superAdmin;
    CloudSync.writerPanelAccess = current?.panelAccess ?? false;
    CloudSync.writerModPerms =
        Map<String, bool>.from(current?.modPermissions ?? {});
    CloudSync.writerRole = role.name;
    CloudSync.writerFeatures = Map<String, bool>.from(current?.features ?? {});
    // مرآة lockdownAllows() من القواعد — عشان CloudSync يعرف
    // يفسّر رفض إذن على سجل إلحاقي: لو الإنشاء مسموح والكتابة
    // اترفضت يبقى المستند موجود أصلاً. null = حالة الإغلاق لسه
    // مش معروفة → محافظ (مبيتفسّرش).
    CloudSync.lockdownCreateAllowed = !lockdownStateKnown
        ? null
        : ((lockdownState?.enabled != true) ||
            isLockdownExempt ||
            (myLockdownAccess != null && !myLockdownAccess!.isExpired));
    // لو الأساس لسه فاضي (دخول سريع قبل ما أول قراءة سحابية
    // تخلص)، جيّبه الأول — من غيره الرفع بيفتكر كل المستندات
    // «جديدة» و_canWrite بيرفض تحديث سجلات غيره (عطل #4).
    // القراءة دي مرة واحدة في الجلسة كحد أقصى.
    if (_lastCloudJson == null) {
      final snap = await CloudSync.loadSnapshot(
        userId: currentUserId,
        isStaff: _realIsStaff(),
        isAdmin: isAdminViewer,
      );
      if (snap != null) _lastCloudJson = _stripLocalKeys(snap);
    }
    // من غير أساس مفيش رفع آمن: كل مستند هيبان «جديد» والكتابة
    // على مستند موجود (زي سجل النشاط) هتترفض كـ update — فالرفع
    // يتأجّل للحفظ الجاي بدل ما يبوّظ دفعات بلا داعي.
    if (_lastCloudJson == null) return;
    // الأساس ناقص المحادثات (قراءة جزئية — التوكن لسه بيتبدّل
    // من مجهول لحقيقي فالقراءة المفلترة فشلت): مستخدم عادي
    // مبيقدرش «ينشئ» شات عالمي (_canWrite بيرفضه)، فأي رسالة
    // جديدة في الدفعة دي بتتخطى بصمت وتضيع من السحابة
    // (عطل حي 1.5.2: رسايل mosta9 ظهرت وبعد الريفريش اختفت).
    // فالرفع يتأجّل لحد ما أول دمج سحابي يجيب المحادثات.
    // الطاقم مش بيتأجّل: فرع الإنشاء عنده آمن بعد إصلاح
    // _pushConversation (عضوية arrayUnion بس، من غير مسح).
    final baseConvs = (_lastCloudJson?['conversations'] as List?) ?? [];
    if (conversations.isNotEmpty &&
        baseConvs.isEmpty &&
        !_realIsStaff()) {
      return;
    }
    final data = _toCloudJson();
    // الأساس بيتحدّث بس لو الرفع نجح — لو فشل، الفرق هيترفع
    // تاني في أقرب حفظ (من غير ما يضيع).
    final ok = await CloudSync.pushDiff(_lastCloudJson, data);
    if (ok) _lastCloudJson = data;
  }

  /// تغيير وصل من جهاز تاني: إعادة قراءة السحابة ودمجها.
  Future<void> _onRemoteChange() async {
    if (!CloudSync.enabled) return;
    // القاعدة لازم تتاخد لحظة بدء القراءة — مش لحظة الدمج:
    // push محلي ممكن يحدّث _lastCloudJson أثناء القراءة،
    // ولو الدمج قارن بالقاعدة الجديدة هيفتكر إن مفيش تغيير
    // محلي وياخد نسخة سحابية قديمة (لسه من غير الرسالة اللي
    // اتبعتت) فيمسحها من الشاشة.
    final baseAtRead = _lastCloudJson ?? {};
    final remote = await CloudSync.loadSnapshot(
      userId: currentUserId,
      isStaff: _realIsStaff(),
      isAdmin: isAdminViewer,
    );
    if (remote == null) return;
    await _mergeRemote(remote, baseAtRead);
    _stripDemoState(); // شيل أي بيانات تجريبية جاية من الدمج
    // أساس الـ diff = حالة السحابة لحظة القراءة. من غير السطر ده
    // الأساس بيفضل فاضي لما التطبيق يفتح من غير جلسة (load ما
    // لقاش cloudData) والمستخدم يدخل بعدين — فأي رفع بعد الدخول
    // بيفتكر كل مستند «جديد» و_canWrite بيرفض تحديث سجل وصول
    // حد تاني (عطل #4: تبديل صلاحية مودريتور كان بيتخطى بصمت
    // ويرجع بعد الـ reload). التعديلات المحلية المحفوظة في
    // الدمج لسه مختلفة عن الأساس ده فهتترفع عادي في أقرب حفظ.
    // ملحوظة: push ممكن يحدّث الأساس أثناء القراءة، فالسطر ده
    // ممكن يرجّع نسخة أقدم — أسوأ ما فيها إعادة رفع مرة واحدة
    // (set متكرر)، مش ضياع تغيير.
    _lastCloudJson = _stripLocalKeys(remote);
    notifyListeners();
    // مسح إشعارات الاختبار القديمة بعد كل دمج سحابي — مش في
    // load() بس: load() بيشتغل قبل الدخول (من غير جلسة) فالمسح
    // كان بيتخطى (مش طاقم) والقايمة بتيجي من السحابة بعدين من
    // غير ما حد يمسحها (عطل حي 1.5.2: الإشعارات فضلت ظاهرة
    // في متصفح نضيف رغم التنظيف). هنا البيانات موجودة فعلاً
    // والجلسة حقيقية، فالمسح بيوصل.
    await purgeStaleTestNotifications();
  }

  /// دمج نسخة سحابية جديدة (three-way): كل كيان اتعدّل محلياً
  /// من آخر مزامنة بيفضل محلي (وهيترفع في أقرب حفظ)، والباقي
  /// بياخد النسخة السحابية — فالحذف من جهاز تاني بيوصل،
  /// والتعديل المحلي مش بيضيع.
  /// دمج قائمة كيانات واحدة (ثلاثي، خالص للاختبار): نسخة السحابة
  /// أساس، والتعديل المحلي يفضل، والجديد المحلي اللي لسه ما
  /// اترفعش بيتضاف — بس الكيان اللي كان في الأساس واختفى من
  /// السحابة اتمسح من جهاز تاني (أو من الكونسول) فبيتفضل ممسوح
  /// ومش بيرجع تاني (ده اللي كان بيرجّع الحسابات المحذوفة).
  static List<dynamic> mergeEntityLists(
    List<dynamic> base,
    List<dynamic> local,
    List<dynamic> remote,
  ) {
    final baseById = {for (final e in base) _cloudEntityId(e): e};
    final localById = {for (final e in local) _cloudEntityId(e): e};
    final remoteById = {for (final e in remote) _cloudEntityId(e): e};
    final out = <dynamic>[];
    for (final e in remote) {
      final id = _cloudEntityId(e);
      final b = baseById[id];
      final l = localById[id];
      if (l != null && b != null && jsonEncode(l) != jsonEncode(b)) {
        out.add(l); // اتعدّل محلياً — يفضل محلي
      } else {
        out.add(e); // نسخة السحابة (أو جديد من السحابة)
      }
    }
    for (final e in local) {
      final id = _cloudEntityId(e);
      // جديد محلي لسه ما اترفعش: مش في السحابة ومش في الأساس.
      // لو في الأساس وغايب من السحابة يبقى اتمسح — يتساب ممسوح.
      if (!remoteById.containsKey(id) && !baseById.containsKey(id)) {
        out.add(e);
      }
    }
    return out;
  }

  Future<void> _mergeRemote(
    Map<String, dynamic> remote, [
    Map<String, dynamic>? baseOverride,
  ]) async {
    final base = baseOverride ?? _lastCloudJson ?? {};
    final local = _toCloudJson();
    final merged = Map<String, dynamic>.from(remote);
    for (final key in CloudSync.listCollections.keys) {
      merged[key] = mergeEntityLists(
        (base[key] as List?) ?? [],
        (local[key] as List?) ?? [],
        (remote[key] as List?) ?? [],
      );
    }
    for (final key in CloudSync.settingsKeys) {
      final b = base[key];
      final l = local[key];
      if (l != null && b != null && jsonEncode(l) != jsonEncode(b)) {
        merged[key] = l; // إعداد اتعدّل محلياً — يفضل محلي
      }
      // غير كده: قيمة السحابة (موجودة في remote أصلاً).
    }
    // المفاتيح المحلية (الجلسة والتفضيلات) مش موجودة في السحابة
    // أصلاً — لازم تتركّب من الحالة الحالية قبل التعبئة،
    // وإلا الدمج بيمسح الجلسة ويرجّع التطبيق لشاشة الترحيب
    // بعد كل تغيير يوصل من جهاز تاني.
    final current = _buildSaveJson();
    for (final key in CloudSync.localOnlyKeys) {
      if (current.containsKey(key)) merged[key] = current[key];
    }
    await _loadFromMap(merged, touch: false);
    _applyConversationVisibility();
    await _saveLocal();
    // لو محادثة جديدة وصلت من جهاز تاني، اشترك في رسايلها.
    _restartListeners();
  }

  /// معرّف الكيان من الـ JSON (id ← code ← deviceId).
  static String _cloudEntityId(dynamic entity) {
    final map = entity as Map<String, dynamic>;
    return (map['id'] ?? map['code'] ?? map['deviceId'] ?? '').toString();
  }


/// حفظ + إشعار الواجهة إن الحالة اتغيرت (notifyListeners)
/// عشان كل الشاشات تعيد الرسم — دي اللي بتتنده بعد أي تعديل.
  Future<void> _saveAndNotify() async {
    await _save();
    _maybeStartHeartbeat();
    notifyListeners();
  }

  // ================= إحصائيات لوحة الأدمن =================

/// إحصائيات لوحة الأدمن — كلها محسوبة لحظياً من القوائم
/// (مش متخزنة)، فأي تغيير في البيانات بيبان فوراً.
/// إجمالي عدد المستخدمين المسجّلين.
  /// عدد كل الحسابات اللي السحابة تعرفها (بروفايلات + مفقودين).
  int get totalUsers => panelUsers.length;
/// عدد المستخدمين المتصلين دلوقتي.
  int get activeUsers =>
      users.where((u) => isActuallyOnline(presenceAt: u.presenceAt)).length;
/// عدد المستخدمين المحظورين حظر كامل ساري.
  int get bannedUsers => users.where((u) => isUserBanned(u)).length;
/// إجمالي عدد الرسايل في كل المحادثات.
  int get totalMessages =>
      conversations.fold(0, (sum, c) => sum + c.messages.length);
/// عدد رسايل النهاردة بس (الحساب نفسه في chat_logic).
  int get todayMessages => countTodayMessages(conversations);
/// عدد التذاكر المفتوحة (كل الحالات غير المقفولة).
  int get openTickets =>
      tickets.where((t) => t.status != TicketStatus.closed).length;
/// عدد التذاكر المقفولة.
  int get closedTickets =>
      tickets.where((t) => t.status == TicketStatus.closed).length;
/// عدد المجموعات في التطبيق.
  int get totalGroups => conversations.where((c) => c.isGroup).length;
/// عدد إشعاراتي غير المقروءة (اللي في قائمتي الشخصية).
  int get unreadNotifications =>
      notificationsForMe.where((n) => !n.isRead).length;

  /// الإشعارات اللي تخص المستخدم الحالي: اللي للكل (targetUserId = null)
  /// أو اللي متبعتة ليه هو بس. إشعارات غيره مش بيشوفها إطلاقاً.
  /// لو الأدمن قافل الإشعارات عن الكل أو عن المستخدم ده بالذات،
  /// مبيظهرش غير الإشعارات الإجبارية (دي بتعدّي أي قفل).
  /// إشعاراتي (القائمة الشخصية): إشعارات الكل + اللي ليا بس —
  /// من غير إشعارات الإدارة (ليها قائمة لوحدها للطاقم).
  List<AppNotification> get notificationsForMe {
    final muted = adminNotificationsOff || me.notificationsMuted;
    return notifications.where((n) {
      if (n.category == 'staff') return false;
      if (n.targetUserId != null && n.targetUserId != currentUserId) {
        return false;
      }
      if (muted && !n.isForced) return false;
      return true;
    }).toList();
  }

  /// إشعارات الإدارة (للمشرفين والمالك بس): البلاغات والتذاكر
  /// وطلبات المزايا الجديدة — بتظهر في تبويب لوحده.
  List<AppNotification> get staffNotificationsForMe {
    if (!isStaffUser(me)) return const [];
    return notifications
        .where((n) =>
            n.category == 'staff' &&
            (n.targetUserId == null || n.targetUserId == currentUserId))
        .toList();
  }

/// عدد إشعارات الإدارة غير المقروءة (تبويب الطاقم).
  int get unreadStaffNotifications =>
      staffNotificationsForMe.where((n) => !n.isRead).length;

  /// أول إشعار إجباري لسه ما اتقراش عند المستخدم الحالي (لو فيه):
  /// بيظهر في نص الشاشة بملء الشاشة فوق أي حاجة.
  AppNotification? get pendingForcedNotification {
    for (final n in notificationsForMe) {
      if (n.isForced && !n.isRead) return n;
    }
    return null;
  }

  /// المستخدم أكّد إنه قرأ الإشعار الإجباري — يرجع للتطبيق.
  Future<void> dismissForcedNotification(String id) async {
    for (final n in notifications) {
      if (n.id == id) n.isRead = true;
    }
    await _saveAndNotify();
  }

  /// إرسال إشعار من طاقم الإدارة (مالك/أدمن/مشرف):
  /// لشخص واحد بس (targetUserId) — هو بس اللي يشوفه —
  /// أو للتطبيق كله (targetUserId = null).
  /// [forced]: إشعار إجباري — يطلع في نص الشاشة بملء الشاشة
  /// فوق أي حاجة مفتوحة لحد ما المستخدم يقراه ويأكّد.
  Future<bool> sendNotification({
    required String title,
    required String body,
    String? targetUserId,
    bool forced = false,
    String category = 'personal', // 'personal' | 'staff' (للطاقم بس)
  }) async {
    if (effectiveRole == UserRole.user) return false;
    // البث (للكل) والإشعار الإجباري بملء الشاشة صلاحية بث —
    // المشرف مش مسموح له يبعت للكل ولا إجباري.
    if (forced && !canBroadcast(effectiveRole, activePermissions)) return false;
    if (targetUserId == null &&
        category != 'staff' &&
        !canBroadcast(effectiveRole, activePermissions)) {
      return false;
    }
    if (title.trim().isEmpty || body.trim().isEmpty) return false;
    // لو الإشعارات مقفولة (عن الكل أو عن الشخص ده) الإرسال مرفوض
    // — عشان الأدمن يعرف إن الإشعار مش هيوصل — إلا الإجباري،
    // وإلا إشعارات الطاقم (شغل الإدارة بيوصل دايماً).
    if (!forced && category != 'staff') {
      if (adminNotificationsOff) return false;
      if (targetUserId != null) {
        final target = users.where((u) => u.id == targetUserId).firstOrNull;
        if (target != null && target.notificationsMuted) return false;
      }
    }
    _addNotification(
      title: title.trim(),
      body: body.trim(),
      kind: forced ? 'forced' : 'system',
      targetUserId: targetUserId,
      isForced: forced,
      category: category,
    );
    _notifyBrowser(title.trim(), body.trim());
    _logActivity(
      forced ? 'إشعار إجباري' : 'إرسال إشعار',
      targetUserId == null
          ? 'للكل: ${title.trim()}'
          : 'لـ ${userName(targetUserId)}: ${title.trim()}',
    );
    await _saveAndNotify();
    return true;
  }

  // ================= تبديل المستخدم الحالي (للتجربة) =================

  /// تحديث "آخر ظهور": المستخدم ده نشط دلوقتي (فاتح التطبيق).
  void _touchActivity() {
    me.isOnline = true;
    me.lastSeenAt = DateTime.now();
    me.presenceAt = DateTime.now();
  }

/// تبديل المستخدم الحالي — للتجربة من الرئيسية بس:
/// بيعلّم اللي خارج إنه مش متصل (وآخر ظهوره دلوقتي)
/// واللي داخل إنه متصل، وبيحفظ الجلسة الجديدة.
  Future<void> switchUser(String userId) async {
    // اللي خارج: مش متصل، وآخر ظهوره = دلوقتي.
    final leaving = users.where((u) => u.id == currentUserId).firstOrNull;
    if (leaving != null) {
      leaving.isOnline = false;
      leaving.lastSeenAt = DateTime.now();
    }
    currentUserId = userId;
    sessionUserId = userId;
    final entering = users.where((u) => u.id == userId).firstOrNull;
    if (entering != null) {
      entering.isOnline = true;
      entering.lastSeenAt = DateTime.now();
      entering.presenceAt = DateTime.now();
    }
    await _saveAndNotify();
  }

  // ================= الرسائل =================

  /// إرسال رسالة نصية/صورة/صوتية. بيرجع سبب المنع لو اتمنعت.
  /// [expiresIn]: مدة الرسالة المؤقتة (null = رسالة عادية).
  /// [mediaBytes]: بايتات الصورة/الصوت — بتترفع على Storage لو
  /// متاح، ولو مش متاح بتتخزّن base64 جوه الرسالة نفسها
  /// (من غير Blaze ومن غير بطاقة).
  Future<SendResult> sendMessage({
    required String conversationId,
    required String text,
    MessageType type = MessageType.text,
    String? replyToId,
    String? replyToText,
    Duration? expiresIn,
    bool anonymous = false, // انشر كمجهول (في الشات العالمي بس)
    Uint8List? mediaBytes,
    String? mediaContentType,
    int? mediaDurationSec,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return SendResult.empty;
    if (isCurrentUserBanned) return SendResult.userBanned;
    if (me.isBlocked) return SendResult.userBlocked;
    if (type == MessageType.text &&
        containsBlockedWord(trimmed, blockedWords)) {
      return SendResult.blockedWord;
    }
    // بعت رسالة = نشاط: حدّث "آخر ظهور" عشان البروفايل يبان صح.
    _touchActivity();
    final conv =
        conversations.where((c) => c.id == conversationId).firstOrNull;
    // المحادثة مش موجودة محلياً (اتمسحت أو لسه موصلتش من السحابة)
    // — فشل واضح بدل استثناء صامت يخلي الرسالة عالقة في المربع.
    if (conv == null) return SendResult.failed;
    // حظر من الشات العالمي: محظور من الغرفة دي بس، باقي التطبيق شغال.
    if (conv.isGlobal && isGlobalBanned(currentUserId)) {
      return SendResult.globalBanned;
    }
    // حظر محادثة بين اتنين: لو الطرف التاني في المحادثة الفردية
    // ممنوع أكلمه (أو هو ممنوع يكلمني)، الرسالة ما تتبعتش.
    if (!conv.isGroup) {
      final otherId = conv.memberIds.firstWhere(
        (id) => id != currentUserId,
        orElse: () => '',
      );
      if (otherId.isNotEmpty && isPairBlocked(me, userById(otherId))) {
        return SendResult.pairBlocked;
      }
      // حظر شخصي: لو حد فينا حظر التاني من بروفايله، مفيش رسايل.
      if (otherId.isNotEmpty && isPersonallyBlocked(me, userById(otherId))) {
        return SendResult.peerBlocked;
      }
    }
    // الرسائل المؤقتة ميزة مقفولة: لو مش مفتوحة ليك (أو للمجموعة دي)
    // ما ينفعش تبعت رسالة مؤقتة.
    if (expiresIn != null && !canSendEphemeral(conversation: conv)) {
      return SendResult.featureLocked;
    }
    // حماية من السبام: روابط ممنوعة، تكرار ممنوع، حد في الدقيقة.
    if (type == MessageType.text) {
      if (blockLinks && containsLink(trimmed)) {
        return SendResult.spamLink;
      }
      final lastMine = conv.messages
          .where((m) => m.senderId == currentUserId && !m.isDeleted)
          .toList();
      if (blockDuplicates &&
          isDuplicateMessage(
              trimmed, lastMine.isEmpty ? null : lastMine.last.text)) {
        return SendResult.duplicate;
      }
      if (countRecentMessages(_mySentTimes, 60) >= effectiveRateLimit(me)) {
        return SendResult.rateLimited;
      }
    }
    _mySentTimes.add(DateTime.now());
    final msgId = 'm_${DateTime.now().millisecondsSinceEpoch}';
    // رفع الميديا (لو فيه) — الأول كمستند منفصل تحت المحادثة
    // (media docs)، والرسالة بتشاور عليه بـ mediaId. الرفع
    // بيتعمل هنا (قبل إنشاء الرسالة) عشان معرّف المستند
    // يبقى معرّف الرسالة نفسه. لو السحابة مش مهيأة
    // (أوفلاين/تجريبي) بنرجع للمسار القديم: base64 جوه
    // الرسالة نفسها — فالإرسال الأوفلاين والاختبارات
    // يفضلوا شغالين زي قبل كده.
    String? mediaUrl;
    String? mediaId;
    if (mediaBytes != null) {
      // الصوت: حد دقيقتين (120 ثانية) — أطول من كده مرفوض.
      if (type == MessageType.voice && (mediaDurationSec ?? 0) > 120) {
        return SendResult.mediaTooBig;
      }
      final contentType = mediaContentType ??
          (type == MessageType.voice ? 'audio/webm' : 'image/jpeg');
      final upload = await FirebaseBackend.uploadMediaDoc(
        convId: conversationId,
        mediaId: msgId,
        messageId: msgId,
        senderId: currentUserId,
        kind: type == MessageType.voice ? 'audio' : 'image',
        bytes: mediaBytes,
        contentType: contentType,
        durationSec: mediaDurationSec,
      );
      switch (upload.status) {
        case MediaUploadStatus.ok:
          mediaId = upload.mediaId;
        case MediaUploadStatus.tooBig:
          return SendResult.mediaTooBig;
        case MediaUploadStatus.quota:
          return SendResult.mediaQuota;
        case MediaUploadStatus.failed:
          return SendResult.mediaFailed;
        case MediaUploadStatus.unavailable:
          // المسار القديم (أوفلاين/تجريبي): base64 جوه الرسالة.
          mediaUrl = await FirebaseBackend.uploadMediaOrDataUrl(
            storagePath:
                'chat/$conversationId/$msgId${type == MessageType.voice ? '.webm' : '.jpg'}',
            bytes: mediaBytes,
            contentType: contentType,
          );
          // null = الملف أكبر من الحد — مفيش رسالة اتبعتت.
          if (mediaUrl == null) return SendResult.mediaTooBig;
      }
    }
    final msg = ChatMessage(
      id: msgId,
      senderId: currentUserId,
      senderName: me.name, // لقطة الاسم وقت الإرسال (الشات العالمي)
      text: trimmed,
      time: DateTime.now(),
      type: type,
      status: MessageStatus.sent,
      replyToId: replyToId,
      replyToText: replyToText,
      expiresAt: expiresIn == null ? null : DateTime.now().add(expiresIn),
      mediaUrl: mediaUrl,
      mediaId: mediaId,
      mediaDurationSec: mediaDurationSec,
      // المجهول مسموح في الشات العالمي بس — والهوية الحقيقية
      // (senderId) بتتحفظ دايماً عشان الأدمن يعرف مين المجهول.
      isAnonymous: anonymous && conv.isGlobal,
    );
    conv.messages.add(msg);
    // بعت رسالة = نقاط (بسقف يومي ضد التفريخ).
    _awardPoints(currentUserId, pointsPerMessage, 'رسالة جديدة 💬',
        capDaily: true);
    // محاكاة التسليم: بعد ثانية تبقى "اتسلمت" (صحين رمادي).
    Timer(const Duration(seconds: 1), () {
      msg.status = MessageStatus.delivered;
      notifyListeners();
    });
    await _saveAndNotify();
    // إشعار Web Push للمستلمين (DM/مجموعة بس — مش الشات العالمي):
    // بيقرأ اشتراكاتهم وبيبعتها للـ Worker، من غير ما يوقف الإرسال.
    if (!conv.isGlobal) {
      unawaited(notifyPushRecipients(
        recipientIds:
            conv.memberIds.where((id) => id != currentUserId).toList(),
        title: me.name,
        body: pushBodyForMessage(
          text: trimmed,
          isImage: type == MessageType.image,
          isVoice: type == MessageType.voice,
        ),
      ));
    }
    return SendResult.ok;
  }

  // ================= قراءة الميديا الكسولة (v1.5.3) =================
  // كاش مستندات الميديا (مفتاح: convId/mediaId) + طلبات جارية
  // (عشان كذا فقاعة لنفس الرسالة — في إعادة البناء مثلاً —
  // متعملش كذا قراءة لنفس المستند).
  final Map<String, ChatMediaDoc> _mediaCache = {};
  final Map<String, Future<ChatMediaDoc?>> _mediaInflight = {};

  /// جلب مستند ميديا واحد (كسول — بيتنده لما الفقاعة تتعرض بس).
  /// النتيجة بتتكاش فمش بيتقرأ من السحابة غير مرة واحدة.
  Future<ChatMediaDoc?> fetchMediaDoc(String convId, String mediaId) {
    final key = '$convId/$mediaId';
    final cached = _mediaCache[key];
    if (cached != null) return Future.value(cached);
    return _mediaInflight.putIfAbsent(key, () async {
      final doc = await FirebaseBackend.fetchMediaDoc(convId, mediaId);
      _mediaInflight.remove(key);
      if (doc != null) _mediaCache[key] = doc;
      return doc;
    });
  }

  /// فتح محادثة = قراءة رسايل الطرف التاني + إشعار "تمت قراءة رسالتك".
  Future<void> markConversationRead(String conversationId) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    var changed = false;
    for (final msg in conv.messages) {
      if (msg.senderId != currentUserId &&
          msg.status != MessageStatus.read &&
          !msg.isDeleted) {
        msg.status = MessageStatus.read;
        changed = true;
      }
    }
    // رسايلي اللي اتقرأت: علّمها مقروءة وسجّل وقت القراءة،
    // ونبّهني إن الطرف التاني قرأها.
    var mineRead = false;
    for (final msg in conv.messages) {
      if (msg.senderId == currentUserId &&
          msg.status == MessageStatus.delivered) {
        msg.status = MessageStatus.read;
        msg.readAt = DateTime.now();
        mineRead = true;
      }
    }
    if (mineRead && !conv.isGroup) {
      final otherId = conv.memberIds.firstWhere(
        (id) => id != currentUserId,
        orElse: () => '',
      );
      if (otherId.isNotEmpty) {
        _addNotification(
          title: '${userName(otherId)} قرأ رسالتك ✓✓',
          body: 'تمت قراءة رسالتك في محادثة ${conv.title}',
          kind: 'read',
          targetType: 'conversation',
          targetId: conv.id,
        );
      }
    }
    if (changed || mineRead) await _saveAndNotify();
  }

  /// تعديل رسالتي (صاحب الرسالة بس).
  Future<void> editMessage(
      String conversationId, String messageId, String newText) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    final msg = conv.messages.firstWhere((m) => m.id == messageId);
    if (msg.senderId != currentUserId) return;
    if (containsBlockedWord(newText, blockedWords)) return;
    msg.text = newText.trim();
    msg.isEdited = true;
    await _saveAndNotify();
  }

  /// حذف رسالة: صاحبها يقدر يحذفها، والأدمن/المشرف يقدروا يحذفوا أي رسالة.
  Future<void> deleteMessage(String conversationId, String messageId) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    final msg = conv.messages.firstWhere((m) => m.id == messageId);
    final canDelete =
        msg.senderId == currentUserId || canDeleteAnyMessage(effectiveRole, activePermissions);
    if (!canDelete) return;
    if (msg.senderId != currentUserId) {
      _logActivity('حذف رسالة', 'رسالة من ${userName(msg.senderId)}');
    }
    msg.isDeleted = true;
    msg.text = '';
    msg.reaction = null;
    await _saveAndNotify();
  }

  /// ريأكشن على رسالة (إيموجي واحد — الضغط تاني بيشيله).
  Future<void> toggleReaction(
      String conversationId, String messageId, String emoji) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    final msg = conv.messages.firstWhere((m) => m.id == messageId);
    msg.reaction = msg.reaction == emoji ? null : emoji;
    await _saveAndNotify();
  }

  // ================= محادثات ومجموعات جديدة =================

  /// هل المستخدم الحالي يقدر ينشئ مجموعة؟ (ميزة مقفولة — أو من شارة).
  bool get canCreateGroups => hasFeature(me, AppConstants.featureGroups);

/// هل المستخدم الحالي يقدر يبعت صور؟ (ميزة الصور أو أدمن).
  bool canSendImages() => hasFeature(me, AppConstants.featureImages);

/// هل المستخدم الحالي يقدر يبعت رسايل صوتية؟
  bool canSendVoice() => hasFeature(me, AppConstants.featureVoice);

  /// هل يقدر يثبّت رسائل؟ (ميزة مقفولة — أو من شارة — أو أدمن/مشرف).
  bool canPinMessages() =>
      hasFeature(me, AppConstants.featurePin) ||
      me.role == UserRole.superAdmin ||
      me.role == UserRole.admin ||
      me.role == UserRole.moderator;

/// يدور على شات خاص موجود مع المستخدم ده — من غير ما ينشئ
/// واحد جديد (لو مفيش بيرجع null).
  Conversation? findDirectChat(String otherUserId) {
    for (final conv in conversations) {
      if (!conv.isGroup &&
          conv.memberIds.contains(otherUserId) &&
          conv.memberIds.contains(currentUserId)) {
        return conv;
      }
    }
    return null;
  }

/// يفتح شات خاص مع مستخدم — لو موجود بيرجعه زي ما هو،
/// ولو مش موجود بينشئ محادثة جديدة ويحطها أول القائمة.
  Future<Conversation> startDirectChat(String otherUserId) async {
    final existing = findDirectChat(otherUserId);
    if (existing != null) return existing;
    final conv = Conversation(
      id: 'c_${DateTime.now().millisecondsSinceEpoch}',
      title: userName(otherUserId),
      memberIds: [currentUserId, otherUserId],
    );
    conversations.insert(0, conv);
    await _saveAndNotify();
    return conv;
  }

/// إنشاء مجموعة جديدة (المنشئ عضو فيها تلقائياً).
/// بيرجع null لو ميزة المجموعات مقفولة عندك — وإنشاء
/// المجموعة بيدّي نقاط لصاحبها (pointsPerGroup).
  Future<Conversation?> createGroup(
      String title, List<String> memberIds) async {
    if (!canCreateGroups) return null;
    final conv = Conversation(
      id: 'c_${DateTime.now().millisecondsSinceEpoch}',
      title: title.trim(),
      memberIds: [currentUserId, ...memberIds],
      isGroup: true,
    );
    conversations.insert(0, conv);
    // مدخل في دليل الجروبات عشان أي مستخدم يقدر يكتشفها وينضم لها.
    groupDirectory.insert(
      0,
      GroupDirectoryEntry(
        convId: conv.id,
        title: conv.title,
        memberCount: conv.memberIds.length,
        isLocked: false,
        createdBy: currentUserId,
        createdAt: DateTime.now().toIso8601String(),
      ),
    );
    // إنشاء مجموعة = نقاط.
    _awardPoints(currentUserId, pointsPerGroup, 'إنشاء مجموعة 👥');
    await _saveAndNotify();
    _restartListeners();
    return conv;
  }

  /// قفل مجموعة بكلمة مرور (أو فك القفل بكلمة فاضية) — أدمن/رئيسي بس.
  Future<bool> setGroupPassword(String conversationId, String password) async {
    if (!canControlUsers(effectiveRole, activePermissions)) return false;
    final conv = conversations.where((c) => c.id == conversationId).firstOrNull;
    if (conv == null || !conv.isGroup) return false;
    // الباسورد بيتخزن hash مش نص صريح — اللي يقرا المستند
    // ميشوفش كلمة المرور ولا يقدر يعيد استخدامها.
    conv.groupPasswordHash = password.trim().isEmpty
        ? null
        : hashGroupPassword(conversationId, password.trim());
    // زامن حالة القفل مع دليل الجروبات (اللي بيشوفه الكل).
    final dirIdx =
        groupDirectory.indexWhere((e) => e.convId == conversationId);
    if (dirIdx >= 0) {
      groupDirectory[dirIdx] = groupDirectory[dirIdx]
          .copyWith(isLocked: conv.groupPasswordHash != null);
    }
    _logActivity(
      conv.groupPasswordHash == null
          ? 'فك قفل مجموعة'
          : 'قفل مجموعة بكلمة مرور',
      conv.title,
    );
    await _saveAndNotify();
    return true;
  }

  /// هل المجموعة مقفولة بكلمة مرور بالنسبة للمستخدم الحالي؟
  /// الأدمن بيدخل من غير كلمة مرور، واللي فتحها قبل كده بكلمة
  /// المرور الصح مش هيطلبها منه تاني.
  bool isGroupLockedForMe(Conversation conv) {
    if (conv.groupPasswordHash == null || conv.groupPasswordHash!.isEmpty) {
      return false;
    }
    if (isAdminUser(me)) return false;
    return !me.unlockedGroupIds.contains(conv.id);
  }

  /// فتح مجموعة مقفولة بكلمة المرور الصح (بتتحفظ للمستخدم).
  Future<bool> unlockGroup(String conversationId, String password) async {
    final conv = conversations.where((c) => c.id == conversationId).firstOrNull;
    if (conv == null || conv.groupPasswordHash == null) return false;
    if (conv.groupPasswordHash !=
        hashGroupPassword(conversationId, password.trim())) {
      return false;
    }
    if (!me.unlockedGroupIds.contains(conv.id)) {
      me.unlockedGroupIds.add(conv.id);
    }
    await _saveAndNotify();
    return true;
  }

  /// ترحيل باسوردات الجروبات القديمة (نص صريح) لـ hash — المالك/
  /// الأدمن بس، أول مرة يفتح التطبيق بعد 1.4.10. الجروبات اللي
  /// لسه نص صريح بتبقى مقفولة (مش مفتوحة) لحد ما تتهجّر.
  Future<void> _migrateGroupPasswordHashes() async {
    if (currentUserId.isEmpty) return;
    if (me.role != UserRole.superAdmin && me.role != UserRole.admin) return;
    var changed = false;
    for (final conv in conversations) {
      final v = conv.groupPasswordHash;
      if (v != null && !isPasswordHash(v)) {
        conv.groupPasswordHash = hashGroupPassword(conv.id, v);
        changed = true;
      }
    }
    if (changed) await _saveAndNotify();
  }

/// الانضمام لمجموعة من دليل الجروبات — بيستخدم الانضمام المباشر
/// (arrayUnion) فالقواعد نفسها بتفرض كلمة المرور، مش الواجهة بس.
/// الجروب المقفول من غير كلمة مرور صح بيرجع wrongPassword.
Future<JoinGroupResult> joinGroup(
    String convId, String passwordAttempt) async {
  if (currentUserId.isEmpty) return JoinGroupResult.failed;
  if (conversations.any((c) =>
      c.id == convId && c.memberIds.contains(currentUserId))) {
    return JoinGroupResult.alreadyMember;
  }
  // محاولة الانضمام بتتبعت hash مش نص صريح — القواعد بتقارن
  // hash == hash، والمحاولة نفسها بتتمسح بعد الانضمام.
  final joined = await CloudSync.joinConversation(
    convId: convId,
    userId: currentUserId,
    passwordAttempt: passwordAttempt.trim().isEmpty
        ? ''
        : hashGroupPassword(convId, passwordAttempt),
  );
  if (joined == null) {
    // الانضمام اترفض: لو الجروب مقفول في الدليل فالسبب الأرجح
    // كلمة مرور غلط — لو مفتوح فهو فشل شبكة/سحابة.
    final entry =
        groupDirectory.where((e) => e.convId == convId).firstOrNull;
    if (entry != null && entry.isLocked) {
      return JoinGroupResult.wrongPassword;
    }
    return JoinGroupResult.failed;
  }
  // حط المحادثة في القايمة المحلية (مكنتش ظاهرة — مش عضو)
  // واشترك في رسايلها، وزوّد عدد الأعضاء في الدليل.
  final conv = Conversation.fromJson(joined);
  conversations.insert(0, conv);
  _noteJoinedConversation(joined);
  final dirIdx = groupDirectory.indexWhere((e) => e.convId == convId);
  if (dirIdx >= 0) {
    groupDirectory[dirIdx] = groupDirectory[dirIdx].copyWith(
        memberCount: groupDirectory[dirIdx].memberCount + 1);
  }
  _restartListeners();
  await _saveAndNotify();
  return JoinGroupResult.ok;
}

/// مغادرة مجموعة أنا عضو فيها (مش الشات العالمي ولا شات خاص) —
/// العضوية بتتشال مباشرة (arrayRemove) فالقواعد بتسمح بيها
/// لصاحبها، والمحادثة بتتشال من قايمتي وعدد الأعضاء بينقص 1.
/// الجروب نفسه بيفضل موجود لباقي الأعضاء.
Future<bool> leaveGroup(String convId) async {
  final conv = conversations.where((c) => c.id == convId).firstOrNull;
  if (conv == null || conv.isGlobal || !conv.isGroup) return false;
  if (!conv.memberIds.contains(currentUserId)) return false;
  final ok = await CloudSync.leaveConversation(
    convId: convId,
    userId: currentUserId,
  );
  if (!ok) return false;
  conversations.removeWhere((c) => c.id == convId);
  me.unlockedGroupIds.remove(convId);
  final dirIdx = groupDirectory.indexWhere((e) => e.convId == convId);
  if (dirIdx >= 0) {
    final count = groupDirectory[dirIdx].memberCount;
    groupDirectory[dirIdx] = groupDirectory[dirIdx]
        .copyWith(memberCount: count > 0 ? count - 1 : 0);
  }
  // شيل المحادثة من أساس الدفع عشان الدفع الجاي مايحاولش
  // يمسحها من السحابة (المغادرة مش حذف — الجروب بيفضل لباقي
  // الأعضاء؛ ولو الأدمن هو اللي غادر، دي أهم نقطة).
  if (_lastCloudJson != null) {
    final baseConvs =
        ((_lastCloudJson!['conversations'] as List?) ?? []).toList();
    baseConvs.removeWhere((e) => (e as Map?)?['id'] == convId);
    _lastCloudJson!['conversations'] = baseConvs;
  }
  await _saveAndNotify();
  return true;
}

/// إزالة عضو من مجموعة — أدمن بس (مش الشات العالمي). العضوية
/// بتتشال مباشرة (arrayRemove) فالقواعد بتسمح بيها للطاقم،
/// والمحادثة بتختفي من عند العضو في أول مزامنة (فلتر الرؤية)،
/// وعدد الأعضاء في الدليل بينقص 1. (الدفع العادي بعدها بيبعت
/// نفس memberIds — update مسموح للطاقم — فمفيش تعارض.)
Future<bool> removeGroupMember(String convId, String userId) async {
  if (!canControlUsers(effectiveRole, activePermissions)) return false;
  final conv = conversations.where((c) => c.id == convId).firstOrNull;
  if (conv == null || conv.isGlobal || !conv.isGroup) return false;
  if (userId == currentUserId) return false; // شيل نفسك = مغادرة
  if (!conv.memberIds.contains(userId)) return false;
  final ok = await CloudSync.leaveConversation(
    convId: convId,
    userId: userId,
  );
  if (!ok) return false;
  conv.memberIds.remove(userId);
  final dirIdx = groupDirectory.indexWhere((e) => e.convId == convId);
  if (dirIdx >= 0) {
    final count = groupDirectory[dirIdx].memberCount;
    groupDirectory[dirIdx] = groupDirectory[dirIdx]
        .copyWith(memberCount: count > 0 ? count - 1 : 0);
  }
  await _saveAndNotify();
  return true;
}

/// حذف محادثة كاملة من عندي — محلي بس، مش بيمسحها
/// من عند الطرف التاني (مفيش سيرفر يزامن الحذف).
  Future<void> deleteConversation(String conversationId) async {
    // الشات العالمي محمي: مينفعش يتحذف أبداً (من أي مستخدم أو من اللوحة) —
    // لو اتحذف مفيش طريقة ترجّعه غير مسح كل البيانات.
    final conv =
        conversations.where((c) => c.id == conversationId).firstOrNull;
    if (conv == null || conv.isGlobal) return;
    conversations.removeWhere((c) => c.id == conversationId);
    groupDirectory.removeWhere((e) => e.convId == conversationId);
    await _saveAndNotify();
  }

  // ================= تذاكر خدمة العملاء =================

/// إنشاء تذكرة دعم جديدة — المستخدم بيبعت مشكلته
/// والطاقم بيرد عليها من لوحة الأدمن.
  Future<SupportTicket> createTicket(String title, String message) async {
    final ticket = SupportTicket(
      id: 't_${DateTime.now().millisecondsSinceEpoch}',
      userId: currentUserId,
      userName: me.name,
      title: title.trim(),
      createdAt: DateTime.now(),
      // أولوية في خدمة العملاء لو معاه شارة فيها الميزة دي.
      isPriority: hasPrioritySupport,
      messages: [
        TicketMessage(
          id: 'tm_${DateTime.now().millisecondsSinceEpoch}',
          senderId: currentUserId,
          senderName: me.name,
          text: message.trim(),
          time: DateTime.now(),
        ),
      ],
    );
    tickets.insert(0, ticket);
    _addNotification(
      title: 'تم استلام تذكرتك',
      body: 'هنرد عليك في أقرب وقت — رقم التذكرة ${ticket.id}',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    _addNotification(
      title: '🎧 تذكرة دعم جديدة',
      body: 'من ${me.name}: ${title.trim()}',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      category: 'staff',
    );
    await _saveAndNotify();
    return ticket;
  }

/// تذاكر المستخدم الحالي بس (اللي أنشأها هو).
  List<SupportTicket> myTickets() =>
      tickets.where((t) => t.userId == currentUserId).toList();

  /// إنشاء تذكرة من المساعد الذكي (حالتها "عند الـ AI" أولاً):
  /// بتتفتح أول ما المستخدم يبدأ يحكي مشكلته للمساعد، وبعدين
  /// تتحول لـ "بانتظار الأدمن" أو "تم الحل" حسب النتيجة.
  Future<SupportTicket> createAiTicket(String title) async {
    final ticket = SupportTicket(
      id: 't_${DateTime.now().millisecondsSinceEpoch}',
      userId: currentUserId,
      userName: me.name,
      title: title.trim(),
      status: TicketStatus.ai,
      createdAt: DateTime.now(),
      isPriority: hasPrioritySupport,
    );
    tickets.insert(0, ticket);
    await _saveAndNotify();
    return ticket;
  }

  /// تحديث تذكرة الـ AI بعد انتهاء المحادثة مع المساعد:
  /// يضيف كل المحادثة + الملخص، ويغيّر الحالة (بانتظار الأدمن / تم الحل).
  Future<void> updateAiTicket(
    String ticketId, {
    required List<Map<String, String>> transcript,
    required String summary,
    required TicketStatus status,
  }) async {
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    for (var i = 0; i < transcript.length; i++) {
      final entry = transcript[i];
      final fromUser = entry['from'] == 'user';
      ticket.messages.add(TicketMessage(
        id: 'tm_${DateTime.now().millisecondsSinceEpoch}_$i',
        senderId: fromUser ? currentUserId : 'ai',
        senderName: fromUser ? me.name : 'المساعد الذكي 🤖',
        text: entry['text'] ?? '',
        time: DateTime.now(),
        fromSupport: !fromUser,
      ));
    }
    ticket.aiSummary = summary;
    ticket.status = status;
    if (status == TicketStatus.waitingAdmin) {
      _addNotification(
        title: 'تم تحويل مشكلتك للأدمن',
        body: 'المساعد الذكي حوّل التذكرة للأدمن مع الملخص — هيرد عليك قريب.',
        kind: 'ticket',
        targetType: 'ticket',
        targetId: ticket.id,
        targetUserId: ticket.userId,
      );
    }
    await _saveAndNotify();
  }

  /// إنشاء تذكرة من المساعد الذكي: بيحوّل المشكلة للأدمن تلقائياً
  /// مع ملخص المشكلة وكل المحادثة مع المساعد، وحالتها "بانتظار الأدمن".
  /// [category] نوع التذكرة (مثلاً "اعتراض على الحظر") — عشان الأدمن
  /// يشوف في التذكرة إن صاحبها محظور وسبب الحظر ومدته.
  Future<SupportTicket> createTicketFromAi({
    required String title,
    required String summary,
    required List<Map<String, String>> transcript,
    String? category,
  }) async {
    final messages = <TicketMessage>[];
    for (var i = 0; i < transcript.length; i++) {
      final entry = transcript[i];
      final fromUser = entry['from'] == 'user';
      messages.add(TicketMessage(
        id: 'tm_${DateTime.now().millisecondsSinceEpoch}_$i',
        senderId: fromUser ? currentUserId : 'ai',
        senderName: fromUser ? me.name : 'المساعد الذكي 🤖',
        text: entry['text'] ?? '',
        time: DateTime.now(),
        fromSupport: !fromUser,
      ));
    }
    final ticket = SupportTicket(
      id: 't_${DateTime.now().millisecondsSinceEpoch}',
      userId: currentUserId,
      userName: me.name,
      title: title.trim(),
      status: TicketStatus.waitingAdmin, // بانتظار الأدمن
      createdAt: DateTime.now(),
      isPriority: hasPrioritySupport,
      aiSummary: summary,
      category: category,
      messages: messages,
    );
    tickets.insert(0, ticket);
    _addNotification(
      title: 'تم تحويل مشكلتك للأدمن',
      body: 'المساعد الذكي حوّل التذكرة للأدمن مع الملخص — هيرد عليك قريب.',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    // إشعار للطاقم (إشعارات الإدارة): تذكرة جديدة وصلت من المساعد
    // — عشان المشرف/المالك يشوفها فوراً مش بس من عدّاد اللوحة.
    _addNotification(
      title: '🎫 تذكرة جديدة من ${me.name}',
      body: '${ticket.title} — المساعد الذكي حوّلها مع الملخص.',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      category: 'staff',
    );
    await _saveAndNotify();
    return ticket;
  }

  /// ⛔ تدفق موافقة فك الحظر (من المستخدم):
  /// 1) الـ AI يحوّل طلب فك الحظر للأدمن لازماً وما يقدرش يفك ولا يوافق.
  /// 2) الأدمن هو اللي لازم يدي الإذن الأول — من التذكرة دي أو من لوحة
  ///    التحكم (unbanUser).
  /// 3) بعد موافقة الأدمن بس يتفك الحظر، ويوصل للمستخدم إشعار
  ///    "الأدمن وافق وتم فك الحظر، تقدر تدخل دلوقتي".
  /// 4) لو الأدمن رفض (rejectBanAppeal) يفضل الحظر ويوصل للمستخدم
  ///    الرد بالرفض والسبب.
  /// الدالة دي = زر "موافقة وفك الحظر" في التذكرة: بتفك الحظر
  /// (ويتسيجل في سجل النشاط مين فك الحظر وإمتى) + بترد على التذكرة
  /// + بتقفلها.
  Future<bool> approveBanAppeal(String ticketId) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return false;
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    final owner = userById(ticket.userId);
    if (!owner.isBanned) return false;
    await unbanUser(ticket.userId);
    ticket.messages.add(TicketMessage(
      id: 'tm_appr_${DateTime.now().millisecondsSinceEpoch}',
      senderId: currentUserId,
      senderName: me.name,
      text: '✅ الأدمن وافق وتم فك الحظر، تقدر تدخل دلوقتي. أهلاً بيك تاني!',
      time: DateTime.now(),
      fromSupport: true,
    ));
    ticket.status = TicketStatus.resolved;
    _addNotification(
      title: '✅ الأدمن وافق وتم فك الحظر',
      body: 'تقدر تدخل دلوقتي — أهلاً بيك تاني في التطبيق!',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    _logActivity(
        'الموافقة على اعتراض وفك حظر', '${owner.name} — تذكرة ${ticket.title}');
    await _saveAndNotify();
    return true;
  }

  /// رفض اعتراض على الحظر: الحظر يفضل زي ما هو، والتذكرة تتقفل،
  /// ويوصل للمستخدم الرد بالرفض والسبب + إشعار.
  Future<bool> rejectBanAppeal(String ticketId, String reason) async {
    if (!canReplyToTickets(effectiveRole, activePermissions)) return false;
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    ticket.messages.add(TicketMessage(
      id: 'tm_rej_${DateTime.now().millisecondsSinceEpoch}',
      senderId: currentUserId,
      senderName: me.name,
      text: '❌ الأدمن رفض طلب فك الحظر.\nالسبب: ${reason.trim()}',
      time: DateTime.now(),
      fromSupport: true,
    ));
    ticket.status = TicketStatus.resolved;
    _addNotification(
      title: '❌ تم رفض طلب فك الحظر',
      body: reason.trim(),
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    _logActivity('رفض اعتراض على الحظر', '${ticket.userName} — $reason');
    await _saveAndNotify();
    return true;
  }

  /// الأدمن يحوّل تذكرة لشخص معيّن من الدعم: مالك أو أدمن أو مشرف.
  /// بعد التحويل: رسالة تحويل جوه التذكرة باسم اللي اتحولت له،
  /// وإشعار للمحوَّل إليه (تذكرة محوّلة إليك) + إشعار لصاحب
  /// التذكرة باسم اللي هيرّد عليه — وبيظهر له في التذكرة
  /// «جاري التحويل إلى فلان — في انتظار رده».
  Future<bool> assignTicket(String ticketId, String staffId) async {
    if (me.role != UserRole.superAdmin && me.role != UserRole.admin) {
      return false;
    }
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    final person = userById(staffId);
    if (person.role != UserRole.superAdmin &&
        person.role != UserRole.admin &&
        person.role != UserRole.moderator) {
      return false;
    }
    ticket.assignedToId = staffId;
    ticket.assignedToName = person.name;
    ticket.assignedAt = DateTime.now();
    if (ticket.status == TicketStatus.waitingAdmin) {
      ticket.status = TicketStatus.inProgress;
    }
    ticket.messages.add(TicketMessage(
      id: 'tm_tr_${DateTime.now().millisecondsSinceEpoch}',
      senderId: 'system',
      senderName: 'النظام',
      text: '🔄 تم تحويل التذكرة إلى ${person.name} — في انتظار رده ⏳',
      time: DateTime.now(),
      fromSupport: true,
    ));
    _addNotification(
      title: '🎫 تذكرة محوّلة إليك: ${ticket.title}',
      body:
          '${ticket.userName} مستني ردك — افتح التذكرة وشوف طلبه ورد عليه أو اقفلها.',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: person.id,
    );
    _addNotification(
      title: '🔄 تذكرتك اتحولت إلى ${person.name}',
      body: 'في انتظار رده — هيوصلك إشعار أول ما يرد عليك.',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    _logActivity('تحويل تذكرة', '${ticket.title} → ${person.name}');
    await _saveAndNotify();
    return true;
  }

  /// قفل تذكرة بعد الحل (الأدمن/المشرف أو صاحب التذكرة) — مع
  /// سبب اختياري بيتسجل في التذكرة وبيوصل للمستخدم مع قرار القفل.
  Future<bool> closeTicket(String ticketId, {String? reason}) async {
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    final isStaff = canReplyToTickets(effectiveRole, activePermissions);
    final isOwner = ticket.userId == currentUserId;
    if (!isStaff && !isOwner) return false;
    if (ticket.status == TicketStatus.closed) return false;
    ticket.status = TicketStatus.closed;
    final cleanReason = reason?.trim();
    if (cleanReason != null && cleanReason.isNotEmpty) {
      ticket.closeReason = cleanReason;
    }
    ticket.messages.add(TicketMessage(
      id: 'tm_cl_${DateTime.now().millisecondsSinceEpoch}',
      senderId: 'system',
      senderName: 'النظام',
      text: cleanReason != null && cleanReason.isNotEmpty
          ? '🔒 تم إغلاق التذكرة — السبب: $cleanReason'
          : '🔒 تم إغلاق التذكرة.',
      time: DateTime.now(),
      fromSupport: true,
    ));
    if (ticket.userId != currentUserId) {
      _addNotification(
        title: '🔒 تم إغلاق تذكرتك: ${ticket.title}',
        body: cleanReason != null && cleanReason.isNotEmpty
            ? 'السبب: $cleanReason'
            : 'تم إغلاق التذكرة بعد الحل.',
        kind: 'ticket',
        targetType: 'ticket',
        targetId: ticket.id,
        targetUserId: ticket.userId,
      );
    }
    _logActivity('قفل تذكرة', ticket.title);
    await _saveAndNotify();
    return true;
  }

  /// قفل/فتح الكتابة على صاحب التذكرة في التذكرة دي (للطاقم):
  /// وهو مقفول، المستخدم مش هيقدر يبعت رسايل تاني في التذكرة،
  /// بس الطاقم يقدر يرد عادي — وبيوصله إشعار بالقفل/الفتح.
  Future<bool> setTicketChatLocked(String ticketId, bool locked) async {
    if (!canReplyToTickets(effectiveRole, activePermissions)) return false;
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    if (ticket.status == TicketStatus.closed) return false;
    ticket.chatLockedForUser = locked;
    ticket.messages.add(TicketMessage(
      id: 'tm_lk_${DateTime.now().millisecondsSinceEpoch}',
      senderId: 'system',
      senderName: 'النظام',
      text: locked
          ? '🔒 الدعم قفل المحادثة — مش هتقدر تبعت رسايل تاني في التذكرة دي لحد ما الدعم يفتحها.'
          : '🔓 الدعم فتح المحادثة تاني — تقدر تبعت دلوقتي.',
      time: DateTime.now(),
      fromSupport: true,
    ));
    _addNotification(
      title: locked
          ? '🔒 الدعم قفل المحادثة في تذكرتك: ${ticket.title}'
          : '🔓 الدعم فتح المحادثة في تذكرتك: ${ticket.title}',
      body: locked
          ? 'مش هتقدر تبعت رسايل تاني في التذكرة دي لحد ما الدعم يفتحها.'
          : 'تقدر تبعت دلوقتي.',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    _logActivity(
        locked ? 'قفل محادثة تذكرة' : 'فتح محادثة تذكرة', ticket.title);
    await _saveAndNotify();
    return true;
  }

  /// رد الأدمن/المشرف على تذكرة + إشعار تلقائي لصاحب التذكرة:
  /// "فلان من الدعم موجود ورد عليك" + نص الرد — وده اللي بيفتح
  /// الباب للمستخدم يرد تاني (رسالة واحدة بس في كل مرة).
  Future<bool> replyToTicket(String ticketId, String text) async {
    if (!canReplyToTickets(effectiveRole, activePermissions)) return false;
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    if (ticket.status == TicketStatus.closed) return false;
    ticket.messages.add(TicketMessage(
      id: 'tm_${DateTime.now().millisecondsSinceEpoch}',
      senderId: currentUserId,
      senderName: me.name,
      text: text.trim(),
      time: DateTime.now(),
      fromSupport: true,
    ));
    if (ticket.status == TicketStatus.open ||
        ticket.status == TicketStatus.waitingAdmin) {
      ticket.status = TicketStatus.inProgress;
    }
    _addNotification(
      title: '✅ ${me.name} من الدعم رد عليك',
      body: text.trim(),
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    _notifyBrowser('✅ ${me.name} من الدعم رد عليك', text.trim());
    await _saveAndNotify();
    return true;
  }

  /// المستخدم يرد على تذكرته (متابعة) — رسالة واحدة بس:
  /// لو بعت رسالته ولسه مستني رد الدعم، مايقدرش يبعت تاني
  /// لحد ما حد من المشرفين/المالك يدخل ويرد عليه.
  Future<bool> replyAsUser(String ticketId, String text) async {
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    if (ticket.status == TicketStatus.closed ||
        ticket.status == TicketStatus.resolved) {
      return false;
    }
    // الدعم قفل المحادثة على المستخدم في التذكرة دي.
    if (ticket.chatLockedForUser) {
      return false;
    }
    if (ticket.userWaitsForStaffReply) {
      return false;
    }
    ticket.messages.add(TicketMessage(
      id: 'tm_${DateTime.now().millisecondsSinceEpoch}',
      senderId: currentUserId,
      senderName: me.name,
      text: text.trim(),
      time: DateTime.now(),
    ));
    // إشعار للطاقم إن المستخدم رد: للمحوَّل إليه بالذات لو
    // التذكرة متحولة لحد، وإلا لإشعارات الإدارة كلها.
    if (ticket.assignedToId != null) {
      _addNotification(
        title: '💬 ${me.name} رد على التذكرة: ${ticket.title}',
        body: text.trim(),
        kind: 'ticket',
        targetType: 'ticket',
        targetId: ticket.id,
        targetUserId: ticket.assignedToId,
      );
    } else {
      _addNotification(
        title: '💬 ${me.name} رد على التذكرة: ${ticket.title}',
        body: text.trim(),
        kind: 'ticket',
        targetType: 'ticket',
        targetId: ticket.id,
        category: 'staff',
      );
    }
    await _saveAndNotify();
    return true;
  }

/// تغيير حالة تذكرة (مفتوحة/قيد المعالجة/مقفولة) من لوحة الأدمن.
  Future<void> changeTicketStatus(String ticketId, TicketStatus status) async {
    final ticket = tickets.firstWhere((t) => t.id == ticketId);
    ticket.status = status;
    await _saveAndNotify();
  }

  // ================= إشعارات =================

/// الدالة المركزية لإنشاء أي إشعار داخلي — كل الإشعارات
/// في التطبيق بتعدّي من هنا.
/// بتطبّق قواعد القفل: لو المستخدم قافل الإشعارات من حسابه،
/// أو الأدمن قافلها عن الكل أو عن المستهدف بالذات، الإشعار
/// مبيتخزنش أصلاً. بس الإشعار الإجباري (isForced) وإشعارات
/// الإدارة (category = staff) بيعدّوا أي قفل — الإجباري
/// لازم يوصل، وإشعارات الإدارة دي شغل الطاقم مش إشعارات عادية.
  void _addNotification({
    required String title,
    required String body,
    String kind = 'message',
    String? targetType,
    String? targetId,
    String? targetUserId, // null = الإشعار للكل
    bool isForced = false, // إجباري: يظهر في نص الشاشة فوق أي حاجة
    String category =
        'personal', // 'personal' = إشعاراتي | 'staff' = إشعارات الإدارة
  }) {
    // الإشعار الإجباري بيوصل حتى لو المستخدم قافل الإشعارات.
    // ملاحظة: المفتاح ده مفتاح المستخدم الحالي على جهازه، فإشعار
    // موجّه لمستخدم تاني بالذات (زي إشعار شارة) مبيتأثرش بيه —
    // اللي بيحكم عليه هو كتم الإشعارات بتاع المستهدف نفسه تحت.
    final forSomeoneElse =
        targetUserId != null && targetUserId != currentUserId;
    if (!notificationsEnabled && !isForced && !forSomeoneElse) {
      return; // المستخدم قافل الإشعارات من "حسابي"
    }
    // قفل الأدمن: عن الكل، أو عن الشخص المستهدف بالذات —
    // لكن إشعارات الإدارة (للبلاغات والتذاكر والطلبات) بتوصل
    // للطاقم دايماً، لأنها شغلهم مش إشعارات عادية.
    if (category != 'staff' && !isForced) {
      if (adminNotificationsOff) return;
      if (targetUserId != null) {
        final target = users.where((u) => u.id == targetUserId).firstOrNull;
        if (target != null && target.notificationsMuted) return;
      }
    }
    notifications.insert(
      0,
      AppNotification(
        // معرّف فريد حتى لو اتبعت كذا إشعار في نفس اللحظة:
        // رقم متسلسل مع الوقت (قبل كده كان الوقت بس، فإشعارين
        // في نفس الميلي ثانية كانوا بياخدوا نفس المعرّف،
        // والضغطة على واحد منهم كانت بتعلّم التاني كمقروء).
        id: 'n_${DateTime.now().millisecondsSinceEpoch}_$_notificationSeq',
        title: title,
        body: body,
        time: DateTime.now(),
        kind: kind,
        targetType: targetType,
        targetId: targetId,
        targetUserId: targetUserId,
        isForced: isForced,
        category: category,
      ),
    );
    _notificationSeq++;
  }

  /// تعليم إشعار واحد كمقروء (لما المستخدم يضغط عليه ويروح لمكانه).
  Future<void> markNotificationRead(String id) async {
    for (final n in notifications) {
      if (n.id == id) n.isRead = true;
    }
    await _saveAndNotify();
  }

/// تعليم كل إشعاراتي الشخصية كمقروءة (زرار «قراءة الكل»).
  Future<void> markAllNotificationsRead() async {
    for (final n in notificationsForMe) {
      n.isRead = true;
    }
    await _saveAndNotify();
  }

  /// تعليم كل إشعارات التطبيق كمقروءة (زرار «قراءة الكل» في تبويب
  /// إشعارات لوحة الأدمن — التبويب بيعرض كل الإشعارات مش الشخصية بس،
  /// فالزرار القديم كان بيعلم الشخصية بس والعداد بيفضل > 0).
  Future<void> markAllAdminNotificationsRead() async {
    for (final n in notifications) {
      n.isRead = true;
    }
    await _saveAndNotify();
  }

  /// تعليم كل إشعارات الإدارة كمقروءة (تبويب الطاقم).
  Future<void> markAllStaffNotificationsRead() async {
    for (final n in staffNotificationsForMe) {
      n.isRead = true;
    }
    await _saveAndNotify();
  }

/// مسح إشعاراتي الشخصية بس — إشعارات الإدارة مبتتمسحش
/// من هنا، ليها حذفها من لوحة الأدمن.
  Future<void> clearNotifications() async {
    // مسح إشعاراتي الشخصية بس — إشعارات الإدارة ليها حذفها من لوحة الأدمن.
    notifications.removeWhere((n) =>
        n.category != 'staff' &&
        (n.targetUserId == null || n.targetUserId == currentUserId));
    await _saveAndNotify();
  }

  // ================= إشعارات الأدمن (من لوحة التحكم) =================

  /// المالك يخفي مظهره الفخم (أو يظهره تاني) — سوبر أدمن بس.
  /// لما يتخفي: إطاره الذهبي والتاج والـ 👑 بيختفوا من كل مكان
  /// (قوائم المستخدمين، المحادثات، البروفايل، رسايله) وبيبان مستخدم عادي.
  Future<void> setHideLuxuryLook(bool value) async {
    if (me.role != UserRole.superAdmin) return;
    me.hideLuxuryLook = value;
    _logActivity(
      value ? 'خفى مظهره الفخم' : 'أظهر مظهره الفخم',
      me.name,
    );
    await _saveAndNotify();
  }

  /// الأدمن الرئيسي يخفي نفسه من قائمة المستخدمين (أو يظهر تاني).
  /// الإخفاء بيأثر على القوائم بس (كل المستخدمين/الاقتراحات/محادثة
  /// جديدة) — رسايله ومحادثاته بتفضل ظاهرة عادي، وطاقم الإدارة
  /// بيفضل شايفه بعلامة «مخفي».
  Future<void> setHideFromUsers(bool value) async {
    if (me.role != UserRole.superAdmin) return;
    me.isHiddenFromUsers = value;
    _logActivity(
      value ? 'أخفى نفسه من قائمة المستخدمين' : 'أظهر نفسه في قائمة المستخدمين',
      me.name,
    );
    await _saveAndNotify();
  }

  /// حذف إشعار واحد من التطبيق (أدمن/رئيسي بس — المشرف يشوف بس).
  Future<bool> adminDeleteNotification(String id) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return false;
    final before = notifications.length;
    notifications.removeWhere((n) => n.id == id);
    if (notifications.length == before) return false;
    _logActivity('حذف إشعار', id);
    await _saveAndNotify();
    return true;
  }

  /// حذف كل الإشعارات دفعة واحدة (أدمن/رئيسي بس).
  Future<bool> adminClearAllNotifications() async {
    if (!canBroadcast(effectiveRole, activePermissions)) return false;
    notifications.clear();
    _logActivity('حذف كل الإشعارات', 'مسح جماعي من لوحة الأدمن');
    await _saveAndNotify();
    return true;
  }

  /// قفل الإشعارات عن مستخدم معيّن (أو فتحها تاني) — أدمن/رئيسي بس.
  /// المقفول عنه مبيوصلوش أي إشعار جديد (غير الإجباري) ومبيشوفش
  /// اللي عنده غير الإجباري.
  Future<bool> setUserNotificationsMuted(String userId, bool muted) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return false;
    final u = users.where((x) => x.id == userId).firstOrNull;
    if (u == null) return false;
    u.notificationsMuted = muted;
    _logActivity(
      muted ? 'قفل الإشعارات عن مستخدم' : 'فتح الإشعارات لمستخدم',
      u.name,
    );
    await _saveAndNotify();
    return true;
  }

  /// قفل الإشعارات عن كل المستخدمين (أو فتحها تاني) — أدمن/رئيسي بس.
  /// الإشعار الإجباري بيعدّي القفل ده دايماً.
  Future<bool> setAdminNotificationsOff(bool value) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return false;
    adminNotificationsOff = value;
    _logActivity(
      value ? 'قفل الإشعارات عن كل المستخدمين' : 'فتح الإشعارات لكل المستخدمين',
      me.name,
    );
    await _saveAndNotify();
    return true;
  }

  /// حل المشكلة المرتبطة بإشعار (لو الإشعار عن تذكرة دعم):
  /// التذكرة بتتحول لـ «تم الحل ✅» وبتتسجل في سجل النشاط.
  Future<bool> resolveNotificationTicket(String notificationId) async {
    if (!canReplyToTickets(effectiveRole, activePermissions)) return false;
    final nIdx = notifications.indexWhere((n) => n.id == notificationId);
    if (nIdx == -1) return false;
    final n = notifications[nIdx];
    if (n.targetType != 'ticket' || n.targetId == null) return false;
    final tIdx = tickets.indexWhere((t) => t.id == n.targetId);
    if (tIdx == -1) return false;
    if (tickets[tIdx].status == TicketStatus.resolved ||
        tickets[tIdx].status == TicketStatus.closed) {
      return false;
    }
    tickets[tIdx].status = TicketStatus.resolved;
    _logActivity('حل مشكلة من الإشعارات', tickets[tIdx].title);
    await _saveAndNotify();
    return true;
  }

  // ================= إدارة المستخدمين (أدمن) =================

  /// ترقية مستخدم لأدمن/مشرف أو سحب الصلاحيات منه — الأدمن الرئيسي بس.
  /// مستحيل تغيير دور الأدمن الرئيسي نفسه أو سحب صلاحياته.
  /// كل تغيير بيتسجل في سجل النشاط (مين رقّى مين ومين شال من مين وإمتى).
  Future<bool> setUserRole(String userId, UserRole role) async {
    if (!canManageRoles(me.role)) return false;
    final target = userById(userId);
    if (target.role == UserRole.superAdmin) return false; // محمي نهائياً
    if (role == UserRole.superAdmin) return false; // مينفعش حد يترقّى لمالك — المالك واحد بس
    if (target.role == role) return false;
    final oldLabel = roleLabel(target.role);
    final newLabel = roleLabel(role);
    target.role = role;
    final action = role == UserRole.user
        ? 'سحب صلاحيات'
        : (oldLabel == 'مستخدم عادي' ? 'ترقية مستخدم' : 'تغيير دور');
    _logActivity(
      action,
      '${me.name} غيّر دور ${target.name} من "$oldLabel" إلى "$newLabel"',
    );
    await _saveAndNotify();
    return true;
  }

  /// منح/سحب إذن فتح لوحة التحكم لمودريتور معيّن — المالك بس.
  /// من غير الإذن ده المودريتور ممنوع من اللوحة تماماً (واجهة + قواعد).
  Future<bool> setPanelAccess(String userId, bool value) async {
    if (me.role != UserRole.superAdmin) return false;
    final target = userById(userId);
    if (target.role != UserRole.moderator) return false;
    if (target.panelAccess == value) return false;
    target.panelAccess = value;
    _logActivity(
      value ? 'منح إذن اللوحة' : 'سحب إذن اللوحة',
      '${me.name} ${value ? 'سمح' : 'منع'} لـ ${target.name} يفتح لوحة التحكم',
    );
    await _saveAndNotify();
    return true;
  }

  /// منح/سحب صلاحية فردية لمودريتور معيّن — المالك بس.
  /// [permission] من: banUsers (حظر/بلوك)، deleteAnyMessage (حذف
  /// رسايل)، muteUsers (كتم)، manageReports (بلاغات)، replyTickets
  /// (تذاكر). أي صلاحية تانية مرفوضة للمودريتور.
  static const List<String> modGrantablePermissions = [
    Permissions.banUsers,
    Permissions.deleteAnyMessage,
    Permissions.muteUsers,
    Permissions.manageReports,
    Permissions.replyTickets,
  ];

  Future<bool> setModeratorPermission(
      String userId, String permission, bool value) async {
    if (me.role != UserRole.superAdmin) return false;
    if (!modGrantablePermissions.contains(permission)) return false;
    final target = userById(userId);
    if (target.role != UserRole.moderator) return false;
    if ((target.modPermissions[permission] ?? false) == value) {
      return false;
    }
    target.modPermissions[permission] = value;
    _logActivity(
      value ? 'منح صلاحية مودريتور' : 'سحب صلاحية مودريتور',
      '${me.name} ${value ? 'منح' : 'سحب'} صلاحية '
      '"${Permissions.arabicNames[permission] ?? permission}" '
      'لـ ${target.name}',
    );
    await _saveAndNotify();
    return true;
  }

  /// تعديل صلاحية معينة لدور معين (مصفوفة الصلاحيات) — الأدمن الرئيسي بس.
  /// ملاحظة: صلاحية manageRoles (الترقيات) مقفولة على الأدمن الرئيسي دايماً
  /// ومش بتتعدل من المصفوفة.
  Future<bool> updateRolePermission(
      UserRole role, String permission, bool value) async {
    if (me.role != UserRole.superAdmin) return false;
    if (role == UserRole.superAdmin || role == UserRole.user) return false;
    // صف المودريتور مبيحكمش حاجة دلوقتي — صلاحيات المودريتور
    // فردية من سجله (setModeratorPermission)، فتعديل الصف مرفوض.
    if (role == UserRole.moderator) return false;
    if (permission == Permissions.manageRoles) return false;
    rolePermissions[role.name]?[permission] = value;
    _logActivity(
      'تعديل صلاحيات دور',
      '${me.name} عدّل صلاحية "$permission" لدور ${roleLabel(role)} إلى ${value ? 'مفعّلة' : 'مقفولة'}',
    );
    await _saveAndNotify();
    return true;
  }

/// تبديل حظر الإرسال لمستخدم (من لوحة الأدمن): الممنوع
/// من الإرسال بيدخل التطبيق عادي بس أي رسالة يبعتها بتتمنع.
  Future<void> toggleUserBlocked(String userId) async {
    // الحظر/البلوك صلاحية فردية (banUsers) — مش تحكم عام.
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    user.isBlocked = !user.isBlocked;
    await _saveAndNotify();
  }

/// كتم مستخدم — رسايله بتوصل من غير إشعار عند المستلم.
  Future<void> toggleUserMuted(String userId) async {
    // الكتم صلاحية فردية (muteUsers) — مش تحكم عام.
    if (!canMuteUsers(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    user.isMuted = !user.isMuted;
    await _saveAndNotify();
  }

/// حذف مستخدم نهائياً من لوحة الأدمن — المالك محمي ومينفعش
/// يتحذف، والحساب التجريبي «أنا» محمي برضه. الحذف بيشيله
/// من كل المجموعات والمحادثات الفردية معاه ومن تذاكره.
  Future<void> deleteUser(String userId) async {
    if (!canControlUsers(effectiveRole, activePermissions)) return;
    final target = userById(userId);
    if (target.role == UserRole.superAdmin) return; // الأدمن الرئيسي محمي
    if (userId == AppConstants.meId) return; // الحساب التجريبي "أنا" محمي من الحذف
    users.removeWhere((u) => u.id == userId);
    // شيله من كل المجموعات والمحادثات الفردية معاه.
    conversations.removeWhere(
      (c) => !c.isGroup && c.memberIds.contains(userId),
    );
    for (final conv in conversations) {
      conv.memberIds.remove(userId);
    }
    tickets.removeWhere((t) => t.userId == userId);
    // حذف مباشر من السحابة (pushDiff مبيحذفش هويات أبداً من
    // 1.5.3+43 — فالحذف الإداري لازم يكون صريح، وإلا المستخدم
    // هيرجع يظهر بعد أول تحميل).
    if (CloudSync.enabled) {
      for (final coll in const ['users', 'publicProfiles', 'userAccess']) {
        try {
          await FirebaseBackend.deleteDoc(coll, userId);
        } catch (_) {}
      }
    }
    await _saveAndNotify();
  }

/// فتح/قفل ميزة لمستخدم معيّن من لوحة الأدمن — وبيوصله
/// إشعار بالتغيير (اتفتحت لك ميزة كذا / اتقفلت).
  Future<void> setUserFeature(String userId, String feature, bool value) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    if (user.features[feature] == value) return;
    user.features[feature] = value;
    // الحفظ أولاً — لو الإشعار أو السجل رمى استثناء لأي سبب،
    // القيمة تفضل محفوظة والمفتاح ما يرجعش مقفول تاني (عطل
    // بلّغ عنه المستخدم: استثناء في الكونسول + رجوع المفتاح).
    await _saveAndNotify();
    try {
      _notifyFeatureChange(
        feature: feature,
        opened: value,
        userName: user.name,
        userId: user.id,
      );
      _logActivity(
        value ? 'فتح ميزة' : 'قفل ميزة',
        '${user.name}: ${AppConstants.featureNames[feature] ?? feature}',
      );
    } catch (_) {
      // الإشعار/السجل إضافات — مش بيأثروا على الميزة نفسها.
    }
    await _saveAndNotify();
  }

  /// طلب تفعيل ميزة مقفولة — بيرجع:
  /// 'ok' (اتبعت) | 'already' (فيه طلب معلّق لنفس الميزة) |
  /// 'enabled' (الميزة مفعّلة عندك أصلاً).
  /// الطلب بيعمل تذكرة دعم مرتبطة بيه (نوعها «طلب ميزة») فيها
  /// رسالة توضيحية كاملة — فالأدمن يشوفها في لوحة التحكم ← الدعم
  /// ويرد عليها من التذكرة نفسها أو من المزايا، والقرار بيتسجل
  /// في الطلب والتذكرة معاً وبيوصل للمستخدم في الإشعارات.
  Future<String> requestFeature(String feature) async {
    if (hasFeature(me, feature)) return 'enabled';
    if (pendingFeatureRequestFor(feature) != null) return 'already';
    final featureName = AppConstants.featureNames[feature] ?? feature;
    final featureDesc = AppConstants.featureDescriptions[feature] ?? '';
    final req = FeatureRequest(
      id: 'fr_${DateTime.now().millisecondsSinceEpoch}',
      userId: currentUserId,
      userName: me.name,
      feature: feature,
      createdAt: DateTime.now(),
    );
    featureRequests.insert(0, req);
    final ticket = SupportTicket(
      id: 't_${DateTime.now().millisecondsSinceEpoch}',
      userId: currentUserId,
      userName: me.name,
      title: 'طلب تفعيل ميزة: $featureName',
      category: 'طلب ميزة',
      createdAt: DateTime.now(),
      isPriority: hasPrioritySupport,
      featureRequestId: req.id,
      messages: [
        TicketMessage(
          id: 'tm_${DateTime.now().millisecondsSinceEpoch}',
          senderId: currentUserId,
          senderName: me.name,
          text: 'طلب ${me.name} تفعيل ميزة "$featureName"'
              '${featureDesc.isNotEmpty ? ' — $featureDesc' : ''}. '
              'الميزة دي مقفولة عنده حالياً، وطلبها من شاشة «المزايا 🔓». '
              'الرد عليه بيكون من هنا أو من لوحة الأدمن ← المزايا '
              '(موافقة / رفض مع سبب / تجاهل).',
          time: DateTime.now(),
        ),
      ],
    );
    tickets.insert(0, ticket);
    req.ticketId = ticket.id;
    // إيصال للمستخدم (بيوصله الرد على التذكرة دي).
    _addNotification(
      title: 'تم استلام طلبك',
      body: 'طلب تفعيل ميزة "$featureName" وصل للدعم — هنرد عليك قريب.',
      kind: 'ticket',
      targetType: 'ticket',
      targetId: ticket.id,
      targetUserId: ticket.userId,
    );
    // إشعار للطاقم بيفتح التذكرة على طول (فيها تفاصيل الطلب وزر القرار).
    _addNotification(
      title: '📥 طلب تفعيل ميزة: $featureName',
      body:
          '${me.name} طلب تفعيل ميزة "$featureName" — اضغط عشان تشوف التفاصيل وترد عليه.',
      kind: 'feature',
      targetType: 'ticket',
      targetId: ticket.id,
      category: 'staff',
    );
    _logActivity(
      'طلب تفعيل ميزة',
      '${me.name}: $featureName',
    );
    await _saveAndNotify();
    return 'ok';
  }

  /// طلب معلّق لنفس الميزة (لو فيه) — عشان نمنع الطلب المكرر
  /// ونوضّح للمستخدم إنه مستني رد الأدمن على طلبه.
  FeatureRequest? pendingFeatureRequestFor(String feature) {
    for (final r in featureRequests) {
      if (r.userId == currentUserId &&
          r.feature == feature &&
          r.status == 'pending') {
        return r;
      }
    }
    return null;
  }

  /// أحدث طلب للميزة دي (أي حالة) — عشان شاشة «المزايا 🔓» توضّح
  /// للمستخدم رد الأدمن على طلبه (موافقة/رفض/تجاهل + السبب).
  FeatureRequest? latestFeatureRequestFor(String feature) {
    for (final r in featureRequests) {
      if (r.userId == currentUserId && r.feature == feature) return r;
    }
    return null;
  }

  /// طلب ميزة بالمعرّف (للتنقل من الإشعارات ومن التذاكر).
  FeatureRequest? featureRequestById(String id) {
    for (final r in featureRequests) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// رد الأدمن على طلب تفعيل ميزة — أدمن/رئيسي بس.
  /// [approve]: موافقة ومنح الميزة. [ignore]: تجاهل الطلب من غير
  /// منح ولا رفض قاطع. من غير الاتنين = رفض.
  /// [reason]: سبب القرار — بيظهر للمستخدم في الإشعار وفي شاشة
  /// «المزايا 🔓» وفي التذكرة المرتبطة. الموافقة بتمنح الميزة
  /// مباشرة (من غير إشعار تفعيل تاني) وبتقفل التذكرة المرتبطة
  /// برسالة من الدعم فيها القرار والسبب. المستخدم بيوصله إشعار
  /// قرار واحد بس، بضغطة عليه يروح لشاشة «المزايا 🔓».
  Future<bool> decideFeatureRequest(
    String id, {
    bool approve = false,
    bool ignore = false,
    String reason = '',
  }) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return false;
    final idx = featureRequests.indexWhere((r) => r.id == id);
    if (idx == -1) return false;
    final req = featureRequests[idx];
    if (req.status != 'pending') return false;
    final featureName = AppConstants.featureNames[req.feature] ?? req.feature;
    final cleanReason = reason.trim();
    req.status = approve
        ? 'approved'
        : ignore
            ? 'ignored'
            : 'rejected';
    req.decidedAt = DateTime.now();
    req.adminReply = cleanReason.isEmpty ? null : cleanReason;
    if (approve) {
      // منح مباشر (من غير setUserFeature) عشان المستخدم يوصله
      // إشعار قرار واحد بس مش إشعارين.
      final user = userById(req.userId);
      user.features[req.feature] = true;
    }
    final decisionTitle = approve
        ? '✅ الأدمن وافق على طلب ميزة: $featureName'
        : ignore
            ? '⏭️ الأدمن تجاهل طلب ميزة: $featureName'
            : '❌ الأدمن رفض طلب ميزة: $featureName';
    final decisionBody = approve
        ? 'اتفتحت لك ميزة "$featureName" 🎉'
            '${cleanReason.isNotEmpty ? ' — $cleanReason' : ''}'
        : ignore
            ? 'طلبك لتفعيل ميزة "$featureName" اتجاهل'
                '${cleanReason.isNotEmpty ? ' — السبب: $cleanReason' : ''}.'
            : 'طلبك لتفعيل ميزة "$featureName" اترفض'
                '${cleanReason.isNotEmpty ? ' — السبب: $cleanReason' : ' — لو محتاجها ضروري كلّم الأدمن.'}';
    _addNotification(
      title: decisionTitle,
      body: decisionBody,
      kind: 'feature',
      targetType: 'feature',
      targetId: req.id,
      targetUserId: req.userId,
    );
    _notifyBrowser(decisionTitle, decisionBody);
    // التذكرة المرتبطة: تتقفل برسالة من الدعم فيها القرار والسبب.
    if (req.ticketId != null) {
      final ticket =
          tickets.where((t) => t.id == req.ticketId).firstOrNull;
      if (ticket != null &&
          ticket.status != TicketStatus.resolved &&
          ticket.status != TicketStatus.closed) {
        ticket.messages.add(TicketMessage(
          id: 'tm_${DateTime.now().millisecondsSinceEpoch}',
          senderId: currentUserId,
          senderName: me.name,
          text: approve
              ? '✅ وافق الأدمن على طلب تفعيل ميزة "$featureName" — الميزة اتفتحت لك.'
                  '${cleanReason.isNotEmpty ? ' ($cleanReason)' : ''}'
              : ignore
                  ? '⏭️ تجاهل الأدمن طلب تفعيل ميزة "$featureName"'
                      '${cleanReason.isNotEmpty ? ' — السبب: $cleanReason' : ''}.'
                  : '❌ رفض الأدمن طلب تفعيل ميزة "$featureName"'
                      '${cleanReason.isNotEmpty ? ' — السبب: $cleanReason' : ''}.',
          time: DateTime.now(),
          fromSupport: true,
        ));
        ticket.status = TicketStatus.resolved;
      }
    }
    _logActivity(
      approve
          ? 'وافق على طلب ميزة'
          : ignore
              ? 'تجاهل طلب ميزة'
              : 'رفض طلب ميزة',
      '${req.userName}: $featureName'
      '${cleanReason.isNotEmpty ? ' — $cleanReason' : ''}',
    );
    await _saveAndNotify();
    return true;
  }

/// فتح/قفل ميزة على مستوى التطبيق كله — بتتقفّل على
/// الكل حتى لو مفتوحة لشخص أو من شارة (المفتاح العام).
  Future<void> setGlobalFeature(String feature, bool value) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return;
    if (globalFeatures[feature] == value) return;
    globalFeatures[feature] = value;
    _notifyFeatureChange(feature: feature, opened: value);
    await _saveAndNotify();
  }

  // ================= الحظر الكامل (منع الوصول) =================

  /// حظر مستخدم حظر كامل: دائم (durationDays = null) أو مؤقت بعدد أيام.
  /// المحظور ما يقدرش يدخل التطبيق أصلاً وبيشوف شاشة "تم حظرك" بالسبب.
  /// أنواع الحظر (3 أنواع):
  /// 1) حظر مؤقت بوقت معين (ساعات/أيام) — بيفك لوحده بعد انتهاء المدة،
  ///    والمحظور يقدر يتواصل مع الدعم للاعتراض (إلا لو blockSupport).
  /// 2) حظر نهائي على الحساب (durationDays و durationHours == null) —
  ///    الحساب يتقفل نهائياً لحد ما الأدمن يفكه يدوياً، والمحظور يقدر
  ///    يعترض عند الدعم (إلا لو blockSupport).
  /// 3) حظر شامل على الجهاز — شوف banDevice (التطبيق نفسه ما يتفتحش).
  /// [blockSupport]: خيار إضافي مع كل حظر — الأدمن يقدر يقفل على
  /// المحظور التواصل مع الدعم تماماً (ما يعرفش يكلّم الدعم ولا يبعت
  /// اعتراض) أو يسيبه مفتوح.
  Future<void> banUser(
    String userId, {
    required String reason,
    int? durationDays,
    int? durationHours,
    bool blockSupport = false,
  }) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    if (user.role == UserRole.superAdmin) return; // الأدمن الرئيسي محمي
    if (userId == AppConstants.meId) return; // ما ينفعش تحظر نفسك
    final until = durationDays == null && durationHours == null
        ? null
        : DateTime.now().add(Duration(
            days: durationDays ?? 0,
            hours: durationHours ?? 0,
          ));
    user.isBanned = true;
    user.banReason = reason.trim();
    user.banUntil = until;
    user.supportBlocked = blockSupport;
    // اقفل أي سجل حظر قديم ساري لنفس المستخدم، وسجّل الجديد.
    for (final record in banRecords.where((r) => r.userId == userId)) {
      record.isActive = false;
    }
    banRecords.insert(
      0,
      BanRecord(
        id: 'b_${DateTime.now().millisecondsSinceEpoch}',
        userId: userId,
        userName: user.name,
        reason: reason.trim(),
        bannedAt: DateTime.now(),
        bannedUntil: until,
        bannedBy: me.name,
        isActive: true,
      ),
    );
    _logActivity(
      'حظر كامل',
      '${user.name}: $reason (${until == null ? 'دائم' : 'مؤقت'})'
          '${blockSupport ? ' — الدعم مقفول عليه' : ''}',
    );
    await _saveAndNotify();
  }

  /// تبديل قفل الدعم على مستخدم محظور (يقدر يعترض أو لا) — من لوحة الأدمن.
  Future<void> setSupportBlocked(String userId, bool blocked) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    user.supportBlocked = blocked;
    _logActivity(
      blocked ? 'قفل الدعم على محظور' : 'فتح الدعم لمحظور',
      user.name,
    );
    await _saveAndNotify();
  }

  /// النوع التالت — حظر شامل على الجهاز: التطبيق نفسه ما يتفتحش
  /// عند المستخدم أبداً، كل مرة يفتح يظهر له رسالة حظر والتطبيق
  /// يتقفل، وما يقدرش يعمل حساب جديد من نفس الجهاز (الحظر على
  /// الجهاز مش على الحساب بس — عبر معرّف الجهاز المحلي المحفوظ).
  /// ملاحظة: الحظر الشامل الحقيقي عبر إعادة التثبيت أو جهاز جديد
  /// هيحتاج سيرفر بعدين.
  /// النوع التالت — حظر شامل على جهاز مستخدم معيّن (بصمة الجهاز):
  /// الأدمن بيختار المستخدم، وبنحظر آخر جهاز دخل منه — الجهاز ده
  /// ما يقدرش يفتح التطبيق تاني ولا يعمل حساب جديد، حتى لو غيّر
  /// الحساب. السبب بيظهر في شاشة الحظر.
  /// بيرجع: 'ok' أو 'forbidden' أو 'self' أو 'admin' أو 'already'.
  Future<String> banDeviceForUser({
    required String userId,
    required String reason,
    int? durationDays,
    int? durationHours,
  }) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return 'forbidden';
    final user = userById(userId);
    if (userId == currentUserId) return 'self';
    if (user.role == UserRole.superAdmin) return 'admin';
    // بصمة الجهاز اللي هيتحظر: آخر جهاز دخل منه المستخدم،
    // ولو لسه ما دخلش من أي جهاز يبقى الجهاز الحالي
    // (في النسخة المحلية كل المستخدمين على نفس الجهاز).
    final targetDeviceId =
        (user.lastDeviceId == null || user.lastDeviceId!.isEmpty)
            ? deviceId
            : user.lastDeviceId!;
    if (deviceBans
        .any((b) => b.deviceId == targetDeviceId && b.isActive)) {
      return 'already';
    }
    final until = durationDays == null && durationHours == null
        ? null
        : DateTime.now().add(Duration(
            days: durationDays ?? 0,
            hours: durationHours ?? 0,
          ));
    deviceBans.insert(
      0,
      DeviceBan(
        id: 'db_${DateTime.now().millisecondsSinceEpoch}',
        deviceId: targetDeviceId,
        userId: userId,
        userName: user.name,
        reason: reason.trim(),
        bannedUntil: until,
        bannedBy: me.name,
      ),
    );
    _logActivity(
      'حظر جهاز شامل',
      '${user.name}: $reason (${until == null ? 'دائم' : 'مؤقت'}) — الجهاز $targetDeviceId',
    );
    await _saveAndNotify();
    return 'ok';
  }

  /// حظر الجهاز الحالي مباشرة (من بطاقة "حظر الجهاز الشامل" في لوحة الأدمن).
  /// بترجع 'ok' لو اتنفذ، 'already' لو الجهاز محظور أصلاً،
  /// 'forbidden' لو اللي داخل مش مسموح له يحظر.
  /// ⚠️ انتبه: ده الجهاز اللي اللوحة مفتوحة عليه — الحظر هيقفل
  /// التطبيق على الأدمن نفسه فوراً، فلازم تأكيد في الواجهة قبلها.
  Future<String> banDevice({
    required String reason,
    int? durationDays,
    int? durationHours,
  }) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return 'forbidden';
    if (deviceBans.any((b) => b.deviceId == deviceId && b.isActive)) {
      return 'already';
    }
    final until = durationDays == null && durationHours == null
        ? null
        : DateTime.now().add(Duration(
            days: durationDays ?? 0,
            hours: durationHours ?? 0,
          ));
    deviceBans.insert(
      0,
      DeviceBan(
        id: 'db_${DateTime.now().millisecondsSinceEpoch}',
        deviceId: deviceId,
        userName: 'هذا الجهاز',
        reason: reason.trim(),
        bannedUntil: until,
        bannedBy: me.name,
      ),
    );
    _logActivity(
      'حظر جهاز شامل',
      '$reason (${until == null ? 'دائم' : 'مؤقت'}) — الجهاز $deviceId',
    );
    await _saveAndNotify();
    return 'ok';
  }

  /// فك حظر جهاز معيّن من القائمة (بالمعرّف).
  Future<bool> unbanDeviceById(String banId) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return false;
    final ban = deviceBans.where((b) => b.id == banId).firstOrNull;
    if (ban == null) return false;
    deviceBans.remove(ban);
    _logActivity('فك حظر جهاز', '${ban.userName} — ${ban.reason}');
    await _saveAndNotify();
    return true;
  }

  /// فك حظر الجهاز الحالي (من لوحة الأدمن).
  Future<void> unbanDevice() async {
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    deviceBans.removeWhere((b) => b.deviceId == deviceId);
    _logActivity('فك حظر جهاز', deviceId);
    await _saveAndNotify();
  }

  /// فك الحظر في أي وقت.
  Future<void> unbanUser(String userId) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    user.isBanned = false;
    user.banReason = null;
    user.banUntil = null;
    for (final record in banRecords.where((r) => r.userId == userId)) {
      if (record.isActive) {
        record.isActive = false;
        record.unbannedAt = DateTime.now();
      }
    }
    _logActivity('فك حظر', user.name);
    // إشعار للمستخدم: الأدمن وافق وتم فك الحظر، تقدر تدخل دلوقتي.
    _addNotification(
      title: '✅ الأدمن وافق وتم فك الحظر',
      body: 'تقدر تدخل دلوقتي — أهلاً بيك تاني في التطبيق!',
      kind: 'system',
      targetUserId: userId,
    );
    await _saveAndNotify();
  }

  /// فك تلقائي لحظر الجهاز المؤقت اللي مدته خلصت.
  /// بيرجع true لو فك حظر (عشان المؤقت يعمل notifyListeners).
  bool _expireDeviceBan() {
    final before = deviceBans.length;
    deviceBans.removeWhere((b) => !b.isActive);
    return deviceBans.length != before;
  }

  /// فك تلقائي للحظر المؤقت اللي مدته خلصت (بيتنادى عند كل تحميل
  /// وعند كل فحص دوري). بيرجع true لو فك حظر حد — عشان المؤقت
  /// يبعت notifyListeners فترجع شاشة المستخدم للشات فوراً.
  /// الحظر الدائم (banUntil == null) بيفضل لحد ما الأدمن يفكه يدوياً.
  bool _expireBans() {
    final now = DateTime.now();
    var changed = false;
    for (final user in users) {
      if (user.isBanned &&
          user.banUntil != null &&
          now.isAfter(user.banUntil!)) {
        final until = user.banUntil;
        user.isBanned = false;
        user.banReason = null;
        user.banUntil = null;
        for (final record in banRecords.where((r) => r.userId == user.id)) {
          if (record.isActive) {
            record.isActive = false;
            record.unbannedAt = until;
          }
        }
        changed = true;
      }
    }
    return changed;
  }

  // ================= الكلمات المحظورة =================

/// إضافة كلمة لقائمة الكلمات المحظورة — أي رسالة فيها
/// كلمة من القائمة دي بتتمنع عند الإرسال.
  Future<void> addBlockedWord(String word) async {
    final w = word.trim();
    if (w.isEmpty || blockedWords.contains(w)) return;
    blockedWords.add(w);
    await _saveAndNotify();
  }

/// حذف كلمة من قائمة الكلمات المحظورة.
  Future<void> removeBlockedWord(String word) async {
    blockedWords.remove(word);
    await _saveAndNotify();
  }

  // ================= إعدادات وكلمة سر الأدمن =================


  /// هل المستخدم الحالي مسموح له يدخل لوحة التحكم؟
  /// (المالك والأدمن المعيّن بالدور؛ المودريتور لازم المالك يكون
  /// مدّيه إذن فتح اللوحة (panelAccess) — ممنوع منها افتراضياً.
  /// المستخدم العادي مرفوض تماماً.)
  bool get canAccessAdminPanel =>
      me.role == UserRole.superAdmin ||
      me.role == UserRole.admin ||
      (me.role == UserRole.moderator && me.panelAccess) ||
      isGrantSession;

  /// هل المستخدم الحالي عنده الصلاحية دي؟ (للواجهة: إظهار/إخفاء
  /// أزرار وتبويبات حسب صلاحيات المودريتور الفردية.)
  bool hasPerm(String permission) =>
      hasPermission(effectiveRole, permission, activePermissions);

  /// تسجيل محاولة دخول غير مصرحة للوحة التحكم في سجل النشاط:
  /// مين حاول وإمتى — بتتنادى لما حساب غير أدمن يحاول يفتح الأدمن.
  void logUnauthorizedAdminAttempt() {
    _logActivity(
      '⛔ محاولة دخول غير مصرحة للوحة التحكم',
      '${me.name} (@${me.username}) — دور: ${roleLabel(me.role)}',
    );
    _save();
  }

  // ================= الأرشيف: بحث وفلترة وتصدير =================

  /// كل رسائل التطبيق مفلترة (للأرشيف في لوحة الأدمن).
  List<ChatMessage> archiveMessages({
    String? senderId,
    String? conversationId,
    MessageType? type,
    DateTime? from,
    DateTime? to,
    String? query,
  }) {
    return filterArchiveMessages(
      conversations: conversations,
      senderId: senderId,
      conversationId: conversationId,
      type: type,
      from: from,
      to: to,
      query: query,
    );
  }

  /// نص محادثة كاملة (للتصدير — النسخ أو الحفظ).
  String exportConversationText(Conversation conv) {
    final buffer = StringBuffer();
    buffer.writeln('محادثة: ${conv.title}');
    buffer.writeln('النوع: ${conv.isGroup ? 'مجموعة' : 'فردية'}');
    buffer.writeln('الأعضاء: ${conv.memberIds.map(userName).join('، ')}');
    buffer.writeln('عدد الرسائل: ${conv.messages.length}');
    buffer.writeln('------------------------------');
    for (final msg in conv.messages) {
      if (msg.isDeleted) continue;
      final time = msg.time;
      final stamp =
          '${time.day}/${time.month}/${time.year} ${AppTheme.timeIsolate('${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}')}';
      buffer.writeln('[${userName(msg.senderId)} - $stamp] ${msg.text}');
    }
    return buffer.toString();
  }

  /// تصدير كل بيانات التطبيق كنص (للعرض والنسخ من لوحة الأدمن).
  String exportAllText() {
    final buffer = StringBuffer();
    buffer.writeln('=== تصدير بيانات تطبيق شات ===');
    buffer.writeln(
        'المستخدمون: $totalUsers (نشط: $activeUsers، محظور: $bannedUsers)');
    buffer.writeln('إجمالي الرسائل: $totalMessages (اليوم: $todayMessages)');
    buffer.writeln('المجموعات: $totalGroups');
    buffer.writeln('التذاكر: مفتوحة $openTickets، مغلقة $closedTickets');
    buffer.writeln();
    for (final conv in conversations) {
      buffer.writeln(exportConversationText(conv));
      buffer.writeln();
    }
    buffer.writeln('=== سجل الحظر ===');
    for (final record in banRecords) {
      buffer.writeln(
          '- ${record.userName}: ${record.reason} (${record.durationLabel}) — ${record.isActive ? 'ساري' : 'انتهى'}');
    }
    return buffer.toString();
  }

  // ================= التوثيق والبث والتنبيهات وحظر المحادثة =================

  /// تبديل علامة التوثيق (صح زرقاء) لمستخدم — الأدمن الرئيسي بس.
  Future<void> toggleVerified(String userId) async {
    if (!canVerifyUsers(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    user.isVerified = !user.isVerified;
    _logActivity(
      user.isVerified ? 'توثيق مستخدم' : 'إلغاء توثيق مستخدم',
      user.name,
    );
    await _saveAndNotify();
  }

  /// حظر محادثة بين اتنين محددين (الاتنين ما يقدروش يكلموا بعض).
  Future<void> blockPair(String aId, String bId, String reason) async {
    if (!canControlUsers(effectiveRole, activePermissions)) return;
    final a = userById(aId);
    final b = userById(bId);
    if (!a.blockedChatWithIds.contains(bId)) {
      a.blockedChatWithIds.add(bId);
    }
    if (!b.blockedChatWithIds.contains(aId)) {
      b.blockedChatWithIds.add(aId);
    }
    pairBlocks.insert(
      0,
      PairBlock(
        id: 'pb_${DateTime.now().millisecondsSinceEpoch}',
        userAId: aId,
        userAName: a.name,
        userBId: bId,
        userBName: b.name,
        reason: reason.trim(),
        createdAt: DateTime.now(),
      ),
    );
    _logActivity('حظر محادثة بين اتنين', '${a.name} ↔ ${b.name}: $reason');
    await _saveAndNotify();
  }

  /// فك حظر المحادثة بين اتنين.
  Future<void> unblockPair(String aId, String bId) async {
    if (!canControlUsers(effectiveRole, activePermissions)) return;
    userById(aId).blockedChatWithIds.remove(bId);
    userById(bId).blockedChatWithIds.remove(aId);
    for (final p in pairBlocks) {
      if ((p.userAId == aId && p.userBId == bId) ||
          (p.userAId == bId && p.userBId == aId)) {
        p.isActive = false;
      }
    }
    _logActivity('فك حظر محادثة', '${userName(aId)} ↔ ${userName(bId)}');
    await _saveAndNotify();
  }

  /// إخفاء/إظهار قسم معيّن عن مستخدم محدد (مجموعات/دعم/إشعارات/...).
  Future<void> setUserSectionHidden(
      String userId, String section, bool hidden) async {
    if (!canControlUsers(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    if (hidden) {
      if (!user.hiddenSections.contains(section)) {
        user.hiddenSections.add(section);
      }
    } else {
      user.hiddenSections.remove(section);
    }
    await _saveAndNotify();
  }

  /// هل القسم ده مخفي عن المستخدم الحالي؟ (للتحديث الفوري في الواجهة).
  bool isSectionHiddenForMe(String section) => isSectionHidden(me, section);

  /// بث/إعلان من الأدمن: للكل (targetUserId = null) أو لمستخدم محدد.
  /// بيوصل فوراً (ChangeNotifier) + إشعار داخل التطبيق.
  Future<void> sendBroadcast(String text, {String? targetUserId}) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return;
    broadcasts.insert(
      0,
      AdminBroadcast(
        id: 'bc_${DateTime.now().millisecondsSinceEpoch}',
        targetUserId: targetUserId,
        targetUserName: targetUserId == null ? null : userName(targetUserId),
        text: text.trim(),
        createdAt: DateTime.now(),
        fromAdminName: me.name,
      ),
    );
    _addNotification(
      title: '📢 إعلان من الإدارة',
      body: text.trim(),
      kind: 'system',
      targetUserId: targetUserId,
    );
    _logActivity(
      'بث إعلان',
      targetUserId == null
          ? 'للكل: $text'
          : 'لـ ${userName(targetUserId)}: $text',
    );
    await _saveAndNotify();
  }

/// حذف بث/إعلان من لوحة الأدمن.
  Future<void> deleteBroadcast(String id) async {
    broadcasts.removeWhere((b) => b.id == id);
    await _saveAndNotify();
  }

  /// البث اللي يخص المستخدم الحالي (للكل + الموجه ليه).
  List<AdminBroadcast> get broadcastsForMe => broadcasts
      .where((b) =>
          (b.targetUserId == null || b.targetUserId == currentUserId) &&
          !me.dismissedBroadcastIds.contains(b.id))
      .toList();

  /// المستخدم شاف البث وقفله (أو ضغط عليه وراح للدعم) — البث
  /// بيظهر مرة واحدة بس لكل مستخدم، مش في كل مرة يفتح التطبيق.
  Future<void> dismissBroadcast(String id) async {
    if (!me.dismissedBroadcastIds.contains(id)) {
      me.dismissedBroadcastIds.add(id);
      await _saveAndNotify();
    }
  }

  /// تنبيه بارز يظهر على شاشة مستخدم معيّن (أو الكل) لحد ما الأدمن يلغيه.
  Future<void> sendNotice(String text, {String? targetUserId}) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return;
    notices.insert(
      0,
      AdminNotice(
        id: 'nt_${DateTime.now().millisecondsSinceEpoch}',
        targetUserId: targetUserId,
        targetUserName: targetUserId == null ? null : userName(targetUserId),
        text: text.trim(),
        createdAt: DateTime.now(),
      ),
    );
    _logActivity(
      'تنبيه بارز',
      targetUserId == null
          ? 'للكل: $text'
          : 'لـ ${userName(targetUserId)}: $text',
    );
    await _saveAndNotify();
  }

/// إيقاف تنبيه بارز (isActive = false) — من غير حذفه
/// من السجل، عشان يختفي من عند المستخدمين.
  Future<void> deactivateNotice(String id) async {
    final notice = notices.firstWhere((n) => n.id == id);
    notice.isActive = false;
    await _saveAndNotify();
  }

  /// التنبيهات البارزة السارية للمستخدم الحالي.
  List<AdminNotice> get noticesForMe => notices
      .where((n) =>
          n.isActive &&
          (n.targetUserId == null || n.targetUserId == currentUserId))
      .toList();

  /// رسالة إعلان داخل محادثة معينة (شكل فخم مميز + شارة Admin).
  Future<void> sendAnnouncement(String conversationId, String text) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return;
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    conv.messages.add(ChatMessage(
      id: 'm_${DateTime.now().millisecondsSinceEpoch}',
      senderId: currentUserId,
      text: text.trim(),
      time: DateTime.now(),
      type: MessageType.announcement,
      status: MessageStatus.delivered,
    ));
    await _saveAndNotify();
  }

  // ================= الشارات =================

  /// شارات مستخدم معيّن (تعريفاتها الكاملة).
  List<BadgeDef> userBadges(ChatUser user) =>
      badgeDefs.where((b) => user.badgeIds.contains(b.id)).toList();

  /// أعلى شارة عند المستخدم (الأولى في قائمته) — للون الاسم والإطار.
  BadgeDef? topBadge(ChatUser user) {
    final badges = userBadges(user);
    return badges.isEmpty ? null : badges.first;
  }

  /// هل الميزة مفعّلة للمستخدم؟ (الأساسية أو من شارة من شاراته).
  /// لو اتبعتت محادثة جماعية: إعداد المجموعة بيغلّب — لو الأدمن فاتح
  /// الميزة للمجموعة دي بالذات بتشتغل لأعضائها، ولو قافلها بتتقفل
  /// حتى لو مفتوحة للشخص. (3 مستويات: الكل / الشخص / المجموعة).
  /// ملاحظة: المزايا دي مفعّلة افتراضياً للمستخدم العادي ما لم تُقفل:
  /// تخصيص الشكل، حفظ الرسائل، الحالات — والأدمن يقدر يقفلها.
  /// والشارة بتفتح الميزة المرتبطة بيها تلقائياً (الأدمن بيحدد الربط).
  bool hasFeature(ChatUser user, String feature, {Conversation? conversation}) {
    if (conversation != null && conversation.isGroup) {
      final override = conversation.featureOverrides[feature];
      if (override != null) {
        return override && (globalFeatures[feature] ?? true);
      }
    }
    if (user.role == UserRole.superAdmin || user.role == UserRole.admin) {
      return true;
    }
    // الشارة بتفتح الميزة المرتبطة بيها تلقائياً — حتى لو الميزة
    // مقفولة عامة: الشارة منحة صريحة من الأدمن لشخص معيّن، والمزايا
    // المكتوبة عليها لازم تتنفذ زي ما هي متوضحة فيها. القفل العام
    // بيفضل ساري على اللي معندهمش الشارة.
    for (final badge in userBadges(user)) {
      if (badge.perks[feature] == true) return true;
    }
    final globalOn = globalFeatures[feature] ?? true;
    if (!globalOn) return false;
    // القيمة الافتراضية للميزة عند المستخدم (لو الأدمن ما حددهاش):
    // المزايا "الخاصة بالمستخدم" مفتوحة افتراضياً، والباقي مقفول.
    final userOn = user.features[feature] ?? _featureDefaultOn(feature);
    if (userOn) return true;
    return false;
  }

  /// المزايا المفعّلة افتراضياً للمستخدم العادي (من غير تدخل الأدمن).
  static bool _featureDefaultOn(String feature) {
    return feature == AppConstants.featureCustomTheme ||
        feature == AppConstants.featureSavedMessages ||
        feature == AppConstants.featureStatuses;
  }

  /// حد الرسائل في الدقيقة الفعّال للمستخدم (الأساسي + إضافي الشارات).
  int effectiveRateLimit(ChatUser user) {
    var limit = maxMessagesPerMinute;
    for (final badge in userBadges(user)) {
      limit += badge.extraMessageLimit;
    }
    return limit;
  }

  /// هل عنده أولوية في خدمة العملاء؟ (من شارة).
  bool get hasPrioritySupport =>
      userBadges(me).any((b) => b.perks['prioritySupport'] == true);

  /// رسالة احتفالية فورية لما مستخدم ياخد شارة (يدوياً من الأدمن أو
  /// باستيفاء شروطها): "مبروك! حصلت على شارة كذا" + شكلها ولونها
  /// وشرحها والمزايا اللي اتفتحت له بسببها + زر "شوف شاراتي".
  /// بتتحفظ في مركز الإشعارات (نوع badge) وبتظهر في صفحة الشارات.
  void _notifyBadgeAwarded(ChatUser user, BadgeDef badge) {
    final perks = badge.perks.entries
        .where((e) => e.value)
        .map((e) => AppConstants.featureNames[e.key] ?? e.key)
        .toList();
    final perksText = perks.isEmpty
        ? 'شارة شرفية من غير مزايا إضافية.'
        : 'المزايا اللي اتفتحت لك بسببها: ${perks.join('، ')}'
            '${badge.extraMessageLimit > 0 ? ' + ${badge.extraMessageLimit} رسالة في الدقيقة.' : '.'}';
    _addNotification(
      title:
          '🎉 مبروك ${user.name}! حصلت على شارة "${badge.name}" ${badge.icon}',
      body: '${badge.conditionLabel}. $perksText',
      kind: 'badge',
      targetType: 'badges',
      targetId: badge.id,
      targetUserId: user.id,
    );
    _notifyBrowser(
        '🎉 مبروك ${user.name}! حصلت على شارة "${badge.name}" ${badge.icon}',
        '${badge.conditionLabel}. $perksText');
  }

  /// منح شارة يدوياً لمستخدم — الأدمن الرئيسي أو أدمن بصلاحية الشارات.
  Future<void> grantBadge(String userId, String badgeId) async {
    if (!canManageBadges(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    // شارة المؤسس 👑 للمالك وحده — محدش يقدر يمنحها لغيره
    // (ولا لنفسه لو مش مالك).
    if (badgeId == 'b_founder' && user.role != UserRole.superAdmin) return;
    if (!user.badgeIds.contains(badgeId)) {
      user.badgeIds.add(badgeId);
      final badge = badgeDefs.firstWhere((b) => b.id == badgeId);
      // الحصول على شارة = نقاط.
      _awardPoints(userId, pointsPerBadge, 'الحصول على شارة "${badge.name}" 🏅');
      _logActivity('منح شارة', '${user.name} ← شارة "${badge.name}"');
      _notifyBadgeAwarded(user, badge);
      await _saveAndNotify();
    }
  }

  // ================= النقاط والمكافآت =================

  /// مفتاح تاريخ اليوم بصيغة yyyy-mm-dd (للسقف اليومي ومكافأة الدخول).
  String _todayKey([DateTime? when]) {
    final d = when ?? DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// منح نقاط لمستخدم مع تسجيلها في سجل النقاط.
  /// [capDaily]: true = نقاط الرسايل بسقف يومي (ضد التفريخ).
  void _awardPoints(String userId, int amount, String reason,
      {bool capDaily = false}) {
    if (amount <= 0) return;
    final user = users.where((u) => u.id == userId).firstOrNull;
    if (user == null) return;
    var granted = amount;
    if (capDaily) {
      if (user.pointsTodayDate != _todayKey()) {
        user.pointsToday = 0;
        user.pointsTodayDate = _todayKey();
      }
      final remaining = pointsMessageDailyCap - user.pointsToday;
      if (remaining <= 0) return;
      if (granted > remaining) granted = remaining;
      user.pointsToday += granted;
    }
    user.points += granted;
    pointsLog.insert(
      0,
      PointsEntry(
        id: 'pe_${DateTime.now().millisecondsSinceEpoch}_${pointsLog.length}',
        userId: userId,
        amount: granted,
        reason: reason,
      ),
    );
    if (pointsLog.length > 500) pointsLog = pointsLog.sublist(0, 500);
  }

  /// مكافأة الدخول اليومي: مرة واحدة في اليوم عند الدخول.
  void _claimDailyLoginBonus() {
    if (me.lastDailyBonusDate == _todayKey()) return;
    me.lastDailyBonusDate = _todayKey();
    _awardPoints(
      currentUserId,
      pointsDailyLogin,
      'مكافأة الدخول اليومي 🎁',
    );
  }

  /// المتصدرون بالنقاط — الأعلى نقاطاً أولاً (من غير المخفيين).
  List<ChatUser> get leaderboard {
    final visible = visibleUsersFor(users, me);
    final sorted = [...visible]..sort((a, b) => b.points.compareTo(a.points));
    return sorted;
  }

  /// سجل نقاط المستخدم الحالي (آخر 50).
  List<PointsEntry> get myPointsLog =>
      pointsLog.where((p) => p.userId == currentUserId).take(50).toList();

  /// سجل استبدالات المكافآت (للأدمن — آخر 20).
  List<PointsEntry> get redemptionLog => pointsLog
      .where((p) => p.reason.startsWith('استبدال مكافأة'))
      .take(20)
      .toList();

  /// استبدال مكافأة بالنقاط. بيرجع: 'ok' أو 'notFound' أو 'inactive'
  /// أو 'notEnough' أو 'alreadyOwned'.
  Future<String> redeemReward(String rewardId) async {
    final reward = rewards.where((r) => r.id == rewardId).firstOrNull;
    if (reward == null) return 'notFound';
    if (!reward.isActive) return 'inactive';
    // الملكية بتتفحص قبل الرصيد: اللي عنده المكافأة أصلاً
    // ما يتقالوش «نقاطك مش كفاية» — هو مالكها فعلاً.
    if (reward.rewardType == 'badge') {
      if (me.badgeIds.contains(reward.rewardValue)) return 'alreadyOwned';
    } else {
      // الملكية الشخصية = العلامة عند المستخدم نفسه؛ المفتاح
      // العام المفتوح مش ملكية (الأدمن ممكن يقفله)، فما يمنعش
      // الاستبدال — وإلا المكافأة دي كانت مستحيلة والعام مفتوح.
      if (me.features[reward.rewardValue] == true) return 'alreadyOwned';
    }
    if (me.points < reward.cost) return 'notEnough';
    me.points -= reward.cost;
    pointsLog.insert(
      0,
      PointsEntry(
        id: 'pe_${DateTime.now().millisecondsSinceEpoch}',
        userId: currentUserId,
        amount: -reward.cost,
        reason: 'استبدال مكافأة: ${reward.title}',
      ),
    );
    if (reward.rewardType == 'badge') {
      me.badgeIds.add(reward.rewardValue);
      final badge =
          badgeDefs.where((b) => b.id == reward.rewardValue).firstOrNull;
      if (badge != null) _notifyBadgeAwarded(me, badge);
    } else {
      me.features[reward.rewardValue] = true;
      _addNotification(
        title: '🔓 اتفتحت لك ميزة: ${reward.title}',
        body: 'استبدلتها بـ ${reward.cost} نقطة — مبروك 🎉',
        kind: 'feature',
      );
    }
    _logActivity('استبدال مكافأة', '${me.name} ← "${reward.title}"');
    await _saveAndNotify();
    return 'ok';
  }

  /// تعديل نقاط مستخدم يدوياً (أدمن بس): موجب = منح، سالب = خصم.
  Future<bool> adjustPoints(String userId, int delta, String reason) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return false;
    if (delta == 0) return false;
    final user = users.where((u) => u.id == userId).firstOrNull;
    if (user == null) return false;
    user.points = (user.points + delta).clamp(0, 100000000);
    pointsLog.insert(
      0,
      PointsEntry(
        id: 'pe_${DateTime.now().millisecondsSinceEpoch}',
        userId: userId,
        amount: delta,
        reason: reason,
      ),
    );
    _logActivity(
      delta > 0 ? 'منح نقاط' : 'خصم نقاط',
      '${user.name} ${delta > 0 ? '+' : ''}$delta نقطة — $reason',
    );
    await _saveAndNotify();
    return true;
  }

  /// إنشاء مكافأة جديدة (أدمن بس).
  Future<bool> createReward(Reward reward) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return false;
    rewards.add(reward);
    _logActivity('إنشاء مكافأة', '"${reward.title}" (${reward.cost} نقطة)');
    await _saveAndNotify();
    return true;
  }

  /// تعديل مكافأة (أدمن بس).
  Future<bool> updateReward(Reward reward) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return false;
    final i = rewards.indexWhere((r) => r.id == reward.id);
    if (i < 0) return false;
    rewards[i] = reward;
    await _saveAndNotify();
    return true;
  }

  /// تفعيل/إيقاف مكافأة (أدمن بس).
  Future<bool> toggleReward(String rewardId) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return false;
    final reward = rewards.where((r) => r.id == rewardId).firstOrNull;
    if (reward == null) return false;
    reward.isActive = !reward.isActive;
    await _saveAndNotify();
    return true;
  }

  /// حذف مكافأة (أدمن بس).
  Future<bool> deleteReward(String rewardId) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return false;
    final removed = rewards.any((r) => r.id == rewardId);
    rewards.removeWhere((r) => r.id == rewardId);
    if (!removed) return false;
    await _saveAndNotify();
    return true;
  }

  /// تعديل قواعد النقاط (أدمن بس).
  Future<bool> setPointsSettings({
    int? perMessage,
    int? dailyLogin,
    int? perGroup,
    int? perBadge,
    int? dailyCap,
  }) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return false;
    if (perMessage != null) pointsPerMessage = perMessage;
    if (dailyLogin != null) pointsDailyLogin = dailyLogin;
    if (perGroup != null) pointsPerGroup = perGroup;
    if (perBadge != null) pointsPerBadge = perBadge;
    if (dailyCap != null) pointsMessageDailyCap = dailyCap;
    await _saveAndNotify();
    return true;
  }

  /// سحب شارة من مستخدم.
  Future<void> revokeBadge(String userId, String badgeId) async {
    if (!canManageBadges(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    if (user.badgeIds.remove(badgeId)) {
      final badge = badgeDefs.firstWhere((b) => b.id == badgeId);
      _logActivity('سحب شارة', '${user.name} ← شارة "${badge.name}"');
      await _saveAndNotify();
    }
  }

  /// تعديل شارة موجودة (اسم/أيقونة/لون/شكل/شرط/مزايا/ستايل) — الشارة
  /// بتتعدل في مكانها (نفس المعرّف) فالمستخدمين اللي واخدينها
  /// بيفضلوا واخدينها بالشكل الجديد. بترجع false لو الشارة مش موجودة.
  Future<bool> updateBadge(BadgeDef badge) async {
    if (!canManageBadges(effectiveRole, activePermissions)) return false;
    final idx = badgeDefs.indexWhere((b) => b.id == badge.id);
    if (idx == -1) return false;
    badgeDefs[idx] = badge;
    _logActivity('تعديل شارة', '"${badge.name}"');
    await _saveAndNotify();
    return true;
  }

  /// إنشاء شارة جديدة (اسم، أيقونة، لون، شكل، شرط، مزايا، ستايل اسم).
  Future<void> createBadge(BadgeDef badge) async {
    if (!canManageBadges(effectiveRole, activePermissions)) return;
    badgeDefs.add(badge);
    _logActivity('إنشاء شارة', '"${badge.name}" (${badge.conditionLabel})');
    await _saveAndNotify();
  }

/// حذف تعريف شارة — وبتتشال كمان من كل المستخدمين
/// اللي واخدينها (عشان متفضلش شارة من غير تعريف).
  Future<void> deleteBadge(String badgeId) async {
    if (!canManageBadges(effectiveRole, activePermissions)) return;
    badgeDefs.removeWhere((b) => b.id == badgeId);
    for (final user in users) {
      user.badgeIds.remove(badgeId);
    }
    await _saveAndNotify();
  }

  /// فحص تلقائي: أي مستخدم حقق شرط شارة بياخدها لوحده + إشعار.
  /// بيتنادى عند التحميل وبعد كل رسالة.
  /// سحب شارة «قديم العضوية» الممنوحة بالغلط (1.5.3+42):
  /// الشارة كانت بتتاخد قبل إصلاح الحارس (+37) لأي حساب تاريخ
  /// انضمامه مش معروف أو أقل من 30 يوم (حي: Nour وLayla لسه
  /// شايلينها مع joinedAt 2026/1/1 في بروفايلهم). السحب هنا
  /// بس لما التاريخ معروف وحقيقي وأقل من 30 يوم — حالة
  /// «مش معروف» بتتخطى (مفيش دليل إن المنح غلط، والتاريخ
  /// الحقيقي ممكن يكون قديم). كل مستخدم بينضّف نفسه، والمالك
  /// بينضّف الكل (مستندات users بتتقرا كاملة عنده فالتاريخ
  /// حقيقي). المزامنة بعدها بتكتب badgeIds والـ joinedAt
  /// الحقيقي في البروفايل العام كمان.
  void _revokeWrongVeteranBadges() {
    if (currentUserId.isEmpty) return;
    final isOwner = me.role == UserRole.superAdmin;
    var changed = false;
    for (final u in users) {
      if (u.id != currentUserId && !isOwner) continue;
      if (!hasWrongVeteranBadge(
          badgeIds: u.badgeIds, joinedAt: u.joinedAt)) {
        continue;
      }
      u.badgeIds.remove('b_veteran');
      changed = true;
      _logActivity(
          'سحب شارة خاطئة', '${u.name} ← شارة «قديم العضوية»');
    }
    if (changed) _saveAndNotify();
  }

  /// تنظيف بيانات تجريبية من حالة الإنتاج (1.5.3+43): كاش قديم
  /// ممكن يكون فيه مستخدمين/محادثات تجريبية من قبل ترحيل
  /// Firebase — لو اترفعوا للسحابة بيلوّثوا العضوية (عطل حي:
  /// 5 معرّفات تجريبية في memberIds بتاع الشات العالمي) وبيعرّضوا
  /// مستخدمين حقيقيين للمسح بالـ diff. بيتنده في الإنتاج بس
  /// (demoSeed: false) بعد التحميل وبعد كل دمج سحابي — محلي
  /// بس، وتنظيف السحابة نفسها خطوة استرجاع منفصلة.
  void _stripDemoState() {
    // في الإنتاج المتصل بالسحابة بس — الاختبارات (من غير سحابة)
    // بتستخدم مستخدمين تجريبيين كبيانات اختبار للتحميل، فالتنظيف
    // مبيشتغلش هناك.
    if (demoSeed || !CloudSync.enabled) return;
    stripDemoState(users, conversations);
  }

  /// إعادة بناء قائمة البروفايلات المفقودة (1.5.3+46): أي معرّف
  /// موجود في سجلات الوصول أو عضويات المحادثات وملهوش بروفايل
  /// ولا مستند users (اتمسح من السحابة) بيظهر كسطر «بروفايل
  /// مفقود» في لوحة التحكم. المعرّفات التجريبية مستثناة صراحةً
  /// (مش حسابات حقيقية). القايمة محلية بس — مبتتزامنش.
  void _rebuildMissingProfiles() {
    final known = users.map((u) => u.id).toSet();
    final candidates = <String>{};
    candidates.addAll(_lastAccessById.keys);
    for (final c in conversations) {
      candidates.addAll(c.memberIds);
    }
    candidates.removeAll(known);
    candidates.remove('me');
    candidates.removeAll(demoUserIds);
    candidates.removeWhere((id) => id.isEmpty);
    missingProfileUsers = candidates.map((id) {
      final u = ChatUser(
        id: id,
        name: 'بروفايل مفقود',
        username: id,
        memberNumber: '—',
        isProfileMissing: true,
      );
      final access = _lastAccessById[id];
      if (access != null) u.applyAccessJson(access);
      return u;
    }).toList();
  }

  /// استعادة قائمة المستخدمين (1.5.3+46 — المالك بيشغّلها من
  /// اللوحة): بتعيد بناء قائمة البروفايلات المفقودة من آخر بيانات
  /// متزامنة (سجلات الوصول + عضويات المحادثات) وبتحدّث الشاشة،
  /// وبترجع تقرير بالأعداد. قراءة بس — مفيش كتابة ولا حذف ولا
  /// أسرار. البروفايل المفقود نفسه بيرجع لما صاحبه يدخل مرة
  /// واحدة من جهازه (الشفاء الذاتي: الإنشاء الذاتي مسموح في
  /// القواعد، والمالك مبيقدرش ينشئ بروفايل لحد تاني).
  // إعادة بناء محلية بس (1.5.3+47): من غير _saveAndNotify() —
  // _save() ممكن يدفع للسحابة، والاستعادة دي قراءة بس.
  Future<Map<String, dynamic>> restoreUsersList() async {
    _rebuildMissingProfiles();
    notifyListeners();
    return {
      'total': panelUsers.length,
      'withProfile': users.length,
      'missing': missingProfileUsers.length,
      'missingIds': missingProfileUsers.map((u) => u.id).toList(),
    };
  }

  void checkAndAwardBadges() {
    final counts = messageCountByUser;
    var changed = false;
    for (final user in users) {
      for (final badge in badgeDefs) {
        if (user.badgeIds.contains(badge.id)) continue;
        if (badgeEligible(
          badge: badge,
          messageCount: counts[user.id] ?? 0,
          joinedAt: user.joinedAt,
        )) {
          user.badgeIds.add(badge.id);
          changed = true;
          // رسالة احتفالية فورية بالشارة والمزايا اللي فتحتها.
          _notifyBadgeAwarded(user, badge);
        }
      }
    }
    if (changed) {
      _save();
      notifyListeners();
    }
  }

  // ================= فك/قفل المميزات واحدة واحدة (3 مستويات) =================

  /// فتح/قفل ميزة واحدة لشخص معيّن (أو كل المزايا دفعة واحدة بـ null).
  Future<void> setUserFeatures(
    String userId, {
    String? feature,
    required bool value,
  }) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return;
    final user = userById(userId);
    if (feature == null) {
      for (final f in AppConstants.allFeatures) {
        if (user.features[f] != value) {
          user.features[f] = value;
          _notifyFeatureChange(
            feature: f,
            opened: value,
            userName: user.name,
            userId: user.id,
          );
        }
      }
      _logActivity(
        value ? 'فتح كل المزايا' : 'قفل كل المزايا',
        user.name,
      );
    } else {
      if (user.features[feature] != value) {
        user.features[feature] = value;
        _notifyFeatureChange(
          feature: feature,
          opened: value,
          userName: user.name,
          userId: user.id,
        );
      }
      _logActivity(
        value ? 'فتح ميزة' : 'قفل ميزة',
        '${user.name}: ${AppConstants.featureNames[feature] ?? feature}',
      );
    }
    await _saveAndNotify();
  }

  /// فتح/قفل ميزة واحدة لمجموعة معينة (أو كل المزايا دفعة واحدة).
  Future<void> setGroupFeatures(
    String conversationId, {
    String? feature,
    required bool value,
  }) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return;
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    if (feature == null) {
      for (final f in AppConstants.allFeatures) {
        if (conv.featureOverrides[f] != value) {
          conv.featureOverrides[f] = value;
          _notifyFeatureChange(
            feature: f,
            opened: value,
            groupName: conv.title,
          );
        }
      }
    } else {
      if (conv.featureOverrides[feature] != value) {
        conv.featureOverrides[feature] = value;
        _notifyFeatureChange(
          feature: feature,
          opened: value,
          groupName: conv.title,
        );
      }
    }
    _logActivity(
      value ? 'فتح ميزة لمجموعة' : 'قفل ميزة لمجموعة',
      '${conv.title}: ${feature == null ? 'كل المزايا' : AppConstants.featureNames[feature]}',
    );
    await _saveAndNotify();
  }

  /// فتح/قفل ميزة واحدة للتطبيق كله (أو كل المزايا دفعة واحدة).
  Future<void> setGlobalFeatures({
    String? feature,
    required bool value,
  }) async {
    if (!canManageFeatures(effectiveRole, activePermissions)) return;
    if (feature == null) {
      for (final f in AppConstants.allFeatures) {
        if (globalFeatures[f] != value) {
          globalFeatures[f] = value;
          _notifyFeatureChange(feature: f, opened: value);
        }
      }
    } else {
      if (globalFeatures[feature] != value) {
        globalFeatures[feature] = value;
        _notifyFeatureChange(feature: feature, opened: value);
      }
    }
    _logActivity(
      value ? 'فتح ميزة للكل' : 'قفل ميزة للكل',
      feature == null
          ? 'كل المزايا'
          : AppConstants.featureNames[feature] ?? feature,
    );
    await _saveAndNotify();
  }

  /// هل المستخدم الحالي يقدر يبعت رسائل مؤقتة؟ (في المحادثة دي).
  bool canSendEphemeral({Conversation? conversation}) =>
      hasFeature(me, AppConstants.featureEphemeral, conversation: conversation);

  // ================= الرسائل الإجبارية من الأدمن =================

  /// إرسال رسالة إجبارية: توقف الشاشة عند المستهدف (أو الكل) بملء الشاشة
  /// لحد ما يضغط تأكيد. بتظهر فوراً (ChangeNotifier) من غير إعادة تشغيل.
  Future<void> sendForcedMessage(String text, {String? targetUserId}) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return;
    forcedMessages.insert(
      0,
      ForcedMessage(
        id: 'fm_${DateTime.now().millisecondsSinceEpoch}',
        text: text.trim(),
        targetUserId: targetUserId,
        targetUserName: targetUserId == null ? null : userName(targetUserId),
        createdAt: DateTime.now(),
        createdBy: me.name,
      ),
    );
    _logActivity(
      'رسالة إجبارية',
      targetUserId == null
          ? 'للكل: $text'
          : 'لـ ${userName(targetUserId)}: $text',
    );
    await _saveAndNotify();
  }

  /// أول رسالة إجبارية لسه ما أكّدهاش المستخدم الحالي (لو فيه).
  ForcedMessage? get pendingForcedMessage {
    for (final fm in forcedMessages) {
      // التأكيد بيتسجل محلياً كمان (readForcedMessageIds) — لو الدفع
      // للسحابة اتأخر أو فشل، الرسالة ما ترجعش تظهر على الجهاز ده.
      if (readForcedMessageIds.contains(fm.id)) continue;
      if (fm.isPendingFor(currentUserId)) return fm;
    }
    return null;
  }

  /// المستخدم أكّد إنه قرأ الرسالة الإجبارية — يرجع للتطبيق.
  Future<void> acknowledgeForcedMessage(String id) async {
    // سجّل القراءة محلياً أولاً (قبل أي دفع) — حتى لو التبويب اتقفل
    // فوراً بعد الضغطة، الرسالة مش هترجع تظهر على الجهاز ده.
    readForcedMessageIds.add(id);
    final matches = forcedMessages.where((f) => f.id == id);
    final fm = matches.isEmpty ? null : matches.first;
    if (fm != null && !fm.acknowledgedBy.contains(currentUserId)) {
      fm.acknowledgedBy.add(currentUserId);
    }
    await _saveAndNotify();
    // دفع فوري للسحابة (مش الـ debounce) عشان التأكيد يثبت
    // حتى لو المستخدم قفل التبويب بعدها مباشرة.
    await _pushToCloud();
  }

/// حذف رسالة إجبارية من لوحة الأدمن.
  Future<void> deleteForcedMessage(String id) async {
    forcedMessages.removeWhere((f) => f.id == id);
    await _saveAndNotify();
  }

  /// إشعار فوري لما ميزة تتفتح أو تتقفل لمستخدم (أو مجموعة أو الكل):
  /// "اتفتحت لك ميزة كذا: تقدر دلوقتي تعمل كذا" + شرح قصير + زر "جرّبها"
  /// (الضغط على الإشعار في مركز الإشعارات بيفتح الميزة).
  /// ولو اتقفلت: إشعار يقول اتقفلت ليه. بتتحفظ في مركز الإشعارات.
  void _notifyFeatureChange({
    required String feature,
    required bool opened,
    String? userName,
    String? userId, // معرّف المستخدم (أدق من الاسم — الاسم ممكن يتكرر أو يتغيّر)
    String? groupName,
    String reason = '',
  }) {
    final scope = groupName != null
        ? 'في مجموعة "$groupName"'
        : userName != null
            ? 'لـ $userName'
            : 'للكل';
    final featureName = AppConstants.featureNames[feature] ?? feature;
    // إشعار الميزة بيروح لصاحبها بس (لو لشخص محدد)، أو للكل.
    // المطابقة بالمعرّف؛ والاسم احتياطي بس للاستدعاءات القديمة.
    final targetUserId = userId ??
        (userName == null
            ? null
            : users
                .where((u) => u.name == userName)
                .map((u) => u.id)
                .firstOrNull);
    if (opened) {
      _addNotification(
        title: '🔓 اتفتحت لك ميزة: $featureName $scope',
        body: featureUnlockMessage(feature),
        kind: 'feature',
        targetType: 'feature',
        targetId: feature,
        targetUserId: targetUserId,
      );
    } else {
      _addNotification(
        title: '🔒 اتقفلت ميزة: $featureName $scope',
        body: featureLockMessage(feature, reason),
        kind: 'feature',
        targetType: 'feature',
        targetId: feature,
        targetUserId: targetUserId,
      );
    }
  }

  // ================= سجل النشاط =================

  /// تسجيل أي إجراء للأدمن/المشرف (بيتنده من دوال الإدارة).
  void _logActivity(String action, String details) {
    activityLog.insert(
      0,
      ActivityLogEntry(
        id: 'log_${DateTime.now().millisecondsSinceEpoch}',
        actorId: currentUserId,
        actorName: me.name,
        action: action,
        details: details,
        time: DateTime.now(),
      ),
    );
    if (activityLog.length > 200) {
      activityLog = activityLog.sublist(0, 200); // نحتفظ بآخر 200 بس
    }
  }

  // ================= البلاغات =================

  /// المستخدم يبلّغ عن رسالة أو شخص (سبب + تفاصيل).
  Future<void> createReport({
    required String targetType, // 'message' أو 'user' أو 'general' (مشكلة عامة)
    required String targetId,
    required String targetUserId,
    String? messageText,
    required String reason, // السبب (فئة مختارة)
    String? description, // إيه المشكلة؟ شرح المستخدم بالتفصيل
  }) async {
    reports.insert(
      0,
      Report(
        id: 'r_${DateTime.now().millisecondsSinceEpoch}',
        reporterId: currentUserId,
        reporterName: me.name,
        targetType: targetType,
        targetId: targetId,
        targetUserId: targetUserId,
        targetUserName:
            targetType == 'general' ? 'مشكلة عامة' : userName(targetUserId),
        messageText: messageText,
        reason: reason.trim(),
        description:
            description?.trim().isEmpty == true ? null : description?.trim(),
        createdAt: DateTime.now(),
      ),
    );
    // إيصال استلام للمُبلِّغ هو بس (مش للكل).
    _addNotification(
      title: 'تم استلام بلاغك',
      body: 'الأدمن هيراجع البلاغ وياخد قرار قريب.',
      kind: 'system',
      targetUserId: currentUserId,
    );
    // البلاغ راح للدعم: تنبيه في إشعارات الإدارة (للطاقم بس).
    _addNotification(
      title: '🚩 بلاغ جديد: $reason',
      body: targetType == 'general'
          ? 'مشكلة عامة من ${me.name}: ${description?.trim().isNotEmpty == true ? description!.trim() : reason}'
          : 'بلاغ من ${me.name} على ${userName(targetUserId)}: ${description?.trim().isNotEmpty == true ? description!.trim() : reason}',
      kind: 'system',
      category: 'staff',
    );
    await _saveAndNotify();
  }

/// عدد البلاغات اللي لسه مستنية قرار الأدمن.
  int get pendingReports => reports.where((r) => r.status == 'pending').length;

  /// الأدمن يقرر في بلاغ: حذف الرسالة / حظر المستخدم / تجاهل.
  /// [banDurationDays]/[banDurationHours]: مدة الحظر المؤقت (null يعني دائم).
  /// [blockSupport]: يقفل على المحظور التواصل مع الدعم مع الحظر.
  /// [banDevice]: حظر شامل على جهاز المُبلَّغ عنه بدل حظر الحساب.
  Future<void> resolveReport(
    String reportId, {
    required String decision, // 'delete' | 'ban' | 'dismiss'
    String? banReason,
    String? adminReply, // رد الأدمن للمُبلِّغ — بيظهر له هو بس
    int? banDurationDays,
    int? banDurationHours,
    bool blockSupport = false,
    bool banDevice = false,
  }) async {
    if (!canManageReports(effectiveRole, activePermissions)) return;
    final report = reports.firstWhere((r) => r.id == reportId);
    if (decision == 'delete' && report.targetType == 'message') {
      for (final conv in conversations) {
        for (final msg in conv.messages) {
          if (msg.id == report.targetId) {
            msg.isDeleted = true;
            msg.text = '';
          }
        }
      }
      report.actionTaken = 'تم حذف الرسالة';
    } else if (decision == 'ban') {
      // كل إمكانيات الحظر متاحة من البلاغ: مؤقت/دائم على الحساب،
      // أو حظر شامل على الجهاز، مع خيار قفل الدعم على المحظور.
      final reason = banReason ?? 'بلاغ مقبول من الأدمن';
      final target = userById(report.targetUserId);
      final temp = banDurationDays != null || banDurationHours != null;
      if (target.role == UserRole.superAdmin) {
        report.actionTaken = 'تعذّر الحظر — المالك محمي من الحظر';
      } else if (banDevice) {
        final res = await banDeviceForUser(
          userId: report.targetUserId,
          reason: reason,
          durationDays: banDurationDays,
          durationHours: banDurationHours,
        );
        report.actionTaken = res == 'ok'
            ? (temp ? 'تم حظر جهاز المستخدم مؤقتاً' : 'تم حظر جهاز المستخدم نهائياً')
            : 'تعذّر حظر الجهاز (محمي أو محظور أصلاً)';
      } else {
        await banUser(
          report.targetUserId,
          reason: reason,
          durationDays: banDurationDays,
          durationHours: banDurationHours,
          blockSupport: blockSupport,
        );
        report.actionTaken =
            temp ? 'تم حظر المستخدم مؤقتاً' : 'تم حظر المستخدم نهائياً';
        if (blockSupport) {
          report.actionTaken = '${report.actionTaken} — الدعم مقفول عليه';
        }
      }
    } else {
      report.actionTaken = report.targetType == 'general'
          ? 'تمت مراجعة المشكلة ✅'
          : 'تم تجاهل البلاغ';
    }
    report.adminReply =
        adminReply?.trim().isEmpty == true ? null : adminReply?.trim();
    report.status = 'resolved';
    report.reviewedBy = me.name;
    _logActivity(
        'مراجعة بلاغ', '${report.targetUserName}: ${report.actionTaken}');
    // إشعار بالقرار والرد للمُبلِّغ هو بس (مش للكل ولا لباقي المستخدمين).
    final replyPart =
        report.adminReply == null ? '' : '\nرد الأدمن: ${report.adminReply}';
    _addNotification(
      title: '✅ تمت مراجعة بلاغك',
      body: '${report.actionTaken}$replyPart',
      kind: 'system',
      targetType: 'report',
      targetId: report.id,
      targetUserId: report.reporterId,
    );
    _notifyBrowser('✅ تمت مراجعة بلاغك', '${report.actionTaken}$replyPart');
    await _saveAndNotify();
  }

  // ================= الرسائل المجدولة =================

  /// جدولة إعلان يتبعت تلقائياً في وقت معيّن.
  Future<void> scheduleBroadcast(
    String text, {
    String? targetUserId,
    required DateTime at,
  }) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return;
    scheduledMessages.add(ScheduledMessage(
      id: 'sm_${DateTime.now().millisecondsSinceEpoch}',
      text: text.trim(),
      targetUserId: targetUserId,
      targetUserName: targetUserId == null ? null : userName(targetUserId),
      scheduledAt: at,
      createdBy: me.name,
    ));
    _logActivity('جدولة إعلان',
        'هيتبعت يوم ${at.day}/${at.month} الساعة ${AppTheme.timeIsolate('${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}')}');
    await _saveAndNotify();
  }

/// إلغاء رسالة مجدولة قبل ما ييجي وقت إرسالها.
  Future<void> cancelScheduled(String id) async {
    scheduledMessages.removeWhere((s) => s.id == id);
    await _saveAndNotify();
  }

  /// فحص دوري: أي رسالة مجدولة جه وقتها بتتبعت كبث + إشعار.
  /// وأي رسالة مؤقتة انتهت بتتمسح. بيتنادى كل 20 ثانية من المؤقت.
  void _checkScheduledAndExpired() {
    final now = DateTime.now();
    var changed = false;
    // صيانة مجدولة: تفعيل تلقائي لما ييجي وقت البداية...
    if (!maintenanceMode &&
        scheduledMaintenanceStart != null &&
        !now.isBefore(scheduledMaintenanceStart!)) {
      maintenanceMode = true;
      // من غير رسالة إجبارية (1.5.3+38): شاشة الصيانة بتظهر من
      // الحالة نفسها — وأي رسالة صيانة تلقائية قديمة بتتمسح.
      unawaited(_deleteStaleMaintenanceMessages());
      _addNotification(
        title: '🔧 بدأت الصيانة المجدولة',
        body: maintenanceMessage,
        kind: 'system',
      );
      _logActivity('بدء صيانة مجدولة تلقائياً', maintenanceMessage);
      changed = true;
    }
    // ...وإلغاء تلقائي لما ييجي وقت النهاية.
    if (maintenanceMode &&
        scheduledMaintenanceEnd != null &&
        !now.isBefore(scheduledMaintenanceEnd!)) {
      maintenanceMode = false;
      maintenanceReturnAt = null;
      scheduledMaintenanceStart = null;
      scheduledMaintenanceEnd = null;
      // الصيانة اتطفت: أي رسالة صيانة تلقائية قديمة بتتمسح
      // أوتوماتيك (1.5.3+38).
      unawaited(_deleteStaleMaintenanceMessages());
      _addNotification(
        title: '✅ الصيانة المجدولة خلصت',
        body: 'التطبيق رجع يشتغل تاني — أهلاً بيك!',
        kind: 'system',
      );
      _logActivity('انتهاء صيانة مجدولة تلقائياً', '');
      changed = true;
    }
    // فك الحظر المؤقت اللي مدته خلصت (ويرجع المستخدم يدخل عادي).
    if (_expireBans()) changed = true;
    // فك حظر الجهاز المؤقت اللي مدته خلصت.
    if (_expireDeviceBan()) changed = true;
    for (final sm in scheduledMessages) {
      if (!sm.isSent && !now.isBefore(sm.scheduledAt)) {
        sm.isSent = true;
        broadcasts.insert(
          0,
          AdminBroadcast(
            id: 'bc_${sm.id}',
            targetUserId: sm.targetUserId,
            targetUserName: sm.targetUserName,
            text: sm.text,
            createdAt: now,
            fromAdminName: sm.createdBy,
          ),
        );
        _addNotification(
          title: '📢 إعلان مجدول من الإدارة',
          body: sm.text,
          kind: 'system',
          targetUserId: sm.targetUserId,
        );
        changed = true;
      }
    }
    if (_purgeExpiredMessages(now)) changed = true;
    if (_purgeExpiredStatuses()) changed = true;
    if (changed) {
      _save();
      notifyListeners();
    }
  }

  /// بدء المؤقت الدوري (من main بعد التحميل).
  /// ملاحظة: التحديث الفوري هنا محلي (ChangeNotifier) — الشاشات
  /// بتتحدث في نفس اللحظة من غير إعادة تشغيل. بين أجهزة مختلفة
  /// هيحتاج سيرفر/Firebase بعدين.
  void startScheduler() {
    _schedulerTimer?.cancel();
    _schedulerTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _checkScheduledAndExpired(),
    );
  }

  // ================= الحضور: نبضة متصل/غير متصل =================

  /// تشغيل تتبّع الحضور: بيسمع دورة حياة التطبيق (AppLifecycleState)
  /// وأحداث الويب (visibilitychange/pagehide) — وبيشغّل النبضة
  /// لو فيه جلسة فاتحة. بتتنده مرة واحدة من main().
  void startPresenceTracking() {
    if (_presenceTrackingStarted) return;
    _presenceTrackingStarted = true;
    WidgetsBinding.instance.addObserver(this);
    registerPresenceVisibilityCallbacks(
      onHidden: _onPresenceBackground,
      onVisible: _onPresenceForeground,
    );
    _maybeStartHeartbeat();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onPresenceForeground();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _onPresenceBackground();
    }
    // inactive: مقاطعة عابرة (مكالمة/تنبيه) — النبضة بتكمل عادي.
    super.didChangeAppLifecycleState(state);
  }

  /// رجوع التطبيق للمقدمة: متصل فوراً + نبضة فورية + إعادة النبضة.
  void _onPresenceForeground() {
    _presenceForeground = true;
    _markPresenceOnlineNow();
    _maybeStartHeartbeat();
  }

  /// التطبيق راح الخلفية أو التاب اتقفل: وقّف النبضة وعلّم
  /// «غير متصل» بأفضل جهد (الرفع ممكن ميلحقش قبل القفل —
  // النبضة القديمة هي الضمان: بعد 5 دقايق الكل بيشوفك غير متصل).
  void _onPresenceBackground() {
    _presenceForeground = false;
    _presenceTimer?.cancel();
    _presenceTimer = null;
    _markPresenceOfflineNow();
  }

  /// علّم نفسك متصل دلوقتي (نبضة فورية): isOnline + presenceAt.
  /// لو لسه ضاربين نبضة من أقل من دقيقتين مفيش داعي نكتب تاني
  /// (visibilitychange ودورة الحياة ممكن ينادوا مرتين لنفس الحدث).
  void _markPresenceOnlineNow() {
    if (currentUserId.isEmpty) return;
    final now = DateTime.now();
    if (me.isOnline &&
        _lastPresenceBeat != null &&
        now.difference(_lastPresenceBeat!) < presenceHeartbeatInterval) {
      return;
    }
    me.isOnline = true;
    me.presenceAt = now;
    _lastPresenceBeat = now;
    unawaited(_pushToCloud());
  }

  /// علّم نفسك غير متصل بأفضل جهد (خلفية/قفل): isOnline=false
  /// + آخر ظهور = دلوقتي، والرفع بيروح عبر pushDiff العادي.
  void _markPresenceOfflineNow() {
    if (currentUserId.isEmpty) return;
    if (!me.isOnline) return; // متعلّم غير متصل أصلاً.
    me.isOnline = false;
    me.lastSeenAt = DateTime.now();
    unawaited(_pushToCloud());
  }

  /// شغّل مؤقّت النبضة لو مش شغال — مرة واحدة بس، ولو مفيش
  /// جلسة أو التطبيق في الخلفية أو Firebase مقفول مبيشتغلش.
  void _maybeStartHeartbeat() {
    if (_presenceTimer != null) return;
    if (currentUserId.isEmpty) return;
    if (!_presenceForeground) return;
    if (!CloudSync.enabled) return;
    _presenceTimer = Timer.periodic(
      presenceHeartbeatInterval,
      (_) => _presenceHeartbeat(),
    );
  }

  /// نبضة واحدة: حدّث presenceAt وارفعه — بس لو التطبيق
  /// في المقدمة وفات على آخر نبضة دقيقتين.
  void _presenceHeartbeat() {
    if (!shouldSendHeartbeat(
      foreground: _presenceForeground,
      lastBeat: _lastPresenceBeat,
    )) {
      return;
    }
    if (currentUserId.isEmpty || !CloudSync.enabled) return;
    me.isOnline = true;
    me.presenceAt = DateTime.now();
    _lastPresenceBeat = me.presenceAt;
    unawaited(_pushToCloud());
  }

  // ================= الرسائل المؤقتة والتثبيت والنجمة =================

  /// مسح الرسائل المؤقتة اللي انتهت (بيرجع true لو مسح حاجة).
  bool _purgeExpiredMessages(DateTime now) {
    var removed = false;
    for (final conv in conversations) {
      final before = conv.messages.length;
      conv.messages
          .removeWhere((m) => m.expiresAt != null && now.isAfter(m.expiresAt!));
      if (conv.messages.length != before) removed = true;
      if (conv.pinnedMessageId != null &&
          !conv.messages.any((m) => m.id == conv.pinnedMessageId)) {
        conv.pinnedMessageId = null;
      }
    }
    return removed;
  }

  /// تثبيت رسالة مهمة فوق المحادثة (المجموعات أساساً).
  /// ميزة مقفولة: لازم تكون مفتوحة للمستخدم أو يكون أدمن/مشرف.
  Future<void> pinMessage(String conversationId, String messageId) async {
    if (!canPinMessages()) return;
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    conv.pinnedMessageId = messageId;
    await _saveAndNotify();
  }

/// فك تثبيت الرسالة المثبّتة في المحادثة دي.
  Future<void> unpinMessage(String conversationId) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    conv.pinnedMessageId = null;
    await _saveAndNotify();
  }

  /// نجمة/حفظ رسالة مميزة عندي.
  Future<void> toggleStar(String conversationId, String messageId) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    final msg = conv.messages.firstWhere((m) => m.id == messageId);
    msg.isStarred = !msg.isStarred;
    await _saveAndNotify();
  }

/// كل الرسايل اللي علّمتها بنجمة في كل المحادثات —
/// من غير الرسايل المحذوفة.
  List<ChatMessage> starredMessages() {
    final result = <ChatMessage>[];
    for (final conv in conversations) {
      result.addAll(conv.messages.where((m) => m.isStarred && !m.isDeleted));
    }
    return result;
  }

  // ================= أكواد الدعوة =================

  /// توليد كود دعوة جديد (6 حروف وأرقام) — مع تحديد مميزاته وشارة
  /// مبدئية وعدد الاستخدامات وتاريخ الانتهاء (شخص واحد أو مجموعة).
  Future<InviteCode?> generateInviteCode({
    int maxUses = 1,
    Map<String, bool>? features,
    String? badgeId,
    DateTime? expiresAt,
  }) async {
    // إدارة أكواد الدعوة للأدمن (رئيسي/معيّن) بس — المشرف يشوف بس.
    if (!canManageInvites(effectiveRole, activePermissions)) return null;
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rand = Random();
    final code =
        'CHAT-${List.generate(4, (_) => chars[rand.nextInt(chars.length)]).join()}';
    final invite = InviteCode(
      // معرّف المستند هو الكود نفسه — القواعد بتسمح بقراءة
      // مستند واحد بالـ id مش الـ list، فالكود ميتسردش.
      id: code,
      code: code,
      createdBy: me.name,
      createdAt: DateTime.now(),
      maxUses: maxUses,
      features: features ?? {},
      badgeId: badgeId,
      expiresAt: expiresAt,
    );
    inviteCodes.insert(0, invite);
    _logActivity('توليد كود دعوة', code);
    await _saveAndNotify();
    return invite;
  }

  /// تعديل كود دعوة: مميزاته، شارته، عدد الاستخدامات، تاريخ الانتهاء.
  Future<void> updateInviteCode(
    String id, {
    Map<String, bool>? features,
    String? badgeId,
    int? maxUses,
    DateTime? expiresAt,
    bool clearBadge = false,
    bool clearExpiry = false,
  }) async {
    if (!canManageInvites(effectiveRole, activePermissions)) return;
    final code = inviteCodes.firstWhere((c) => c.id == id);
    if (features != null) code.features = features;
    if (clearBadge) {
      code.badgeId = null;
    } else if (badgeId != null) {
      code.badgeId = badgeId;
    }
    if (maxUses != null && maxUses > 0) code.maxUses = maxUses;
    if (clearExpiry) {
      code.expiresAt = null;
    } else if (expiresAt != null) {
      code.expiresAt = expiresAt;
    }
    _logActivity('تعديل كود دعوة', code.code);
    await _saveAndNotify();
  }

/// تفعيل/إيقاف كود دعوة — الكود الموقوف مينفعش حد
/// يسجّل بيه لحد ما يتفعّل تاني.
  Future<void> toggleInviteCode(String id) async {
    if (!canManageInvites(effectiveRole, activePermissions)) return;
    final code = inviteCodes.firstWhere((c) => c.id == id);
    code.isActive = !code.isActive;
    await _saveAndNotify();
  }

/// حذف كود دعوة نهائياً من لوحة الأدمن.
  Future<void> deleteInviteCode(String id) async {
    if (!canManageInvites(effectiveRole, activePermissions)) return;
    inviteCodes.removeWhere((c) => c.id == id);
    await _saveAndNotify();
  }

  /// تبديل إجبارية كود الدعوة: مفتوح (أي حد ينشئ حساب ويدخل) أو
  /// إجباري (لازم كود دعوة صالح عشان إنشاء الحساب). متاح للمالك
  /// والأدمن والمشرف — وبيتسجل في سجل النشاط ويسمع فوراً على
  /// شاشة التسجيل وبوابة الدخول.
  Future<bool> setInviteRequired(bool value) async {
    if (me.role == UserRole.user &&
        !grantHas(Permissions.manageInvites)) {
      return false;
    }
    if (inviteRequired == value) return false;
    inviteRequired = value;
    _logActivity(
      value
          ? 'جعَل كود الدعوة إجبارياً للدخول'
          : 'ألغى إجبارية كود الدعوة (الدخول مفتوح لأي حد)',
      me.name,
    );
    await _saveAndNotify();
    return true;
  }

  /// الدخول بكود دعوة: ينشئ مستخدم جديد وينبّه الأدمن (تنبيه دخول جديد).
  Future<bool> joinViaInvite(String code, String name) async {
    final clean = code.trim().toUpperCase();
    InviteCode? found;
    for (final c in inviteCodes) {
      if (c.code.toUpperCase() == clean) found = c;
    }
    if (found == null || !found.isUsable) return false;
    if (name.trim().isEmpty) return false;
    final newUser = ChatUser(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      username: 'user_${DateTime.now().millisecondsSinceEpoch % 100000}',
      password:
          'inv-${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(1 << 32)}',
      role: UserRole.user,
      isOnline: true,
      lastSeenAt: DateTime.now(),
      presenceAt: DateTime.now(),
      lastDeviceId: deviceId,
      bio: 'عضو جديد 👋',
      joinedAt: DateTime.now(),
      memberNumber: nextMemberNumber(users.map((u) => u.memberNumber)),
      joinedViaInvite: true,
      inviteCodeUsed: found.code,
      inviteCodeId: found.id,
      // المميزات بتتنسخ من الكود زي ما هي — القاعدة بتتحقق
      // إنها مطابقة تماماً لمميزات مستند الكود في السحابة.
      features: Map<String, bool>.from(found.features),
      badgeIds: [
        if (found.badgeId != null) found.badgeId!,
      ],
    );
    users.add(newUser);
    found.usesCount++;
    found.usedBy = newUser.name;
    found.usedAt = DateTime.now();
    if (!found.usedByNames.contains(newUser.name)) {
      found.usedByNames.add(newUser.name);
    }
    // حساب Auth حقيقي للمستخدم الجديد (عشان القواعد تعرف هويته) —
    // من غيره مستند users و userAccess مبيتكتبوش في السحابة.
    if (CloudSync.enabled) {
      final authUid =
          await FirebaseBackend.register(newUser.username, newUser.password);
      if (authUid != null) {
        newUser.authUid = authUid;
        await CloudSync.createUserDoc(newUser.toPublicJson());
        await _linkAuthUid(authUid, newUser.id);
        await CloudSync.createProfileDoc(newUser.toProfileJson());
        await CloudSync.createUserAccess(newUser.toAccessJson());
        unawaited(FirebaseBackend.initMessaging(newUser.id));
        unawaited(ensurePushSubscription(newUser.id));
      }
    }
    // رسالة فورية بمميزات الكود.
    final openedFeatures = found.features.entries
        .where((e) => e.value)
        .map((e) => AppConstants.featureNames[e.key] ?? e.key)
        .toList();
    if (openedFeatures.isNotEmpty) {
      _addNotification(
        title: '🎟️ دخلت بكود دعوة (${found.code})',
        body: 'اتفتحت لك المميزات دي تلقائياً: ${openedFeatures.join('، ')}.',
        kind: 'system',
        targetType: 'badges',
        targetUserId: newUser.id,
      );
    }
    currentUserId = newUser.id;
    sessionUserId = newUser.id;
    hasJoined = true;
    // تنبيه دخول جديد للأدمن (بيظهر في الإشعارات وسجل النشاط).
    _addNotification(
      title: '👤 مستخدم جديد سجّل في التطبيق',
      body: '${newUser.name} دخل بكود الدعوة ${found.code}',
      kind: 'system',
      targetUserId: users
          .firstWhere((u) => u.role == UserRole.superAdmin,
              orElse: () => users.first)
          .id,
    );
    activityLog.insert(
      0,
      ActivityLogEntry(
        id: 'log_${DateTime.now().millisecondsSinceEpoch}',
        actorId: newUser.id,
        actorName: newUser.name,
        action: 'تسجيل مستخدم جديد',
        details: 'دخل بكود الدعوة ${found.code}',
        time: DateTime.now(),
      ),
    );
    await _saveAndNotify();
    return true;
  }

  // ================= الاستطلاعات =================

  /// الأدمن يعمل استطلاع داخل محادثة (سؤال + خيارات).
  Future<Poll?> createPoll(
    String conversationId,
    String question,
    List<String> options,
  ) async {
    if (me.role == UserRole.user) return null;
    final cleanOptions =
        options.map((o) => o.trim()).where((o) => o.isNotEmpty).toList();
    if (question.trim().isEmpty || cleanOptions.length < 2) return null;
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    final msgId = 'm_${DateTime.now().millisecondsSinceEpoch}';
    final poll = Poll(
      id: 'p_$msgId',
      conversationId: conversationId,
      messageId: msgId,
      question: question.trim(),
      options: cleanOptions.map((o) => PollOption(text: o)).toList(),
      createdBy: me.name,
      createdAt: DateTime.now(),
    );
    polls.add(poll);
    conv.messages.add(ChatMessage(
      id: msgId,
      senderId: currentUserId,
      text: question.trim(),
      time: DateTime.now(),
      type: MessageType.poll,
      pollId: poll.id,
      status: MessageStatus.delivered,
    ));
    await _saveAndNotify();
    return poll;
  }

/// يجيب الاستطلاع المرتبط برسالة معينة — أو null لو
/// الرسالة دي مش رسالة استطلاع.
  Poll? pollByMessageId(String messageId) {
    for (final p in polls) {
      if (p.messageId == messageId) return p;
    }
    return null;
  }

  /// التصويت (صوت واحد لكل مستخدم — يقدر يغيّره).
  Future<void> voteOnPoll(String pollId, int optionIndex) async {
    final poll = polls.firstWhere((p) => p.id == pollId);
    if (poll.isClosed) return;
    for (final option in poll.options) {
      option.voterIds.remove(currentUserId);
    }
    poll.options[optionIndex].voterIds.add(currentUserId);
    await _saveAndNotify();
  }

/// قفل استطلاع — بعدها محدش يقدر يصوّت فيه.
  Future<void> closePoll(String pollId) async {
    final poll = polls.firstWhere((p) => p.id == pollId);
    poll.isClosed = true;
    await _saveAndNotify();
  }

  // ================= البروفايل والخصوصية والأرشيف =================

  /// عدد رسائل كل مستخدم (للمستويات والشارات).
  Map<String, int> get messageCountByUser =>
      countMessagesPerUser(conversations);

  /// عدد الرسائل غير المقروءة في محادثة (لشارة العدد في القائمة).
  int unreadCount(String conversationId) {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    return _unreadIn(conv);
  }

  /// مجموع الرسائل غير المقروءة في المحادثات الفردية (لشارة
  /// العدد على تبويب «المحادثات» في الشريط السفلي).
  // الشات العالمي بيظهر في تبويب «المحادثات» (مش المجموعات)
  // فعدد رسايله غير المقروءة هنا — مش في عدّاد المجموعات
  // (عطل حي 1.5.3+39: شارة «2» على المجموعات من الشات العالمي).
  int get totalUnreadMessages => conversations
      .where((c) => !c.isGroup || c.isGlobal)
      .fold(0, (sum, c) => sum + _unreadIn(c));

  /// مجموع الرسائل غير المقروءة في المجموعات (لشارة العدد
  /// على تبويب «المجموعات»).
  int get totalUnreadGroups => conversations
      .where((c) => c.isGroup && !c.isGlobal)
      .fold(0, (sum, c) => sum + _unreadIn(c));

/// عدد الرسايل غير المقروءة في محادثة واحدة — بيعدّ
/// رسايل غيري بس اللي لسه ما اتعلمتش كمقروءة.
  int _unreadIn(Conversation c) => c.messages
      .where((m) =>
          m.senderId != currentUserId &&
          m.status != MessageStatus.read &&
          !m.isDeleted)
      .length;

  /// تحديث بيانات بروفايلي (الاسم/الحالة/النبذة/لون الصورة).
  Future<void> updateMyProfile({
    String? name,
    String? bio,
    int? avatarColorValue,
    String? avatarFrame,
  }) async {
    // تغيير الاسم يمر من changeMyName عشان يتسجل في سجل تغييرات الاسم.
    if (name != null && name.trim().isNotEmpty && name.trim() != me.name) {
      await changeMyName(name.trim());
    }
    if (bio != null) me.bio = bio;
    if (avatarColorValue != null) me.avatarColorValue = avatarColorValue;
    // اختيار الإطار الفخم للمالك بس؛ أي حد تاني بيرجع 'auto'
    // (لون دوره) حتى لو بعت قيمة ذهبية — الذهبي ملك للمالك وحده.
    if (avatarFrame != null) {
      me.avatarFrame =
          me.role == UserRole.superAdmin ? avatarFrame : 'auto';
    }
    await _saveAndNotify();
  }

  /// إعدادات الخصوصية: مين يشوف صورتي/حالتي/آخر ظهور.
  Future<void> setPrivacy({
    String? photo,
    String? status,
    String? lastSeen,
  }) async {
    if (photo != null) me.whoCanSeePhoto = photo;
    if (status != null) me.whoCanSeeStatus = status;
    if (lastSeen != null) me.whoCanSeeLastSeen = lastSeen;
    await _saveAndNotify();
  }

  /// كتم/إلغاء كتم إشعارات محادثة معينة.
  Future<void> toggleConversationMute(String conversationId) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    conv.isMuted = !conv.isMuted;
    await _saveAndNotify();
  }

  /// أرشفة/إلغاء أرشفة محادثة.
  Future<void> toggleConversationArchive(String conversationId) async {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    conv.isArchived = !conv.isArchived;
    await _saveAndNotify();
  }

/// المحادثات اللي أرشفتها (بتظهر في قسم الأرشيف مش الرئيسية).
  List<Conversation> get archivedConversations =>
      conversations.where((c) => c.isArchived).toList();

  /// حظر شخص بنفسي (قائمة المحظورين عندي) / فك الحظر.
  /// ⛔ حصانة الأدمن: محدش يقدر يحظر الأدمن إطلاقاً — لو الهدف أدمن
  /// (رئيسي أو معيّن) الدالة بترجع false والواجهة بتقول
  /// "لا يمكن حظر الأدمن".
  Future<bool> togglePersonalBlock(String userId) async {
    final target = userById(userId);
    if (isAdminUser(target)) return false; // حصانة الأدمن
    if (me.personalBlockedIds.contains(userId)) {
      me.personalBlockedIds.remove(userId);
    } else {
      me.personalBlockedIds.add(userId);
      // لو فيه طلب مراسلة معلّق بينا، يتلغي لما أحظره.
      chatRequests.removeWhere((r) =>
          (r.fromUserId == userId && r.toUserId == currentUserId) ||
          (r.fromUserId == currentUserId && r.toUserId == userId));
    }
    await _saveAndNotify();
    return true;
  }

  /// حظر مستخدم تاني من بروفايله أو من المحادثة.
  /// بيرجع: 'ok' | 'self' | 'admin' (لا يمكن حظر الأدمن) | 'already'.
  /// المحظور ما يقدرش يبعت رسايل للي حظره ولا يشوف حالاته.
  Future<String> blockUser(String userId) async {
    if (userId == currentUserId) return 'self';
    final target = userById(userId);
    if (isAdminUser(target)) return 'admin'; // ⛔ حصانة الأدمن
    if (me.personalBlockedIds.contains(userId)) return 'already';
    me.personalBlockedIds.add(userId);
    chatRequests.removeWhere((r) =>
        (r.fromUserId == userId && r.toUserId == currentUserId) ||
        (r.fromUserId == currentUserId && r.toUserId == userId));
    await _saveAndNotify();
    return 'ok';
  }

  /// فك حظر شخصي من قائمة المحظورين عندي.
  Future<void> unblockUser(String userId) async {
    me.personalBlockedIds.remove(userId);
    await _saveAndNotify();
  }

  // ================= طلبات المراسلة =================

  /// طلبات المراسلة اللي وصلتني ولسه مستنية (قبول أو حظر).
  List<ChatRequest> get pendingRequestsToMe => chatRequests
      .where((r) =>
          r.toUserId == currentUserId && r.status == ChatRequestStatus.pending)
      .toList();

  /// هل فيه طلب مراسلة معلّق بيني وبين المستخدم ده؟ (أنا اللي بعته).
  ChatRequest? pendingRequestTo(String userId) {
    for (final r in chatRequests) {
      if (r.fromUserId == currentUserId &&
          r.toUserId == userId &&
          r.status == ChatRequestStatus.pending) {
        return r;
      }
    }
    return null;
  }

  /// هل فيه شات خاص أصلاً بيني وبين المستخدم ده؟
  Conversation? dmWith(String userId) {
    for (final c in conversations) {
      if (!c.isGroup &&
          !c.isGlobal &&
          c.memberIds.contains(currentUserId) &&
          c.memberIds.contains(userId)) {
        return c;
      }
    }
    return null;
  }

  /// إرسال طلب مراسلة لشخص (من الشات العالمي أو من بروفايله).
  /// بيرجع: 'ok' | 'self' | 'exists' (فيه شات خاص أصلاً) |
  /// 'alreadySent' | 'blocked' (هو حظرك أو إنت حظرته أو الأدمن منع
  /// المحادثة بينكم).
  Future<String> sendChatRequest(String toUserId) async {
    if (toUserId == currentUserId) return 'self';
    final target = userById(toUserId);
    if (dmWith(toUserId) != null) return 'exists';
    if (pendingRequestTo(toUserId) != null) return 'alreadySent';
    if (isPersonallyBlocked(me, target) || isPairBlocked(me, target)) {
      return 'blocked';
    }
    chatRequests.insert(
      0,
      ChatRequest(
        id: 'cr_${DateTime.now().millisecondsSinceEpoch}',
        fromUserId: currentUserId,
        fromUserName: me.name,
        toUserId: toUserId,
        toUserName: target.name,
        createdAt: DateTime.now(),
      ),
    );
    _addNotification(
      title: '💬 طلب مراسلة جديد',
      body: '${me.name} عايز يكلّمك — اقبل أو احظر.',
      kind: 'message',
      targetType: 'request',
      targetId: chatRequests.first.id,
      targetUserId: toUserId,
    );
    await _saveAndNotify();
    return 'ok';
  }

  /// الرد على طلب مراسلة وصلني:
  /// - قبول: يتفتح شات خاص بيننا عادي، ويوصله إشعار بالقبول.
  /// - حظر: المرسل يتحظر فوراً (حظر شخصي) وما يقدرش يبعت تاني،
  ///   ويبان له إنه محظور.
  Future<bool> respondChatRequest(
    String requestId, {
    required bool accept,
  }) async {
    final request = chatRequests.firstWhere((r) => r.id == requestId);
    if (request.toUserId != currentUserId) return false;
    if (request.status != ChatRequestStatus.pending) return false;
    if (accept) {
      request.status = ChatRequestStatus.accepted;
      // افتح (أو أنشئ) الشات الخاص بيننا.
      if (dmWith(request.fromUserId) == null) {
        conversations.insert(
          0,
          Conversation(
            id: 'c_dm_${request.fromUserId}_$currentUserId',
            title: userName(request.fromUserId),
            memberIds: [currentUserId, request.fromUserId],
          ),
        );
      }
      _addNotification(
        title: '✅ ${me.name} قبل طلب المراسلة',
        body: 'تقدر دلوقتي تكلّمه في شات خاص.',
        kind: 'message',
        targetUserId: request.fromUserId,
      );
    } else {
      request.status = ChatRequestStatus.blocked;
      // حظر فوري للمرسل: يتحط في قائمة المحظورين عندي.
      if (!me.personalBlockedIds.contains(request.fromUserId)) {
        me.personalBlockedIds.add(request.fromUserId);
      }
      _addNotification(
        title: '🚫 تم حظرك',
        body: '${me.name} رفض طلب المراسلة وحظرك — مش هتقدر تبعت له تاني.',
        kind: 'system',
      );
    }
    await _saveAndNotify();
    return true;
  }

  // ================= حظر الشات العالمي =================

  /// حظر مستخدم من الشات العالمي بس (من لوحة الأدمن أو من بلاغ).
  /// يقدر يستخدم باقي التطبيق عادي، بس ما يقدرش يبعت في العالمي.
  Future<void> banFromGlobal(String userId) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    if (!globalBannedIds.contains(userId)) {
      globalBannedIds.add(userId);
    }
    _logActivity('حظر من الشات العالمي', userName(userId));
    await _saveAndNotify();
  }

  /// فك حظر الشات العالمي.
  Future<void> unbanFromGlobal(String userId) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    globalBannedIds.remove(userId);
    _logActivity('فك حظر الشات العالمي', userName(userId));
    await _saveAndNotify();
  }

  // ================= فك حظر بين مستخدمين (للأدمن) =================

  /// كل الحظورات بين المستخدمين في التطبيق (للأدمن):
  /// حظر شخصي + حظر محادثة من الأدمن — عشان الأدمن يشوفهم
  /// ويفك أي حظر من لوحة التحكم.
  List<
      ({
        String blockerId,
        String blockerName,
        String blockedId,
        String blockedName,
        String kind
      })> get allUserBlocks {
    final list = <({
      String blockerId,
      String blockerName,
      String blockedId,
      String blockedName,
      String kind,
    })>[];
    for (final u in users) {
      for (final blockedId in u.personalBlockedIds) {
        list.add((
          blockerId: u.id,
          blockerName: u.name,
          blockedId: blockedId,
          blockedName: userName(blockedId),
          kind: 'شخصي',
        ));
      }
    }
    for (final p in pairBlocks.where((p) => p.isActive)) {
      list.add((
        blockerId: p.userAId,
        blockerName: 'الأدمن',
        blockedId: p.userAId,
        blockedName: '${p.userAName} ↔ ${p.userBName}',
        kind: 'منع محادثة',
      ));
    }
    return list;
  }

  /// الأدمن يفك أي حظر بين أي مستخدمين (شخصي أو منع محادثة).
  Future<void> adminUnblockPair(String aId, String bId) async {
    if (!canBanUsers(effectiveRole, activePermissions)) return;
    final a = userById(aId);
    final b = userById(bId);
    a.personalBlockedIds.remove(bId);
    b.personalBlockedIds.remove(aId);
    a.blockedChatWithIds.remove(bId);
    b.blockedChatWithIds.remove(aId);
    pairBlocks.removeWhere((p) =>
        (p.userAId == aId && p.userBId == bId) ||
        (p.userAId == bId && p.userBId == aId));
    _logActivity(
      'فك حظر بين مستخدمين',
      '${a.name} ↔ ${b.name}',
    );
    await _saveAndNotify();
  }

  /// تبديل الوضع الليلي / الإشعارات.
  Future<void> setDarkMode(bool value) async {
    darkMode = value;
    await _saveAndNotify();
  }

/// تشغيل/إيقاف الإشعارات الداخلية من إعدادات «حسابي» —
/// الإشعارات الإجبارية بتوصلك حتى لو قافلها.
  Future<void> setNotificationsEnabled(bool value) async {
    notificationsEnabled = value;
    await _saveAndNotify();
  }

  /// طلب إذن إشعارات المتصفح (أول مرة بس): بيطلب من المتصفح
  /// نفسه، ولو اتوافق بتتفعّل الإشعارات الخارجية. على غير الويب
  /// بيرجع false من غير ما يعمل حاجة.
  Future<bool> requestBrowserNotifications() async {
    notificationPermissionAsked = true;
    final granted = await requestWebNotificationPermission();
    browserNotificationsEnabled = granted;
    await _saveAndNotify();
    return granted;
  }

  /// المستخدم قال «مش دلوقتي» على طلب الإذن — ما نسألوش
  /// تاني إلا من الإعدادات (بروفايلي ← إشعارات المتصفح).
  Future<void> dismissNotificationPermission() async {
    notificationPermissionAsked = true;
    await _saveAndNotify();
  }

  /// تفعيل/قفل إشعارات المتصفح من الإعدادات (التفعيل بيطلب
  /// الإذن من المتصفح لو لسه ما اتطلبش).
  Future<void> setBrowserNotificationsEnabled(bool value) async {
    if (value) {
      notificationPermissionAsked = true;
      browserNotificationsEnabled =
          await requestWebNotificationPermission();
    } else {
      browserNotificationsEnabled = false;
    }
    await _saveAndNotify();
  }

  /// إشعار متصفح (خارج التطبيق): بيشتغل بس لو المستخدم وافق
  /// على الإذن وفعّل الإشعارات من الإعدادات — ولو قافل
  /// إشعارات التطبيق أصلاً ما بيطلعش برّه كمان.
  void _notifyBrowser(String title, String body) {
    if (!browserNotificationsEnabled) return;
    if (!notificationsEnabled) return;
    showWebNotification(title, body);
  }

  /// تغيير كلمة سر حسابي: التحقق من القديمة بيتم عبر Auth
  /// (أونلاين) أو من نسخة الجهاز (أوفلاين) — والباسورد الجديد
  /// بيتخزّن في localPasswords بس (مش في قايمة المستخدمين).
  /// أقل طول لكلمة السر الجديدة — 6 لما السحابة شغالة (Firebase
  /// بيحتاج 6)، و4 أوفلاين. الرسالة في الشاشة لازم تطابق الرقم ده.
  static int get minPasswordLength => CloudSync.enabled ? 6 : 4;

  /// تغيير كلمة سر حسابي — بترجع كود نتيجة (1.5.3+44):
  /// 'ok' | 'empty' | 'too-short' | 'same' | 'wrong-current' |
  /// 'network' | 'too-many' | 'recent-login' | 'failed'.
  /// مفيش أي تغيير بيحصل على أي فشل.
  Future<String> changeAccountPassword(
      String oldPassword, String newPassword) async {
    if (oldPassword.isEmpty || newPassword.isEmpty) return 'empty';
    final newClean = newPassword.trim();
    if (newClean.length < minPasswordLength) return 'too-short';
    if (newClean == oldPassword) return 'same';
    var oldOk = false;
    if (CloudSync.enabled) {
      // الباسورد الحقيقي عند Firebase Auth — لازم يتأكد هناك.
      final check =
          await FirebaseBackend.signInCode(me.username, oldPassword);
      if (check == 'ok') {
        oldOk = true;
      } else if (check == 'wrong') {
        return 'wrong-current';
      } else {
        return check; // 'network' أو 'too-many'
      }
    } else {
      oldOk =
          oldPassword == (localPasswords[currentUserId] ?? me.password);
    }
    if (!oldOk) return 'wrong-current';
    if (CloudSync.enabled) {
      // الباسورد الحقيقي عند Firebase Auth — لازم يتغيّر هناك
      // كمان، وكل رفض بكوده (دخول قديم/شبكة/محاولات).
      final result = await FirebaseBackend.changePassword(newClean);
      if (result == 'ok') {
        // كمّل للحفظ المحلي تحت.
      } else if (result == 'requires-recent-login') {
        return 'recent-login';
      } else if (result == 'too-many-requests') {
        return 'too-many';
      } else if (result == 'network-request-failed') {
        return 'network';
      } else {
        return 'failed';
      }
    }
    localPasswords[currentUserId] = newClean;
    // مزامنة الباسورد المحلي للمستخدم (كان بيتساب قديم — خلل قديم).
    if (hasSession) me.password = newClean;
    await _saveAndNotify();
    return 'ok';
  }

  // ================= التخصيص والصيانة والسبام (إعدادات الأدمن) =================

/// تعديل اسم التطبيق ورسالة الترحيب ولونه الأساسي من
/// لوحة الأدمن — من غير تعديل كود، وبيسمع فوراً.
  Future<void> updateCustomization({
    String? name,
    String? welcome,
    int? colorValue,
  }) async {
    if (!canChangeSettings(me.role)) return;
    if (name != null && name.trim().isNotEmpty) appName = name.trim();
    if (welcome != null) welcomeMessage = welcome;
    if (colorValue != null) primaryColorValue = colorValue;
    _logActivity('تخصيص التطبيق', 'اسم/لون/رسالة ترحيب جديدة');
    await _saveAndNotify();
  }

  /// تفعيل/إلغاء وضع الصيانة — فوري: أول ما الأدمن يفعّلها، كل
  /// مستخدم فاتح التطبيق يوصله تنبيه فوراً (رسالة إجبارية + إشعار)
  /// وبعدها شاشته بتتبدل لشاشة الصيانة في نفس اللحظة (من main.dart
  /// اللي بيسمع تغييرات المخزن)، حتى لو كان في محادثة — وما يقدرش
  /// يعمل أي حاجة غير قراءة رسالة الصيانة. الأدمن بس اللي بيدخل.
  /// الإلغاء اليدوي بيرجّع التطبيق للمستخدمين فوراً بنفس الطريقة.
  /// حفظ الإعدادات فقط (من غير منطق إضافي) — للتبديلات البسيطة
  /// زي إجبارية الدعوات من لوحة التحكم.
  Future<void> saveOnly() async {
    await _saveAndNotify();
  }

  /// جدولة رسالة/إعلان: بتتبعت تلقائياً كبث + إشعار لما ييجي وقتها
  /// (المؤقت الدوري بيفحص كل 20 ثانية).
  Future<void> scheduleMessage({
    required String text,
    required DateTime at,
    String? targetUserId,
  }) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return;
    scheduledMessages.add(ScheduledMessage(
      id: 'sm_${DateTime.now().millisecondsSinceEpoch}',
      text: text.trim(),
      targetUserId: targetUserId,
      targetUserName: targetUserId == null ? null : userName(targetUserId),
      scheduledAt: at,
      createdBy: me.name,
    ));
    _logActivity('جدولة رسالة', text.trim());
    await _saveAndNotify();
  }

  /// حذف رسالة مجدولة لسه ما اتبعتتش.
  Future<void> deleteScheduledMessage(String id) async {
    if (!canBroadcast(effectiveRole, activePermissions)) return;
    scheduledMessages.removeWhere((s) => s.id == id);
    await _saveAndNotify();
  }

  /// تخصيص التطبيق من الأدمن: تغيير الاسم واللون ورسالة الترحيب
  /// بدون تعديل كود — بيسمع فوراً في كل الشاشات.
  Future<void> updateAppCustomization({
    String? appName,
    String? welcomeMessage,
    int? primaryColorValue,
  }) async {
    if (!canChangeSettings(me.role)) return;
    if (appName != null && appName.trim().isNotEmpty) {
      this.appName = appName.trim();
    }
    if (welcomeMessage != null) {
      this.welcomeMessage = welcomeMessage;
    }
    if (primaryColorValue != null) {
      this.primaryColorValue = primaryColorValue;
    }
    _logActivity('تخصيص التطبيق', 'اسم/لون/رسالة ترحيب جديدة');
    await _saveAndNotify();
  }

  /// رفع لوجو التطبيق (المالك بس — نفس صلاحية تغيير الإعدادات):
  /// بيستقبل data URL لصورة (من منتقي الملفات في الويب، مصغّرة
  /// لـ 256px تلقائياً) وبيحفظها في الإعدادات فتسمع فوراً في
  /// شاشة الترحيب وجنب اسم التطبيق.
  /// بيرجع 'ok' أو 'forbidden' أو 'invalid' أو 'tooBig'.
  Future<String> setAppLogo(String dataUrl) async {
    if (!canChangeSettings(me.role)) return 'forbidden';
    if (!dataUrl.startsWith('data:image/')) return 'invalid';
    // سقف 500KB للنص المخزّن — التخزين المحلي محدود، والصورة
    // المصغّرة (256px) بتبقى أقل من كده بكتير في العادي.
    if (dataUrl.length > 500 * 1024) return 'tooBig';
    appLogoBase64 = dataUrl;
    _logActivity('تخصيص التطبيق', 'رفع لوجو جديد للتطبيق');
    await _saveAndNotify();
    return 'ok';
  }

  /// مسح لوجو التطبيق والرجوع للعلامة الافتراضية (المالك بس).
  Future<void> clearAppLogo() async {
    if (!canChangeSettings(me.role)) return;
    appLogoBase64 = null;
    _logActivity('تخصيص التطبيق', 'مسح لوجو التطبيق');
    await _saveAndNotify();
  }

  /// مسح كل البيانات والرجوع للحالة الأولية (الأدمن الرئيسي بس).
  Future<void> clearAllData() async {
    if (me.role != UserRole.superAdmin) return;
    _seedInitial();
    _logActivity('مسح كل البيانات', 'رجوع للحالة الأولية');
    await _saveAndNotify();
  }

/// تشغيل/إيقاف وضع الصيانة (أدمن بس) — اختيارياً مع
/// رسالة توضيح ووقت الرجوع المتوقع اللي بيظهر في الشاشة.
  Future<void> setMaintenance(
    bool enabled, [
    String? message,
    DateTime? returnAt,
  ]) async {
    if (!canChangeSettings(me.role)) return;
    if (message != null && message.trim().isNotEmpty) {
      maintenanceMessage = message.trim();
    }
    if (returnAt != null) maintenanceReturnAt = returnAt;
    // وضع الصيانة سويتش حقيقي من الحالة نفسها (1.5.3+38): شاشة
    // الصيانة بتظهر من maintenanceMode بس — من غير أي مستند
    // forcedMessage. النسخة القديمة كانت بتعمل رسالة fm_maint_
    // بتفضل بعد ما الصيانة تخلص وتطلب تأكيد (عطل حي:
    // fm_maint_1795971850841). وأي رسالة صيانة تلقائية قديمة
    // بتتمسح أوتوماتيك هنا (لما تتطفي، ولما تتفعل).
    await _deleteStaleMaintenanceMessages();
    if (enabled) {
      _addNotification(
        title: '🔧 التطبيق دخل وضع الصيانة',
        body: maintenanceMessage,
        kind: 'system',
      );
    } else {
      maintenanceReturnAt = null;
      scheduledMaintenanceStart = null;
      scheduledMaintenanceEnd = null;
      _addNotification(
        title: '✅ الصيانة خلصت',
        body: 'التطبيق رجع يشتغل تاني — أهلاً بيك!',
        kind: 'system',
      );
    }
    maintenanceMode = enabled;
    _logActivity(
      enabled ? 'تفعيل وضع الصيانة' : 'إلغاء وضع الصيانة',
      maintenanceMessage,
    );
    await _saveAndNotify();
  }

  /// رسالة صيانة تلقائية قديمة؟ البادئتين دول للتوليد التلقائي بس
  /// (fm_maint_ من setMaintenance، fm_sched_ من الصيانة المجدولة)
  /// — رسايل الأدمن اليدوية (fm_) مبتتمسش أبداً.
  bool _isStaleMaintenanceMessage(ForcedMessage fm) =>
      fm.id.startsWith('fm_maint_') || fm.id.startsWith('fm_sched_');

  /// مسح أي رسالة صيانة تلقائية قديمة — من القايمة المحلية ومن
  /// السحابة مباشرة، مع كنسة احتياطية لمستندات مش في القايمة
  /// المحلية. الشيل المحلي أولاً (متزامن) — حتى لو الاستدعاء
  /// unawaited من المؤقت الدوري، القايمة بتنضف فوراً قبل الحفظ.
  Future<void> _deleteStaleMaintenanceMessages() async {
    final stale = forcedMessages.where(_isStaleMaintenanceMessage).toList();
    if (stale.isNotEmpty) {
      forcedMessages.removeWhere(_isStaleMaintenanceMessage);
    }
    for (final fm in stale) {
      try {
        await FirebaseBackend.firestore
            .collection('forcedMessages')
            .doc(fm.id)
            .delete();
      } catch (_) {}
    }
    // كنسة احتياطية: مستند قديم في السحابة مش في القايمة المحلية.
    try {
      final snap =
          await FirebaseBackend.firestore.collection('forcedMessages').get();
      for (final d in snap.docs) {
        if (d.id.startsWith('fm_maint_') || d.id.startsWith('fm_sched_')) {
          try {
            await d.reference.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// جدولة صيانة بوقت بداية ونهاية: المؤقت الدوري يفعّلها تلقائياً
  /// لما ييجي وقت البداية، ويلغيها تلقائياً لما ييجي وقت النهاية —
  /// والأدمن يقدر ينهيها يدوياً في أي وقت بـ setMaintenance(false).
  Future<void> scheduleMaintenance({
    required DateTime start,
    DateTime? end,
    String? message,
    DateTime? returnAt,
  }) async {
    if (!canChangeSettings(me.role)) return;
    scheduledMaintenanceStart = start;
    scheduledMaintenanceEnd = end;
    if (message != null && message.trim().isNotEmpty) {
      maintenanceMessage = message.trim();
    }
    if (returnAt != null) maintenanceReturnAt = returnAt;
    _logActivity(
      'جدولة صيانة',
      'من ${start.day}/${start.month} ${AppTheme.timeIsolate('${start.hour.toString().padLeft(2, '0')}:${start.minute.toString().padLeft(2, '0')}')}'
          '${end == null ? '' : ' إلى ${end.day}/${end.month} ${AppTheme.timeIsolate('${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}')}'}',
    );
    await _saveAndNotify();
  }

  /// إلغاء صيانة مجدولة قبل ما تبدأ.
  Future<void> cancelScheduledMaintenance() async {
    if (!canChangeSettings(me.role)) return;
    scheduledMaintenanceStart = null;
    scheduledMaintenanceEnd = null;
    _logActivity('إلغاء صيانة مجدولة', '');
    await _saveAndNotify();
  }

/// تعديل حدود الحماية من السبام: حد الرسايل في الدقيقة،
/// ومنع الروابط، ومنع تكرار نفس الرسالة.
  Future<void> updateSpamSettings({
    int? maxPerMinute,
    bool? links,
    bool? duplicates,
  }) async {
    if (maxPerMinute != null && maxPerMinute > 0) {
      maxMessagesPerMinute = maxPerMinute;
    }
    if (links != null) blockLinks = links;
    if (duplicates != null) blockDuplicates = duplicates;
    await _saveAndNotify();
  }

  // ================= نسخة احتياطية: تصدير واسترجاع =================

  /// تصدير نسخة احتياطية كاملة JSON (كل المحادثات والمستخدمين والإعدادات).
  String exportBackupJson() {
    final data = {
      'app': 'chat_app',
      'version': '1.0.0+1',
      'exportedAt': DateTime.now().toIso8601String(),
      'deviceBans': deviceBans.map((b) => b.toJson()).toList(),
      'users': users.map((u) {
        final m = u.toJson();
        m['password'] = '';
        return m;
      }).toList(),
      'userAccess': users.map((u) => u.toAccessJson()).toList(),
      'publicProfiles': users.map((u) => u.toProfileJson()).toList(),
      'conversations': conversations.map((c) => c.toJson()).toList(),
      'groupDirectory': groupDirectory.map((e) => e.toJson()).toList(),
      'tickets': tickets.map((t) => t.toJson()).toList(),
      'notifications': notifications.map((n) => n.toJson()).toList(),
      'banRecords': banRecords.map((b) => b.toJson()).toList(),
      'pairBlocks': pairBlocks.map((p) => p.toJson()).toList(),
      'globalBannedIds': globalBannedIds,
      'chatRequests': chatRequests.map((r) => r.toJson()).toList(),
      'nameChangeHistory': nameChangeHistory.map((r) => r.toJson()).toList(),
      'notices': notices.map((n) => n.toJson()).toList(),
      'broadcasts': broadcasts.map((b) => b.toJson()).toList(),
      'reports': reports.map((r) => r.toJson()).toList(),
      'featureRequests': featureRequests.map((r) => r.toJson()).toList(),
      'activityLog': activityLog.map((a) => a.toJson()).toList(),
      'scheduledMessages': scheduledMessages.map((s) => s.toJson()).toList(),
      'inviteCodes': inviteCodes.map((c) => c.toJson()).toList(),
      'polls': polls.map((p) => p.toJson()).toList(),
      'badgeDefs': badgeDefs.map((b) => b.toJson()).toList(),
      'forcedMessages': forcedMessages.map((f) => f.toJson()).toList(),
      'statuses': statuses.map((s) => s.toJson()).toList(),
      'rewards': rewards.map((r) => r.toJson()).toList(),
      'pointsLog': pointsLog.map((p) => p.toJson()).toList(),
      'pointsPerMessage': pointsPerMessage,
      'pointsDailyLogin': pointsDailyLogin,
      'pointsPerGroup': pointsPerGroup,
      'pointsPerBadge': pointsPerBadge,
      'pointsMessageDailyCap': pointsMessageDailyCap,
      'notificationPermissionAsked': notificationPermissionAsked,
      'browserNotificationsEnabled': browserNotificationsEnabled,
      'userThemeColorValue': userThemeColorValue,
      'bubbleRounded': bubbleRounded,
      'rolePermissions': rolePermissions,
      'blockedWords': blockedWords,
      'globalFeatures': globalFeatures,
      'appName': appName,
      'welcomeMessage': welcomeMessage,
      'primaryColorValue': primaryColorValue,
      'appLogoBase64': appLogoBase64,
      'inviteRequired': inviteRequired,
      'maintenanceMode': maintenanceMode,
      'maintenanceMessage': maintenanceMessage,
      'maintenanceReturnAt': maintenanceReturnAt?.toIso8601String(),
      'scheduledMaintenanceStart': scheduledMaintenanceStart?.toIso8601String(),
      'scheduledMaintenanceEnd': scheduledMaintenanceEnd?.toIso8601String(),
      'maxMessagesPerMinute': maxMessagesPerMinute,
      'blockLinks': blockLinks,
      'blockDuplicates': blockDuplicates,
      'adminNotificationsOff': adminNotificationsOff,
      'adminCodes': oneTimeAdminCodes.map((c) => {'id': c, 'code': c}).toList(),
      'accessGrants': accessGrants.map((g) => g.toJson()).toList(),
      'darkMode': darkMode,
      'notificationsEnabled': notificationsEnabled,
    };
    return jsonEncode(data);
  }

  /// استرجاع نسخة احتياطية من JSON (بيرجع false لو الملف مش صالح).
  Future<bool> restoreFromBackup(String jsonText) async {
    try {
      final data = jsonDecode(jsonText) as Map<String, dynamic>;
      if (data['app'] != 'chat_app') return false;
      users = (data['users'] as List)
          .map((e) => ChatUser.fromJson(e as Map<String, dynamic>))
          .toList();
      // رجّع باسوردات الجهاز ده (الدخول الأوفلاين) — الباسوردات
      // مش بتتحفظ في النسخة الاحتياطية.
      for (final u in users) {
        u.password = localPasswords[u.id] ?? '';
      }
      conversations = (data['conversations'] as List)
          .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
          .toList();
      tickets = (data['tickets'] as List? ?? [])
          .map((e) => SupportTicket.fromJson(e as Map<String, dynamic>))
          .toList();
      notifications = (data['notifications'] as List? ?? [])
          .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
          .toList();
      banRecords = (data['banRecords'] as List? ?? [])
          .map((e) => BanRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      pairBlocks = (data['pairBlocks'] as List? ?? [])
          .map((e) => PairBlock.fromJson(e as Map<String, dynamic>))
          .toList();
      globalBannedIds = (data['globalBannedIds'] as List? ?? []).cast<String>();
      chatRequests = (data['chatRequests'] as List? ?? [])
          .map((e) => ChatRequest.fromJson(e as Map<String, dynamic>))
          .toList();
      groupDirectory = (data['groupDirectory'] as List? ?? [])
          .map((e) => GroupDirectoryEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      nameChangeHistory = (data['nameChangeHistory'] as List? ?? [])
          .map((e) => NameChangeRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      notices = (data['notices'] as List? ?? [])
          .map((e) => AdminNotice.fromJson(e as Map<String, dynamic>))
          .toList();
      broadcasts = (data['broadcasts'] as List? ?? [])
          .map((e) => AdminBroadcast.fromJson(e as Map<String, dynamic>))
          .toList();
      reports = (data['reports'] as List? ?? [])
          .map((e) => Report.fromJson(e as Map<String, dynamic>))
          .toList();
      featureRequests = (data['featureRequests'] as List? ?? [])
          .map((e) => FeatureRequest.fromJson(e as Map<String, dynamic>))
          .toList();
      activityLog = (data['activityLog'] as List? ?? [])
          .map((e) => ActivityLogEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      scheduledMessages = (data['scheduledMessages'] as List? ?? [])
          .map((e) => ScheduledMessage.fromJson(e as Map<String, dynamic>))
          .toList();
      inviteCodes = (data['inviteCodes'] as List? ?? [])
          .map((e) => InviteCode.fromJson(e as Map<String, dynamic>))
          .toList();
      polls = (data['polls'] as List? ?? [])
          .map((e) => Poll.fromJson(e as Map<String, dynamic>))
          .toList();
      // كل الحقول المصدّرة لازم ترجع — قبل كده الاسترجاع كان
      // بيسقط بصمت: حظورات الأجهزة والشارات والمكافآت والنقاط
      // والصلاحيات والمزايا العامة والحالات والرسايل الإجبارية...
      deviceBans = (data['deviceBans'] as List? ?? [])
          .map((e) => DeviceBan.fromJson(e as Map<String, dynamic>))
          .toList();
      badgeDefs = (data['badgeDefs'] as List? ?? [])
          .map((e) => BadgeDef.fromJson(e as Map<String, dynamic>))
          .toList();
      forcedMessages = (data['forcedMessages'] as List? ?? [])
          .map((e) => ForcedMessage.fromJson(e as Map<String, dynamic>))
          .toList();
      statuses = (data['statuses'] as List? ?? [])
          .map((e) => StatusPost.fromJson(e as Map<String, dynamic>))
          .toList();
      rewards = (data['rewards'] as List? ?? [])
          .map((e) => Reward.fromJson(e as Map<String, dynamic>))
          .toList();
      pointsLog = (data['pointsLog'] as List? ?? [])
          .map((e) => PointsEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      pointsPerMessage = data['pointsPerMessage'] as int? ?? pointsPerMessage;
      pointsDailyLogin = data['pointsDailyLogin'] as int? ?? pointsDailyLogin;
      pointsPerGroup = data['pointsPerGroup'] as int? ?? pointsPerGroup;
      pointsPerBadge = data['pointsPerBadge'] as int? ?? pointsPerBadge;
      pointsMessageDailyCap =
          data['pointsMessageDailyCap'] as int? ?? pointsMessageDailyCap;
      notificationPermissionAsked =
          data['notificationPermissionAsked'] as bool? ??
              notificationPermissionAsked;
      browserNotificationsEnabled =
          data['browserNotificationsEnabled'] as bool? ??
              browserNotificationsEnabled;
      userThemeColorValue =
          data['userThemeColorValue'] as int? ?? userThemeColorValue;
      bubbleRounded = data['bubbleRounded'] as bool? ?? bubbleRounded;
      globalFeatures = (data['globalFeatures'] as Map<String, dynamic>?)
              ?.map((k, v) => MapEntry(k, v as bool)) ??
          globalFeatures;
      final restoredPerms = data['rolePermissions'] as Map<String, dynamic>?;
      if (restoredPerms != null && restoredPerms.isNotEmpty) {
        rolePermissions = restoredPerms.map((role, perms) => MapEntry(
              role,
              (perms as Map<String, dynamic>)
                  .map((k, v) => MapEntry(k, v as bool)),
            ));
      }
      inviteRequired = data['inviteRequired'] as bool? ?? inviteRequired;
      maintenanceMode = data['maintenanceMode'] as bool? ?? maintenanceMode;
      maintenanceMessage =
          data['maintenanceMessage'] as String? ?? maintenanceMessage;
      maintenanceReturnAt = data['maintenanceReturnAt'] == null
          ? maintenanceReturnAt
          : DateTime.tryParse(data['maintenanceReturnAt'] as String);
      scheduledMaintenanceStart = data['scheduledMaintenanceStart'] == null
          ? scheduledMaintenanceStart
          : DateTime.tryParse(data['scheduledMaintenanceStart'] as String);
      scheduledMaintenanceEnd = data['scheduledMaintenanceEnd'] == null
          ? scheduledMaintenanceEnd
          : DateTime.tryParse(data['scheduledMaintenanceEnd'] as String);
      maxMessagesPerMinute =
          data['maxMessagesPerMinute'] as int? ?? maxMessagesPerMinute;
      blockLinks = data['blockLinks'] as bool? ?? blockLinks;
      blockDuplicates = data['blockDuplicates'] as bool? ?? blockDuplicates;
      adminNotificationsOff =
          data['adminNotificationsOff'] as bool? ?? adminNotificationsOff;
      oneTimeAdminCodes = (data['adminCodes'] as List? ?? []).map((e) {
        if (e is Map) {
          return e['code'] as String? ?? e['id'] as String? ?? '';
        }
        return e.toString();
      }).where((c) => c.isNotEmpty).toList();
      if (oneTimeAdminCodes.isEmpty) {
        oneTimeAdminCodes =
            (data['oneTimeAdminCodes'] as List? ?? []).cast<String>();
      }
      accessGrants = (data['accessGrants'] as List? ?? [])
          .map((e) => AdminAccessGrant.fromJson(e as Map<String, dynamic>))
          .toList();
      darkMode = data['darkMode'] as bool? ?? darkMode;
      notificationsEnabled =
          data['notificationsEnabled'] as bool? ?? notificationsEnabled;
      blockedWords = (data['blockedWords'] as List? ?? []).cast<String>();
      appName = data['appName'] as String? ?? appName;
      if (data.containsKey('appLogoBase64')) {
        appLogoBase64 = data['appLogoBase64'] as String?;
      }
      welcomeMessage = data['welcomeMessage'] as String? ?? welcomeMessage;
      primaryColorValue =
          data['primaryColorValue'] as int? ?? primaryColorValue;
      if (!users.any((u) => u.id == currentUserId)) {
        currentUserId = AppConstants.meId;
      }
      _logActivity('استرجاع نسخة احتياطية', 'تم استرجاع كل البيانات');
      await _saveAndNotify();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ================= الحالات (تختفي بعد 24 ساعة) =================

  /// الحالات السارية دلوقتي (الأحدث أولاً).
  List<StatusPost> get activeStatuses {
    final now = DateTime.now();
    // المحظور شخصياً ما يشوفش حالات اللي حظره ولا اللي حظره يشوف حالاته.
    final list = statuses.where((s) {
      if (!now.isBefore(s.expiresAt)) return false;
      if (s.userId == currentUserId) return true;
      final author = userById(s.userId);
      return !isPersonallyBlocked(me, author);
    }).toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// هل المستخدم الحالي يقدر ينزل حالات؟
  bool get canPostStatus => hasFeature(me, AppConstants.featureStatuses);

  /// نزول حالة جديدة (نص بخلفية ملوّنة — بتختفي بعد 24 ساعة).
  Future<bool> postStatus(String text, int colorValue) async {
    if (!canPostStatus) return false;
    if (text.trim().isEmpty) return false;
    statuses.insert(
      0,
      StatusPost(
        id: 'st_${DateTime.now().millisecondsSinceEpoch}',
        userId: currentUserId,
        userName: me.name,
        text: text.trim(),
        colorValue: colorValue,
        createdAt: DateTime.now(),
      ),
    );
    await _saveAndNotify();
    return true;
  }

/// حذف حالة — بتاعتي من بروفايلي، أو أي حالة من لوحة الأدمن.
  Future<void> deleteStatus(String id) async {
    statuses.removeWhere((s) => s.id == id);
    await _saveAndNotify();
  }

  /// مسح الحالات المنتهية (أكتر من 24 ساعة).
  bool _purgeExpiredStatuses() {
    final before = statuses.length;
    statuses.removeWhere((s) => !s.isActive);
    return statuses.length != before;
  }

  // ================= تخصيص الشكل للمستخدم =================

  /// تغيير لون التطبيق (بيتحفظ وبيسمع فوراً في كل الشاشات).
  /// لو الميزة مقفولة عندك، الأدمن هو اللي بيفتحها (أو شارة بتفتحها).
  Future<bool> setUserThemeColor(int? colorValue) async {
    if (!hasFeature(me, AppConstants.featureCustomTheme)) return false;
    userThemeColorValue = colorValue;
    await _saveAndNotify();
    return true;
  }

/// تبديل شكل فقاعات الرسايل: مستديرة أو مربعة (بيتحفظ).
  Future<void> setBubbleRounded(bool value) async {
    bubbleRounded = value;
    await _saveAndNotify();
  }

  // ================= الدخول والحسابات والجلسة =================

  /// نتيجة محاولة الدخول.
  /// الجلسة بتتحفظ محلياً (SharedPreferences) فالمستخدم يفضل داخل
  /// بعد ما يقفل التطبيق ويفتحه — لحد ما يعمل تسجيل خروج.
  String? sessionUserId; // المستخدم اللي داخل دلوقتي (الجلسة المحفوظة)
/// «افتكرني» — لو متفعلة الجلسة بتتحفظ وبتدخل على طول
/// بعد ما تقفل التطبيق وتفتحه.
  bool rememberMe = true;
  // آخر مرة دخل فيها المستخدم (بتظهر في شاشة الدخول).
  DateTime? lastLoginAt;

/// هل فيه جلسة محفوظة صالحة؟ معرّف محفوظ (sessionUserId)
/// ولسه موجود فعلاً في قائمة المستخدمين.
  bool get hasSession =>
      sessionUserId != null && users.any((u) => u.id == sessionUserId);

  /// معاينة كود دعوة قبل التسجيل: بيرجع الكود لو موجود وشغال،
  /// عشان شاشة التسجيل تعرض المميزات اللي هيفتحها والشارة المبدئية.
  InviteCode? inviteCodeByCode(String code) {
    final clean = code.trim().toUpperCase();
    for (final c in inviteCodes) {
      if (c.code.toUpperCase() == clean) return c;
    }
    return null;
  }

  /// جلب كود دعوة من السحابة لما القايمة المحلية مفيهاش الكود
  /// (معاينة شاشة التسجيل) — بيتضاف للقايمة لو لقاه.
  final _inviteFetchInFlight = <String>{};
  Future<void> fetchInviteCodeByCode(String code) async {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty || clean.length < 9) return;
    if (inviteCodeByCode(clean) != null) return;
    if (!CloudSync.enabled) return;
    if (!_inviteFetchInFlight.add(clean)) return;
    try {
      final remote = await CloudSync.getInviteCodeByCode(clean);
      if (remote != null) {
        try {
          inviteCodes.insert(0, InviteCode.fromJson(remote));
          notifyListeners();
        } catch (_) {}
      }
    } finally {
      _inviteFetchInFlight.remove(clean);
    }
  }

  /// هل اسم المستخدم ده موجود أصلاً؟ (لازم يكون فريد).
  /// الأسماء القديمة (previousUsernames) محجوزة برضه — محدش
  /// يسجلها، عشان إيميل Auth بتاعها لسه مربوط بحساب قديم.
  bool usernameTaken(String username) {
    final clean = username.trim().toLowerCase();
    return users.any((u) =>
        u.username.toLowerCase() == clean ||
        u.previousUsernames.any((p) => p.toLowerCase() == clean));
  }

  /// اقتراح أسماء مستخدم بديلة متاحة (لما الاسم المطلوب يكون محجوز).
  List<String> suggestUsernames(String base) {
    final clean = base.trim().toLowerCase().replaceAll(' ', '_');
    final candidates = <String>[
      '${clean}1',
      '${clean}_1',
      '${clean}123',
      '${clean}_eg',
      '${clean}2026',
    ];
    final available = <String>[];
    for (final c in candidates) {
      if (!usernameTaken(c)) available.add(c);
      if (available.length >= 3) break;
    }
    return available;
  }

  /// تغيير اسم مستخدم (السوبر أدمن بس، من لوحة التحكم):
  /// المستخدم نفسه مبيقدرش يغيّر اسمه — اللي عايز تغيير بيتواصل
  /// مع الدعم والمالك بيغيّره من هنا. الاسم القديم بيتحفظ في
  /// previousUsernames: بيفضل محجوز (محدش يسجله)، والدخول بيجرّب
  /// إيميله القديم لو الإيميل الجديد مش لاقي حساب Auth — إيميل
  /// Auth مشتق من اسم المستخدم فمبيتغيّرش من التطبيق.
  /// بيرجع رسالة خطأ أو null لو نجح.
  Future<String?> adminChangeUsername(
      String userId, String newUsername) async {
    if (me.role != UserRole.superAdmin) {
      return 'السوبر أدمن بس اللي يقدر يغيّر اسم مستخدم';
    }
    if (!users.any((u) => u.id == userId)) {
      return 'مفيش مستخدم بالمعرّف ده';
    }
    final target = userById(userId);
    final clean = newUsername.trim();
    if (clean.length < 3) {
      return 'اسم المستخدم لازم 3 حروف على الأقل';
    }
    final sameAsCurrent =
        clean.toLowerCase() == target.username.toLowerCase();
    final reclaimingOld = target.previousUsernames
        .any((p) => p.toLowerCase() == clean.toLowerCase());
    if (!sameAsCurrent && !reclaimingOld && usernameTaken(clean)) {
      return 'اسم المستخدم ده مستخدم قبل كده، اختار اسم تاني';
    }
    final old = target.username;
    if (!sameAsCurrent && old.isNotEmpty) {
      if (!target.previousUsernames
          .any((p) => p.toLowerCase() == old.toLowerCase())) {
        target.previousUsernames.add(old);
      }
    }
    target.username = clean;
    _logActivity('تغيير اسم مستخدم', '${target.name}: $old ← $clean');
    await _saveAndNotify();
    return null;
  }

  /// إنشاء حساب جديد: الاسم، اسم مستخدم فريد، كلمة سر وتأكيدها،
  /// وكود دعوة (إجباري لو الأدمن مفعّل الدعوات، اختياري لو مش مفعّل).
  /// بيرجع رسالة خطأ أو null لو نجح.
  Future<String?> register({
    required String name,
    required String username,
    required String password,
    required String confirmPassword,
    String inviteCode = '',
    String securityAnswer = 'النيل',
  }) async {
    // الجهاز ده محظور شامل: مفيش حساب جديد من نفس الجهاز.
    if (isDeviceCurrentlyBanned) {
      return 'الجهاز ده محظور من استخدام التطبيق';
    }
    if (name.trim().isEmpty) return 'اكتب اسمك';
    if (username.trim().length < 3) {
      return 'اسم المستخدم لازم 3 حروف على الأقل';
    }
    if (usernameTaken(username)) {
      return 'اسم المستخدم ده مستخدم قبل كده، اختار اسم تاني';
    }
    // Firebase Auth بيشترط 6 حروف على الأقل — والوضع المحلي 4.
    final minPasswordLength = CloudSync.enabled ? 6 : 4;
    if (password.length < minPasswordLength) {
      return 'كلمة السر لازم $minPasswordLength حروف على الأقل';
    }
    if (password != confirmPassword) {
      return 'كلمتا السر مش متطابقين';
    }
    // كود الدعوة بيتفحص قبل إنشاء حساب Auth — لو اتعمل الحساب
    // الأول والتحقق فشل، الاسم بيتسجّل يتيم في Auth وبيتقفل للأبد.
    // الكود لو اتكتب بيتفحص حتى لو مش إجباري — من القايمة المحلية،
    // ولو مش فيها من السحابة مباشرة (القايمة ممكن لسه ما اتحمّلتش).
    InviteCode? code;
    final typedCode = inviteCode.trim();
    if (inviteRequired || typedCode.isNotEmpty) {
      code = inviteCodeByCode(typedCode);
      if (code == null && CloudSync.enabled) {
        final remote = await CloudSync.getInviteCodeByCode(typedCode);
        if (remote != null) {
          try {
            final fetched = InviteCode.fromJson(remote);
            inviteCodes.insert(0, fetched);
            code = fetched;
          } catch (_) {}
        }
      }
      if (code == null || !code.isUsable) {
        return 'كود الدعوة غلط أو ملغي — اطلب كود من الأدمن';
      }
    }
    // السحابة: إنشاء حساب Auth الحقيقي (الباسورد بيتشفّر
    // عند جوجل) — لو رجع null يبقى الاسم مستخدم في Auth أصلاً.
    String? authUid;
    if (CloudSync.enabled) {
      authUid = await FirebaseBackend.register(username, password);
      if (authUid == null) {
        return 'اسم المستخدم ده مستخدم قبل كده، اختار اسم تاني';
      }
    }
    final user = ChatUser(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      username: username.trim(),
      password: password,
      role: UserRole.user,
      authUid: authUid ?? '',
      inviteCodeId: code?.id ?? '',
      isOnline: true,
      lastSeenAt: DateTime.now(),
      presenceAt: DateTime.now(),
      lastDeviceId: deviceId,
      bio: 'عضو جديد 👋',
      joinedAt: DateTime.now(),
      memberNumber: nextMemberNumber(users.map((u) => u.memberNumber)),
      securityAnswer:
          securityAnswer.trim().isEmpty ? 'النيل' : securityAnswer.trim(),
      // لو دخل بكود دعوة: المميزات المرتبطة بالكود تتفتح له تلقائياً.
      joinedViaInvite: code != null,
      inviteCodeUsed: code?.code,
      // المميزات بتتنسخ من الكود زي ما هي (حتى الـ false) — القاعدة
      // بتتحقق إنها مطابقة تماماً لمميزات مستند الكود في السحابة.
      features: Map<String, bool>.from(code?.features ?? {}),
      badgeIds: [
        if (code?.badgeId != null) code!.badgeId!,
      ],
    );
    users.add(user);
    // احفظ الباسورد على الجهاز ده بس (للدخول الأوفلاين).
    localPasswords[user.id] = password;
    // كتابة مستند المستخدم العام أولاً (لازم يتوجد قبل ربط الـ uid —
    // القاعدة بتشترط إن authUid في المستند يساوي الـ uid بتاعي).
    if (CloudSync.enabled) {
      await CloudSync.createUserDoc(user.toPublicJson());
    }
    // ربط حساب Auth بالمستخدم المحلي (عشان قواعد Firestore تعرف دوره).
    if (authUid != null) {
      await _linkAuthUid(authUid, user.id);
      unawaited(FirebaseBackend.initMessaging(user.id));
      unawaited(ensurePushSubscription(user.id));
    }
    // البروفايل العام (بعد الربط — القاعدة بتسمح لصاحبه بس).
    if (CloudSync.enabled) {
      await CloudSync.createProfileDoc(user.toProfileJson());
    }
    // سجل الوصول (الدور/المزايا) — بالافتراضي غير المميّز، والمميزات
    // من الكود لو فيه. لو فشل (مميزات مش مطابقة للكود) بيتعمل
    // تاني من غير مميزات عشان الحساب يفضل شغال.
    if (CloudSync.enabled) {
      var created = await CloudSync.createUserAccess(user.toAccessJson());
      if (!created && user.features.isNotEmpty) {
        final fallback = user.toAccessJson()
          ..['features'] = <String, bool>{}
          ..['inviteCodeId'] = '';
        if (await CloudSync.createUserAccess(fallback)) {
          user.features = {};
        }
      }
    }
    // أي مستخدم جديد بيتضاف للشات العالمي تلقائياً.
    for (final conv in conversations) {
      if (conv.isGlobal && !conv.memberIds.contains(user.id)) {
        conv.memberIds.add(user.id);
      }
    }
    // انضمام مباشر للشات العالمي في السحابة (arrayUnion) —
    // الـ diff العادي مينفعش هنا: المحادثة موجودة أصلاً والـ set
    // الكامل هيترفض كـ update من غير عضو. ولو نجح، حدّث
    // الأساس بنسخة السحابة عشان الـ push ميحاولش ينشئها.
    if (CloudSync.enabled) {
      final joined = await CloudSync.joinConversation(
        convId: 'c_global',
        userId: user.id,
      );
      if (joined != null) _noteJoinedConversation(joined);
    }
    if (code != null) {
      code.usesCount++;
      code.usedBy = user.name;
      code.usedAt = DateTime.now();
      if (!code.usedByNames.contains(user.name)) {
        code.usedByNames.add(user.name);
      }
      // رسالة فورية: دخلت بكود دعوة واتفتحت لك المميزات دي.
      final openedFeatures = code.features.entries
          .where((e) => e.value)
          .map((e) => AppConstants.featureNames[e.key] ?? e.key)
          .toList();
      _addNotification(
        title: '🎟️ دخلت بكود دعوة (${code.code})',
        body: openedFeatures.isEmpty
            ? 'أهلاً بيك! سجّلت بالدعوة بنجاح.'
            : 'اتفتحت لك المميزات دي تلقائياً: ${openedFeatures.join('، ')}.'
                '${code.badgeId != null ? ' وكمان خدت شارة مبدئية! 🎖️' : ''}',
        kind: 'system',
        targetType: 'badges',
        targetUserId: user.id,
      );
    }
    sessionUserId = user.id;
    currentUserId = user.id;
    hasJoined = true;
    _addNotification(
      title: '👤 مستخدم جديد سجّل في التطبيق',
      body: '${user.name} (@${user.username}) أنشأ حساب جديد',
      kind: 'system',
      targetUserId: users
          .firstWhere((u) => u.role == UserRole.superAdmin,
              orElse: () => users.first)
          .id,
    );
    _logActivity('تسجيل مستخدم جديد', '${user.name} (@${user.username})');
    await _saveAndNotify();
    await _refreshAfterAuth();
    return null;
  }

  /// الدخول: اسم المستخدم + كلمة السر.
  /// بيرجع: 'ok' أو 'wrong' أو 'banned' أو 'maintenance'.
  Future<String> login({
    required String username,
    required String password,
    bool remember = true,
  }) async {
    // الجهاز ده محظور شامل: مفيش دخول خالص — حتى بحساب تاني.
    if (isDeviceCurrentlyBanned) return 'deviceBanned';
    // باسورد فاضي مرفوض دايماً — حسابات البذرة من غير باسورد
    // مزروع، فالدخول الفاضي لازم يفشل مش يطابق باسورد فاضي.
    if (password.isEmpty) return 'wrong';
    final clean = username.trim().toLowerCase();
    ChatUser? found;
    for (final u in users) {
      if (u.username.toLowerCase() == clean) found = u;
    }
    if (found == null) return 'wrong';
    // السحابة: التحقق من Firebase Auth — خطأ الشبكة والمحاولات
    // الكتير بيرجعوا بكودهم (مش 'wrong') عشان الشاشة تعرض
    // رسالة مميزة. والمحلي (من غير سحابة): الباسورد المخزّن.
    if (CloudSync.enabled) {
      final authResult = await _authCheck(username, password, found);
      if (authResult != 'ok') return authResult;
    } else if (found.password != password) {
      return 'wrong';
    }
    // ربط الـ uid الأول — عشان سجل الوصول (الحظر/الدور) يتقرا
    // من السحابة (القاعدة بتسمح لصاحب السجل بس يقراه).
    if (CloudSync.enabled) {
      await _linkAuthUid(FirebaseBackend.currentUid, found.id);
      final access = await CloudSync.getUserAccess(found.id);
      if (access != null) found.applyAccessJson(access);
      // بوت البذرة ('me') لسه من غير authUid محلي — ثبّته من
      // الجلسة الحالية عشان مستند users يتكتب صح.
      if (found.authUid.isEmpty &&
          (FirebaseBackend.currentUid ?? '').isNotEmpty) {
        found.authUid = FirebaseBackend.currentUid!;
      }
    }
    if (isUserBanned(found)) {
      // المحظور يشوف شاشة "تم حظرك" بالسبب والمدة بعد محاولة الدخول.
      currentUserId = found.id;
      sessionUserId = found.id;
      rememberMe = remember;
      await _saveAndNotify();
      return 'banned';
    }
    if (maintenanceMode &&
        found.role != UserRole.superAdmin &&
        found.role != UserRole.admin) {
      return 'maintenance';
    }
    currentUserId = found.id;
    sessionUserId = found.id;
    rememberMe = remember;
    found.isOnline = true;
    found.lastSeenAt = DateTime.now();
    found.presenceAt = DateTime.now();
    // سجّل بصمة الجهاز اللي دخل منه — عشان الأدمن يقدر يحظر جهازه.
    found.lastDeviceId = deviceId;
    lastLoginAt = DateTime.now();
    // احفظ الباسورد على الجهاز ده بس (للدخول الأوفلاين) —
    // مش بيتزامن للسحابة أبداً.
    localPasswords[found.id] = password;
    if (CloudSync.enabled) {
      unawaited(FirebaseBackend.initMessaging(found.id));
      unawaited(ensurePushSubscription(found.id));
    }
    // مكافأة الدخول اليومي: مرة واحدة في اليوم.
    _claimDailyLoginBonus();
    await _saveAndNotify();
    await _refreshAfterAuth();
    return 'ok';
  }

  /// التحقق من الباسورد عبر Firebase Auth: دخول عادي، أو فحص
  /// محلي لو الشبكة واقعة والباسورد متخزّن في الكاش.
  /// ممنوع الإنشاء التلقائي لحساب Auth من الباسورد المحلي:
  /// حساب Auth بيتعمل من شاشة التسجيل بس، والدخول من غير
  /// حساب Auth بيرفض — حتى لحساب المالك.
  /// لو الإيميل الجديد مش لاقي حساب Auth، جرّب الأسماء القديمة
  /// (previousUsernames): إيميل Auth مشتق من اسم المستخدم، فبعد
  /// تغيير الاسم من اللوحة الحساب بيفضل على الإيميل القديم.
  /// التحقق من الباسورد أونلاين — بترجع كود نتيجة (1.5.3+44):
  /// 'ok' | 'wrong' | 'network' | 'too-many'. لما السحابة
  /// شغالة مفيش رجوع للباسورد المحلي على خطأ شبكة: خطأ الشبكة
  /// بيفشل الدخول برسالة واضحة، مش دخول محلي صامت.
  Future<String> _authCheck(
    String username,
    String password,
    ChatUser user,
  ) async {
    final first = await FirebaseBackend.signInCode(username, password);
    if (first != 'wrong') return first;
    for (final oldName in user.previousUsernames) {
      final r = await FirebaseBackend.signInCode(oldName, password);
      if (r != 'wrong') return r;
    }
    return 'wrong';
  }

  /// ربط حساب Auth (uid) بالمستخدم المحلي — عشان قواعد Firestore
  /// تعرف دوره من الـ uid. best-effort (بيتعاد في كل دخول).
  Future<void> _linkAuthUid(String? uid, String userId) async {
    if (uid == null || uid.isEmpty) return;
    try {
      final user = users.firstWhere(
        (u) => u.id == userId,
        orElse: () => users.first,
      );
      await FirebaseBackend.setDoc('authUsers', uid, {
        'userId': userId,
        'username': user.username,
        'linkedAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {}
  }

  /// آخر مجموعة محادثات اتعمل لها اشتراك للرسايل — إعادة
  /// الاشتراك بتتم بس لما تتغير المجموعة (محادثة جديدة اتعملت
  /// من جهاز تاني أو من هنا)، مش مع كل تغيير واصل.
  List<String> _listenedConversationIds = [];

  /// إعادة اشتراك الاستماع الحي بمعرّفات المحادثات الحالية —
  /// بس لو المجموعة اتغيّرت فعلاً.
  void _restartListeners({bool force = false}) {
    if (!CloudSync.enabled) return;
    _startLockdownListeners();
    // من غير جلسة مفيش استماع أصلاً (خصوصية + القواعد بتمنع).
    if (currentUserId.isEmpty) {
      CloudSync.stopListeners();
      _listenedConversationIds = [];
      _convRefreshTimer?.cancel();
      return;
    }
    final ids = conversations.map((c) => c.id).toList();
    if (!force &&
        ids.length == _listenedConversationIds.length &&
        ids.toSet().containsAll(_listenedConversationIds)) {
      return;
    }
    _listenedConversationIds = ids;
    CloudSync.startListeners(
      _onRemoteChange,
      ids,
      _onMessageDoc,
      _onMessageRemoved,
      currentUserId,
      _realIsStaff(),
      isAdminViewer,
      _onConversationsChanged,
    );
  }

  /// بدء الاستماع لحالة الإغلاق + منحتي + الكود المربوط — بيتنده
  /// من _restartListeners (عند كل تغيير جلسة) فبيتحدّث لحظياً.
  /// idempotent: لو الاشتراكات شغالة لنفس المستخدم مبيعيدش حاجة.
  void _startLockdownListeners() {
    if (!CloudSync.enabled) return;
    if (_lockdownStateSub != null &&
        _lockdownListenedUserId == currentUserId) {
      return;
    }
    _lockdownStateSub?.cancel();
    _lockdownAccessSub?.cancel();
    _lockdownCodeSub?.cancel();
    _lockdownListenedUserId = currentUserId;
    final fs = FirebaseBackend.firestore;
    _lockdownStateSub = fs
        .collection('lockdown')
        .doc('state')
        .snapshots()
        .listen(_onLockdownStateDoc, onError: (_) {});
    if (currentUserId.isEmpty) {
      myLockdownAccess = null;
      myLockdownCode = null;
      return;
    }
    _lockdownAccessSub = fs
        .collection('lockdownAccess')
        .doc(currentUserId)
        .snapshots()
        .listen(_onLockdownAccessDoc, onError: (_) {});
  }

  void _onLockdownStateDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    if (!d.exists || d.data() == null) {
      lockdownState = LockdownState(enabled: false);
    } else {
      lockdownState = LockdownState.fromJson({...d.data()!, 'id': d.id});
    }
    lockdownStateKnown = true;
    notifyListeners();
  }

  void _onLockdownAccessDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    _lockdownCodeSub?.cancel();
    if (!d.exists || d.data() == null) {
      myLockdownAccess = null;
      myLockdownCode = null;
    } else {
      myLockdownAccess =
          LockdownAccess.fromJson({...d.data()!, 'id': d.id});
      final codeId = myLockdownAccess!.codeId;
      if (codeId.isNotEmpty) {
        _lockdownCodeSub = FirebaseBackend.firestore
            .collection('lockdownCodes')
            .doc(codeId)
            .snapshots()
            .listen(_onLockdownCodeDoc, onError: (_) {});
      } else {
        myLockdownCode = null;
      }
    }
    notifyListeners();
  }

  void _onLockdownCodeDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    if (!d.exists || d.data() == null) {
      myLockdownCode = null;
    } else {
      myLockdownCode = LockdownCode.fromJson({...d.data()!, 'id': d.id});
    }
    notifyListeners();
  }

  /// قراءة حالة الإغلاق مرة واحدة (قبل أول رسمة للرئيسية).
  Future<void> _fetchLockdownStateOnce() async {
    if (!CloudSync.enabled) return;
    try {
      final d = await FirebaseBackend.firestore
          .collection('lockdown')
          .doc('state')
          .get();
      if (d.exists && d.data() != null) {
        lockdownState = LockdownState.fromJson({...d.data()!, 'id': d.id});
      } else {
        lockdownState = LockdownState(enabled: false);
      }
      lockdownStateKnown = true;
    } catch (_) {}
  }

  /// قراءة محاولاتي (من غير ما تفشل العملية لو مفيش مستند).
  Future<LockdownAttempts?> _fetchLockdownAttempts() async {
    if (!CloudSync.enabled || currentUserId.isEmpty) return null;
    try {
      final d = await FirebaseBackend.firestore
          .collection('lockdownAttempts')
          .doc(currentUserId)
          .get();
      if (!d.exists || d.data() == null) return null;
      return LockdownAttempts.fromJson({...d.data()!, 'id': d.id});
    } catch (_) {
      return null;
    }
  }

  /// محاولات الكود الغلط بتاعتي — للشاشة (عشان تعرض الفاضل).
  Future<LockdownAttempts?> fetchMyLockdownAttempts() =>
      _fetchLockdownAttempts();

  /// تسجيل محاولة كود غلط: failedCount +1، وكل 5 محاولات قفل
  /// 15 دقيقة. القواعد بتفرض الزيادة بـ 1 بس.
  Future<void> _recordLockdownFailedAttempt() async {
    if (!CloudSync.enabled || currentUserId.isEmpty) return;
    try {
      final fs = FirebaseBackend.firestore;
      final ref = fs.collection('lockdownAttempts').doc(currentUserId);
      final now = DateTime.now();
      final cur = await _fetchLockdownAttempts();
      final count = (cur?.failedCount ?? 0) + 1;
      final lockedUntil = count % LockdownAttempts.maxAttempts == 0
          ? Timestamp.fromDate(now.add(LockdownAttempts.lockDuration))
          : (cur?.lockedUntil != null
              ? Timestamp.fromDate(cur!.lockedUntil!)
              : null);
      await ref.set({
        'id': currentUserId,
        'userId': currentUserId,
        'failedCount': count,
        'lockedUntil': lockedUntil,
        'lastAttemptAt': Timestamp.fromDate(now),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// استرداد كود دخول أثناء الإغلاق: قراءة الكود ← ربطه بيّا ←
  /// إنشاء المنحة. كل خطوة بيتحقق منها السيرفر (القواعد).
  Future<LockdownRedeemResult> redeemLockdownCode(String rawCode) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return LockdownRedeemResult.empty;
    if (!CloudSync.enabled || currentUserId.isEmpty) {
      return LockdownRedeemResult.failed;
    }
    // محاولاتي مقفولة؟ (فحص محلي سريع — القاعدة بتمنع القراءة كمان).
    final attempts = await _fetchLockdownAttempts();
    if (attempts != null && attempts.isLocked) {
      return LockdownRedeemResult.attemptsLocked;
    }
    // 1) قراءة الكود (get واحد بالـ id — الكود نفسه هو السر).
    LockdownCode lc;
    try {
      final d = await FirebaseBackend.firestore
          .collection('lockdownCodes')
          .doc(code)
          .get();
      if (!d.exists || d.data() == null) {
        await _recordLockdownFailedAttempt();
        return LockdownRedeemResult.wrongCode;
      }
      lc = LockdownCode.fromJson({...d.data()!, 'id': d.id});
    } catch (_) {
      return LockdownRedeemResult.failed;
    }
    if (lc.revoked) return LockdownRedeemResult.revoked;
    if (lc.isExpired) return LockdownRedeemResult.expired;
    if (lc.boundUserId != null && lc.boundUserId != currentUserId) {
      return LockdownRedeemResult.alreadyUsed;
    }
    // 2) ربط الكود بيّا (القاعدة: حقل الربط بس، والكود مش مربوط
    // بحد تاني). لو فشل، إعادة المحاولة من المستخدم هتشتغل
    // (الربط مسموح لنفس المستخدم تاني).
    try {
      await FirebaseBackend.firestore
          .collection('lockdownCodes')
          .doc(code)
          .update({'boundUserId': currentUserId});
    } catch (_) {
      return LockdownRedeemResult.failed;
    }
    // 3) إنشاء المنحة (القاعدة بتتحقق إن الكود مربوط بيّا ومش
    // ملغي ومش منتهي، وإن تاريخ الانتهاء مطابق للكود).
    final access = LockdownAccess(
      userId: currentUserId,
      codeId: code,
      grantedAt: DateTime.now(),
      expiresAt: lc.expiresAt,
    );
    try {
      await FirebaseBackend.firestore
          .collection('lockdownAccess')
          .doc(currentUserId)
          .set(_lockdownAccessFirestoreMap(access));
    } catch (_) {
      return LockdownRedeemResult.failed;
    }
    myLockdownAccess = access;
    myLockdownCode = lc;
    notifyListeners();
    return LockdownRedeemResult.ok;
  }

  /// خريطة المنحة للكتابة في Firestore — التواريخ Timestamp
  /// حقيقية (القواعد بتقارنها بـ request.time).
  Map<String, dynamic> _lockdownAccessFirestoreMap(LockdownAccess a) {
    return {
      'id': a.userId,
      'userId': a.userId,
      'codeId': a.codeId,
      'grantedAt': Timestamp.fromDate(a.grantedAt),
      'expiresAt':
          a.expiresAt == null ? null : Timestamp.fromDate(a.expiresAt!),
    };
  }

  /// تشغيل/إيقاف الإغلاق الكامل (المالك بس — القاعدة بتفرضها).
  Future<bool> setLockdownEnabled(bool enabled) async {
    if (users.isEmpty ||
        me.role != UserRole.superAdmin ||
        !CloudSync.enabled) {
      return false;
    }
    try {
      await FirebaseBackend.firestore.collection('lockdown').doc('state').set({
        'enabled': enabled,
        'enabledAt': Timestamp.fromDate(DateTime.now()),
        'enabledBy': currentUserId,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// إنشاء كود دخول جديد (المالك بس) — بيرجع الكود أو null لو فشل.
  /// آخر خطأ Firestore في إنشاء كود إغلاق (للعرض في اللوحة بدل
  /// رسالة «فشل» العامة — مثال: permission-denied).
  String? lastLockdownError;

  Future<String?> createLockdownCode({
    Duration? expiresIn,
    String note = '',
  }) async {
    if (users.isEmpty ||
        me.role != UserRole.superAdmin ||
        !CloudSync.enabled) {
      lastLockdownError = 'غير مسموح (لازم مالك + اتصال)';
      return null;
    }
    final code = LockdownCode.generate();
    final now = DateTime.now();
    final lc = LockdownCode(
      id: code,
      code: code,
      createdBy: currentUserId,
      createdAt: now,
      expiresAt: expiresIn == null ? null : now.add(expiresIn),
      note: note,
    );
    try {
      await FirebaseBackend.firestore
          .collection('lockdownCodes')
          .doc(code)
          .set(_lockdownCodeFirestoreMap(lc));
      lastLockdownError = null;
      return code;
    } catch (e) {
      lastLockdownError =
          e is FirebaseException ? e.code : e.toString();
      return null;
    }
  }

  /// إنشاء دفعة أكواد مرة واحدة (المالك بس) — بيرجع الأكواد اللي اتعملت.
  Future<List<String>> createLockdownCodesBulk(
    int count, {
    Duration? expiresIn,
    String note = '',
  }) async {
    final made = <String>[];
    for (var i = 0; i < count; i++) {
      final c = await createLockdownCode(expiresIn: expiresIn, note: note);
      if (c != null) made.add(c);
    }
    return made;
  }

  /// إلغاء كود (المالك بس) — الطرد فوري: أي منحة مبنية عليه
  /// بتتعتبر ملغية من القواعد في نفس اللحظة.
  Future<bool> revokeLockdownCode(String code) async {
    if (users.isEmpty ||
        me.role != UserRole.superAdmin ||
        !CloudSync.enabled) {
      return false;
    }
    try {
      await FirebaseBackend.firestore
          .collection('lockdownCodes')
          .doc(code.trim().toUpperCase())
          .update({
        'revoked': true,
        'revokedAt': Timestamp.fromDate(DateTime.now()),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// حذف كود نهائياً (المالك بس).
  Future<bool> deleteLockdownCode(String code) async {
    if (users.isEmpty ||
        me.role != UserRole.superAdmin ||
        !CloudSync.enabled) {
      return false;
    }
    try {
      await FirebaseBackend.firestore
          .collection('lockdownCodes')
          .doc(code.trim().toUpperCase())
          .delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> _lockdownCodeFirestoreMap(LockdownCode c) {
    return {
      'id': c.id,
      'code': c.code,
      'createdBy': c.createdBy,
      'createdAt': Timestamp.fromDate(c.createdAt),
      'expiresAt':
          c.expiresAt == null ? null : Timestamp.fromDate(c.expiresAt!),
      'boundUserId': c.boundUserId,
      'revoked': c.revoked,
      'revokedAt':
          c.revokedAt == null ? null : Timestamp.fromDate(c.revokedAt!),
      'note': c.note,
    };
  }

  Timer? _convRefreshTimer;
  bool _convRefreshing = false;
  bool _convRefreshPending = false;

  /// تحديث خفيف لبيانات المحادثات الوصفية (من استماع المحادثات):
  /// بيقرا مستندات المحادثات بس (≈3 قراءات) ويحدّث العنوان/
  /// الأعضاء/التثبيت/الكتم من غير ما يمس رسايل أي محادثة ولا
  /// يعيد قراءة باقي المجموعات. دي كانت أكبر مصدر لاستهلاك
  /// الكوتا: كل رسالة كانت بتعيد قراءة كل المجموعات + كل رسايل
  /// كل المحادثات عند كل جهاز متصل. Debounce 800ms عشان رسايل
  /// متتالية ورا بعض متعملش قراءة على كل رسالة.
  void _onConversationsChanged() {
    if (!CloudSync.enabled) return;
    _convRefreshTimer?.cancel();
    _convRefreshTimer = Timer(const Duration(milliseconds: 800), () {
      unawaited(_refreshConversationsLight());
    });
  }

  Future<void> _refreshConversationsLight() async {
    if (!CloudSync.enabled || currentUserId.isEmpty) return;
    if (_convRefreshing) {
      _convRefreshPending = true;
      return;
    }
    _convRefreshing = true;
    try {
      final metas = await CloudSync.loadConversations(
        userId: currentUserId,
        isStaff: _realIsStaff(),
      );
      _applyConversationMetas(metas);
    } finally {
      _convRefreshing = false;
      if (_convRefreshPending) {
        _convRefreshPending = false;
        _onConversationsChanged();
      }
    }
  }

  /// تطبيق بيانات محادثات وصفية جاية من السحابة على الحالة المحلية:
  /// بيحدّث العنوان/الأعضاء/التثبيت/الكتم/الأرشيف/القفل من غير
  /// ما يمس رسايل أي محادثة، وبيضيف المحادثة الجديدة. محادثة
  /// محلية مش في السحابة بتتشال بس لو كانت في أساس الـ diff
  /// (يعني كانت موجودة في السحابة قبل كده — لو جديدة محلية لسه
  /// ما اترفعتش بتتفضل). لو القايمة فاضية والمحلي فيه محادثات،
  /// القراءة بتتعتبر فاشلة وبيتخطى (عشان مسح جماعي بالغلط مستحيل).
  void _applyConversationMetas(List<Map<String, dynamic>> metas) {
    if (metas.isEmpty && conversations.isNotEmpty) return;
    var addedNew = false;
    final metaIds = <String>{};
    for (final meta in metas) {
      final id = (meta['id'] as String?) ?? '';
      if (id.isEmpty) continue;
      metaIds.add(id);
      final existing = conversations.where((c) => c.id == id).firstOrNull;
      if (existing == null) {
        conversations.add(Conversation.fromJson({...meta, 'messages': []}));
        addedNew = true;
        continue;
      }
      existing.title = meta['title'] as String? ?? existing.title;
      existing.memberIds =
          (meta['memberIds'] as List? ?? []).cast<String>();
      existing.isGroup = meta['isGroup'] as bool? ?? existing.isGroup;
      existing.isGlobal = meta['isGlobal'] as bool? ?? existing.isGlobal;
      existing.pinnedMessageId = meta['pinnedMessageId'] as String?;
      existing.isMuted = meta['isMuted'] as bool? ?? existing.isMuted;
      existing.isArchived =
          meta['isArchived'] as bool? ?? existing.isArchived;
      existing.groupPasswordHash = meta['groupPasswordHash'] as String? ??
          meta['groupPassword'] as String?;
      final overrides = meta['featureOverrides'] as Map<String, dynamic>?;
      if (overrides != null) {
        existing.featureOverrides = overrides.map(
          (k, v) => MapEntry(k, v as bool),
        );
      }
    }
    final baseIds = ((_lastCloudJson?['conversations'] as List?) ?? [])
        .map((e) => (e as Map?)?['id']?.toString() ?? '')
        .toSet();
    conversations.removeWhere(
        (c) => !metaIds.contains(c.id) && baseIds.contains(c.id));
    _applyConversationVisibility();
    // الأساس للـ diff بيتحدّث بالبيانات الوصفية الجديدة — من غيره
    // الـ push الجاي هيفتكر التعديل محلي ويعيد رفعه (وممكن
    // يترفض من القواعد ويبوّظ الباتش).
    // الأساس = اللي السحابة قالت عليه فعلاً (الميتاداتا اللي لسه
    // جاية)، من غير الرسايل: الرسايل المحلية اللي لسه ما اترفعتش
    // لو اتحطت في الأساس، الدمج الجاي هيفتكرها موجودة في السحابة
    // وياخد نسخة السحابة (من غيرها) فيمسحها من الشاشة — عطل حي
    // 1.5.3+37: رسالة mosta9 بتختفي بعد الريلود. شكل الأساس هنا
    // مطابق للي loadSnapshot بيطلّعه (مستند المحادثة مفيهوش
    // حقل رسايل أصلاً — الرسايل في subcollection).
    _lastCloudJson ??= {};
    _lastCloudJson!['conversations'] = metas
        .map((m) => {...m, 'messages': <dynamic>[]})
        .toList();
    _saveLocal();
    notifyListeners();
    if (addedNew) _restartListeners();
  }

  /// مزامنة رسايل محادثة واحدة عند فتحها (شبكة أمان بدل الفحص
  /// الدوري اللي اتلغى — كان كل 15 ثانية على كل محادثة):
  /// استعلام واحد بيرجع الرسايل الأجدد من آخر رسالة محلية بس —
  /// لو الستريم الحي مات صامتاً الرسالة توصل هنا.
  Future<void> resyncConversationMessages(String convId) async {
    if (!CloudSync.enabled) return;
    final conv =
        conversations.where((c) => c.id == convId).firstOrNull;
    if (conv == null || conv.messages.isEmpty) return;
    var last = conv.messages.first.time.toIso8601String();
    for (final m in conv.messages) {
      final t = m.time.toIso8601String();
      if (t.compareTo(last) > 0) last = t;
    }
    final fresh = await CloudSync.pollNewMessages(convId, last);
    for (final data in fresh) {
      _onMessageDoc(convId, data);
    }
  }

  /// رسالة وصلت لحظياً من السحابة (إضافة/تعديل) — بتتطبّق فوراً
  /// على المحادثة من غير ما نستنى إعادة القراءة الكاملة.
  /// الـ upsert بالمعرّف بيمنع التكرار (أول snapshot بيبعت
  /// الرسايل الموجودة كلها كـ added).
  void _onMessageDoc(String convId, Map<String, dynamic> data) {
    final conv =
        conversations.where((c) => c.id == convId).firstOrNull;
    if (conv == null) return;
    final msg = ChatMessage.fromJson(data);
    final idx = conv.messages.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      conv.messages[idx] = msg;
    } else {
      conv.messages.add(msg);
      conv.messages.sort((a, b) => a.time.compareTo(b.time));
    }
    _saveLocal();
    notifyListeners();
  }

  /// رسالة اتمسحت من السحابة — بتتشال من الشاشة فوراً.
  void _onMessageRemoved(String convId, String msgId) {
    final conv =
        conversations.where((c) => c.id == convId).firstOrNull;
    if (conv == null) return;
    conv.messages.removeWhere((m) => m.id == msgId);
    _saveLocal();
    notifyListeners();
  }

  /// بعد دخول ناجح: إعادة الاشتراك بالهوية الحقيقية (بدل المجهول)
  /// وإعادة قراءة السحابة كاملة — المجموعات المقفولة للطاقم
  /// (تذاكر/بلاغات/سجل نشاط) ما كانتش بتتقرا قبل الدخول.
  Future<void> _refreshAfterAuth() async {
    if (!CloudSync.enabled) return;
    // قسري: ستريم جديد بهوية المستخدم الحقيقي — الستريم
    // اللي اتفتح مجهولاً قبل الدخول ممكن يموت في تبديل الهوية.
    _restartListeners(force: true);
    // إعادة القراءة الكاملة بتتم في الخلفية من غير await —
    // الـ snapshot (٢٤ مجموعة) بطيء، ولو الدخول استناه
    // الواجهة بتفضل معلّقة على شاشة الدخول.
    unawaited(_onRemoteChange());
    // تأمين عضوية الشات العالمي (بيصلّح مستخدمين اتسجّلوا
    // على 1.4.3 وموصلوش لعضوية الشات في السحابة).
    await _ensureGlobalMembership();
  }

  /// سجّل محادثة انضممت ليها مباشرة في أساس الـ diff —
  /// عشان الـ push الجاي ميرجعش يحاول ينشئها من الأول.
  void _noteJoinedConversation(Map<String, dynamic> joined) {
    _lastCloudJson ??= {};
    final convs =
        ((_lastCloudJson!['conversations'] as List?) ?? []).toList();
    convs.removeWhere((e) => (e as Map?)?['id'] == joined['id']);
    convs.add(joined);
    _lastCloudJson!['conversations'] = convs;
  }

  /// مسح لمرة واحدة: إشعارات قديمة عن حسابي اختبار اتمسحوا
  /// (testuser18 — «مستخدم اختبار»، وtestuser19 — «زائر19»؛
  /// «مستخدم جديد سجّل») لسه ظاهرة للمالك. بيتشالوا من القايمة
  /// المحلية وبيتمسحوا من السحابة مباشرة (المالك يقدر يمسح
  /// إشعارات حسب القواعد)؛ وبيتعاد بعد كل دمج سحابي (مش في
  /// load() بس — load() بيشتغل قبل الدخول فالمسح كان بيتخطى)
  /// لحد ما يختفوا من السحابة نهائياً — لو المسح فشل مرة
  /// (كوتا مثلاً)، المحاولة الجاية بتكمله، والقايمة المحلية
  /// بتفضل نضيفة في كل الأحوال.
  // حارس ضد تشغيل المسح مرتين في نفس الوقت (الدمج السحابي
  // ممكن يتنادى تاني أثناء الحذف بسبب الـ listeners).
  bool _purgingStaleNotifications = false;

  Future<void> purgeStaleTestNotifications() async {
    if (!_realIsStaff() || _purgingStaleNotifications) return;
    _purgingStaleNotifications = true;
    try {
      final stale = notifications.where((n) {
        final hay = '${n.title} ${n.body}'.toLowerCase();
        return hay.contains('testuser18') ||
            hay.contains('testuser19') ||
            hay.contains('زائر18') ||
            hay.contains('زائر19');
      }).toList();
      if (stale.isEmpty) return;
      for (final n in stale) {
        try {
          await FirebaseBackend.firestore
              .collection('notifications')
              .doc(n.id)
              .delete();
        } catch (_) {}
      }
      notifications.removeWhere((n) => stale.any((s) => s.id == n.id));
      await _saveLocal();
      notifyListeners();
    } finally {
      _purgingStaleNotifications = false;
    }
  }

  /// لو المستخدم الحالي مش عضو في الشات العالمي (محلياً)،
  /// انضم مباشرة (arrayUnion) — عشان رسايله تتقبل في السحابة.
  /// لا-أوب عادي لو هو عضو أصلاً (مفيش أي كتابة).
  Future<void> _ensureGlobalMembership() async {
    if (!CloudSync.enabled || currentUserId.isEmpty) return;
    final global =
        conversations.where((c) => c.isGlobal).firstOrNull;
    if (global == null ||
        global.memberIds.contains(currentUserId)) {
      return;
    }
    final joined = await CloudSync.joinConversation(
      convId: global.id,
      userId: currentUserId,
    );
    if (joined == null) return;
    global.memberIds.add(currentUserId);
    _noteJoinedConversation(joined);
    await _saveLocal();
    notifyListeners();
  }

  /// دخول الأدمن من نفس شاشة الدخول — بحساب مسجّل مسبقاً فقط:
  /// اسم مستخدم + كلمة سر لحساب أدمن/مشرف موجود أصلاً.
  /// مفيش دخول أدمن مفتوح لأي حد: لازم الحساب يكون مسجّل ودوره
  /// أدمن (رئيسي/معيّن) أو مشرف. بيرجع: 'ok' أو 'wrong' أو
  /// 'notAdmin' (الحساب موجود بس مش أدمن) أو 'banned' أو 'maintenance'.
  /// في وضع الصيانة الأدمن بس اللي يقدر يدخل.
  Future<String> adminLogin({
    required String username,
    required String password,
  }) async {
    final clean = username.trim().toLowerCase();
    ChatUser? found;
    for (final u in users) {
      if (u.username.toLowerCase() == clean) found = u;
    }
    if (found == null) return 'wrong';
    if (CloudSync.enabled) {
      final authResult = await _authCheck(username, password, found);
      if (authResult != 'ok') return authResult;
    } else if (found.password != password) {
      return 'wrong';
    }
    if (found.role == UserRole.user) return 'notAdmin';
    if (isUserBanned(found)) {
      currentUserId = found.id;
      sessionUserId = found.id;
      await _saveAndNotify();
      return 'banned';
    }
    if (maintenanceMode) {
      // الأدمن بيدخل رغم الصيانة — عشان يديرها ويلغيها.
    }
    currentUserId = found.id;
    sessionUserId = found.id;
    rememberMe = true;
    found.isOnline = true;
    found.lastSeenAt = DateTime.now();
    found.presenceAt = DateTime.now();
    found.lastDeviceId = deviceId;
    lastLoginAt = DateTime.now();
    // احفظ الباسورد على الجهاز ده بس (للدخول الأوفلاين) —
    // مش بيتزامن للسحابة أبداً.
    localPasswords[found.id] = password;
    // احفظ الباسورد على الجهاز ده بس (للدخول الأوفلاين) —
    // مش بيتزامن للسحابة أبداً.
    localPasswords[found.id] = password;
    if (CloudSync.enabled) {
      await _linkAuthUid(FirebaseBackend.currentUid, found.id);
      unawaited(FirebaseBackend.initMessaging(found.id));
      unawaited(ensurePushSubscription(found.id));
    }
    await _saveAndNotify();
    await _refreshAfterAuth();
    return 'ok';
  }

  // ================= أكواد أدمن لمرة واحدة + إنشاء حسابات أدمن/مشرف =================

  /// أكواد أدمن خاصة لمرة واحدة: السوبر أدمن ينشئ كود، واللي معاه
  /// الكود يقدر ينشئ حساب أدمن/مشرف جديد — والكود بيتلغي بعد أول
  /// استخدام. (بديل لإنشاء الحساب مباشرة من لوحة التحكم).
  List<String> oneTimeAdminCodes = [];

  // ================= تصاريح دخول مؤقتة للوحة التحكم =================
  // المالك بينشئ تصريح (كود + صلاحيات + عدد مرات + مدة)، وصاحب
  // الكود بيدخل اللوحة من غير ما يبقى أدمن — بصلاحيات التصريح بس.
  List<AdminAccessGrant> accessGrants = [];

  /// معرّف التصريح النشط في الجلسة دي (null = مفيش جلسة تصريح).
  /// بيتسجّل في التخزين المحلي بس (مفتاح جلسة — مش في النسخة الاحتياطية).
  String? activeGrantId;

  /// توليد كود أدمن لمرة واحدة — السوبر أدمن فقط.
  Future<String?> generateAdminCode() async {
    if (me.role != UserRole.superAdmin) return null;
    final code =
        'ADMIN-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    oneTimeAdminCodes.add(code);
    _logActivity('توليد كود أدمن لمرة واحدة', code);
    await _saveAndNotify();
    return code;
  }

  /// حذف كود أدمن لمرة واحدة لسه ما استخدمش (السوبر أدمن بس).
  Future<bool> deleteAdminCode(String code) async {
    if (me.role != UserRole.superAdmin) return false;
    final removed = oneTimeAdminCodes.remove(code.toUpperCase());
    if (!removed) return false;
    _logActivity('حذف كود أدمن لمرة واحدة', code);
    await _saveAndNotify();
    return true;
  }

  // ================= تصاريح الدخول المؤقتة: الجلسة والصلاحيات الفعالة =================

  /// التصريح النشط في الجلسة دي — أو null لو مفيش جلسة تصريح
  /// أو التصريح اتلغى/انتهت مدته. ملاحظة: استنفاد عدد المرات
  /// مبيقفلش الجلسة الشغالة — هو بيمنع دخول جديد بس؛
  /// التصريح اللي اتفتح بيه الجلسة بيفضل ساري لحد ما الجلسة
  /// تخلص (خروج/إنهاء) أو المالك يلغيه أو مدته تنتهي.
  AdminAccessGrant? get activeGrant {
    final id = activeGrantId;
    if (id == null) return null;
    return accessGrants
        .where((g) => g.id == id && !g.revoked && !g.isExpired)
        .firstOrNull;
  }

  /// هل الجلسة الحالية دخول بتصريح مؤقت (مش حساب أدمن/مشرف)؟
  bool get isGrantSession => activeGrant != null;

  /// الدور الفعّال لفحص الصلاحيات: جلسة التصريح بتتعامل
  /// كأدمن معيّن (لكن بمصفوفة صلاحيات التصريح مش مصفوفة الأدمن).
  UserRole get effectiveRole =>
      isGrantSession ? UserRole.admin : me.role;

  /// مصفوفة الصلاحيات الفعّالة: في جلسة التصريح بترجع
  /// صلاحيات التصريح لكل الأدوار (عشان كل فحوصات `can*`
  /// تقراها)، وفي العادي بترجع مصفوفة الأدوار المحفوظة.
  Map<String, Map<String, bool>> get activePermissions {
    final grant = activeGrant;
    if (grant == null) {
      // المودريتور: صلاحياته فردية من سجله هو (modPermissions) —
      // مش من مصفوفة الدور. صف المودريتور في المصفوفة المحفوظة
      // مبيمنحش حاجة افتراضياً، فبنستبدله هنا بنسخة من صلاحياته.
      if (me.role == UserRole.moderator) {
        final m =
            Map<String, Map<String, bool>>.from(rolePermissions);
        m['moderator'] = {
          Permissions.manageRoles: false,
          Permissions.banUsers:
              me.modPermissions[Permissions.banUsers] ?? false,
          Permissions.verifyUsers: false,
          Permissions.broadcast: false,
          Permissions.controlUsers: false,
          Permissions.deleteAnyMessage:
              me.modPermissions[Permissions.deleteAnyMessage] ?? false,
          Permissions.replyTickets:
              me.modPermissions[Permissions.replyTickets] ?? false,
          Permissions.changeSettings: false,
          Permissions.manageFeatures: false,
          Permissions.manageBadges: false,
          Permissions.manageInvites: false,
          Permissions.viewArchive: false,
          Permissions.manageReports:
              me.modPermissions[Permissions.manageReports] ?? false,
          Permissions.muteUsers:
              me.modPermissions[Permissions.muteUsers] ?? false,
        };
        return m;
      }
      return rolePermissions;
    }
    final perms = Map<String, bool>.of(grant.permissions);
    return {
      'admin': Map<String, bool>.of(perms),
      'moderator': Map<String, bool>.of(perms),
      'user': Map<String, bool>.of(perms),
    };
  }

  /// هل جلسة التصريح دي عندها الصلاحية دي؟
  bool grantHas(String permission) =>
      activeGrant?.permissions[permission] ?? false;

  /// إنشاء تصريح دخول مؤقت — السوبر أدمن فقط.
  /// [permissions]: خريطة الصلاحيات الممنوحة (من
  /// `Permissions.grantable` — إدارة الأدوار وتغيير الإعدادات
  /// مينفعش يتمنحوا أبداً). [maxUses]: عدد مرات الدخول
  /// (1 = مرة واحدة، 0 = غير محدود). [expiresInHours]: مدة
  /// الصلاحية بالساعات (null = علطول لحد الإلغاء).
  /// بيرجع الكود الجديد أو null لو مفيش صلاحية.
  Future<String?> createAccessGrant({
    required Map<String, bool> permissions,
    int maxUses = 1,
    int? expiresInHours,
  }) async {
    if (me.role != UserRole.superAdmin) return null;
    final clean = <String, bool>{};
    for (final key in Permissions.grantable) {
      clean[key] = permissions[key] ?? false;
    }
    final code =
        'GRANT-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final grant = AdminAccessGrant(
      id: code, // معرّف المستند = الكود نفسه (عشان الاسترداد المباشر)
      code: code,
      permissions: clean,
      maxUses: maxUses,
      expiresAt: expiresInHours == null
          ? null
          : DateTime.now().add(Duration(hours: expiresInHours)),
      createdBy: me.name,
    );
    accessGrants.add(grant);
    _logActivity('إنشاء تصريح دخول مؤقت', code);
    await _saveAndNotify();
    return code;
  }

  /// إلغاء تصريح (بيبقى غير صالح فوراً — حتى لو جلسة شغالة
  /// بيه دلوقتي، اللوحة بتتقفل على صاحبها). السوبر أدمن بس.
  Future<bool> revokeAccessGrant(String id) async {
    if (me.role != UserRole.superAdmin) return false;
    final grant =
        accessGrants.where((g) => g.id == id).firstOrNull;
    if (grant == null || grant.revoked) return false;
    grant.revoked = true;
    _logActivity('إلغاء تصريح دخول مؤقت', grant.code);
    await _saveAndNotify();
    return true;
  }

  /// حذف تصريح نهائياً من القايمة (السوبر أدمن بس).
  Future<bool> deleteAccessGrant(String id) async {
    if (me.role != UserRole.superAdmin) return false;
    final before = accessGrants.length;
    accessGrants.removeWhere((g) => g.id == id);
    if (accessGrants.length == before) return false;
    _logActivity('حذف تصريح دخول مؤقت', id);
    await _saveAndNotify();
    return true;
  }

  /// الدخول بالتصريح: بيتحقق من الكود وبيفتح جلسة تصريح
  /// (وبيحسب مرة استخدام). بيرجع 'ok' أو 'invalid' أو
  /// 'revoked' أو 'expired' أو 'exhausted'. أي مستخدم مسجّل
  /// دخوله يقدر يستخدم الكود — الدخول نفسه مش محتاج دور أدمن.
  Future<String> redeemAccessGrant(String code) async {
    final clean = code.trim().toUpperCase();
    var grant = accessGrants
        .where((g) => g.code.toUpperCase() == clean)
        .firstOrNull;
    // مش في القايمة المحلية (مستخدم عادي — القواعد بتمنعه يعمل
    // list على التصاريح): اقرا التصريح مباشرة بالكود من السيرفر.
    if (grant == null) {
      final map = await CloudSync.getAccessGrantByCode(clean);
      if (map != null) {
        grant = AdminAccessGrant.fromJson(map);
        accessGrants.add(grant);
      }
    }
    if (grant == null) return 'invalid';
    if (grant.revoked) return 'revoked';
    if (grant.isExpired) return 'expired';
    if (grant.isExhausted) return 'exhausted';
    grant.usesCount += 1;
    grant.lastUsedAt = DateTime.now();
    grant.lastUsedBy =
        currentUserId.isEmpty ? 'قبل تسجيل الدخول' : me.username;
    activeGrantId = grant.id;
    _logActivity('دخول بتصريح مؤقت',
        currentUserId.isEmpty ? grant.code : '${grant.code} — ${me.name} (@${me.username})');
    await _saveAndNotify();
    // سجّل الاستخدام في السحابة مباشرة (pushDiff بيرفض كتابة
    // غير السوبر أدمن على التصاريح — القواعد بتسمح بتغيير
    // الاستخدام بس).
    unawaited(CloudSync.recordGrantUse(
      grantId: grant.id,
      usesCount: grant.usesCount,
      lastUsedAt: grant.lastUsedAt!.toIso8601String(),
      lastUsedBy: grant.lastUsedBy ?? '',
    ));
    return 'ok';
  }

  /// إنهاء جلسة التصريح (من غير ما يلغي التصريح نفسه —
  /// مراته المتبقية بتفضل صالحة). بيتنده من زرار «إنهاء
  /// الدخول» في اللوحة، ومن تسجيل الخروج تلقائياً.
  Future<void> endGrantSession() async {
    if (activeGrantId == null) return;
    activeGrantId = null;
    await _saveAndNotify();
  }

  /// إنشاء حساب أدمن/مشرف جديد من لوحة التحكم — السوبر أدمن فقط.
  /// (أو ترقية مستخدم عادي موجود بـ setUserRole).
  /// بيرجع رسالة خطأ أو null لو نجح. كل ده بيتسجل في سجل النشاط.
  Future<String?> createStaffAccount({
    required String name,
    required String username,
    required String password,
    required UserRole role, // admin أو moderator
  }) async {
    if (me.role != UserRole.superAdmin) {
      return 'السوبر أدمن بس اللي يقدر ينشئ حسابات أدمن/مشرف';
    }
    if (role == UserRole.superAdmin || role == UserRole.user) {
      return 'الدور لازم يكون أدمن أو مشرف';
    }
    if (name.trim().isEmpty) return 'اكتب الاسم';
    if (username.trim().length < 3) {
      return 'اسم المستخدم لازم 3 حروف على الأقل';
    }
    if (usernameTaken(username)) {
      return 'اسم المستخدم ده مستخدم قبل كده، اختار اسم تاني';
    }
    final minPasswordLength = CloudSync.enabled ? 6 : 4;
    if (password.length < minPasswordLength) {
      return 'كلمة السر لازم $minPasswordLength حروف على الأقل';
    }
    final user = ChatUser(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      username: username.trim(),
      password: password,
      role: role,
      joinedAt: DateTime.now(),
      memberNumber: nextMemberNumber(users.map((u) => u.memberNumber)),
    );
    users.add(user);
    for (final conv in conversations) {
      if (conv.isGlobal && !conv.memberIds.contains(user.id)) {
        conv.memberIds.add(user.id);
      }
    }
    _logActivity(
      'إنشاء حساب ${role == UserRole.admin ? 'أدمن' : 'مشرف'}',
      '${user.name} (@${user.username})',
    );
    await _saveAndNotify();
    return null;
  }

  /// استبدال كود أدمن لمرة واحدة بحساب أدمن/مشرف جديد.
  /// بيرجع رسالة خطأ أو null لو نجح (والكود بيتلغي بعد الاستخدام).
  Future<String?> redeemAdminCode({
    required String code,
    required String name,
    required String username,
    required String password,
    required UserRole role,
  }) async {
    final clean = code.trim().toUpperCase();
    if (!oneTimeAdminCodes.contains(clean)) {
      // مش في القايمة المحلية (مستخدم جديد — القواعد بتمنعه
      // يعمل list على الأكواد): اقرا الكود مباشرة من السيرفر.
      final map = await CloudSync.getAdminCode(clean);
      if (map == null) {
        return 'الكود ده غلط أو مستخدم قبل كده';
      }
    }
    if (role == UserRole.superAdmin || role == UserRole.user) {
      return 'الدور لازم يكون أدمن أو مشرف';
    }
    if (name.trim().isEmpty) return 'اكتب الاسم';
    if (username.trim().length < 3) {
      return 'اسم المستخدم لازم 3 حروف على الأقل';
    }
    if (usernameTaken(username)) {
      return 'اسم المستخدم ده مستخدم قبل كده، اختار اسم تاني';
    }
    final minPasswordLength = CloudSync.enabled ? 6 : 4;
    if (password.length < minPasswordLength) {
      return 'كلمة السر لازم $minPasswordLength حروف على الأقل';
    }
    oneTimeAdminCodes.remove(clean);
    final user = ChatUser(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      username: username.trim(),
      password: password,
      role: role,
      joinedAt: DateTime.now(),
      memberNumber: nextMemberNumber(users.map((u) => u.memberNumber)),
    );
    users.add(user);
    // احفظ الباسورد على الجهاز ده بس (للدخول الأوفلاين).
    localPasswords[user.id] = password;
    // استهلك الكود من السيرفر مباشرة (من غير pushDiff).
    unawaited(CloudSync.consumeAdminCode(clean));
    for (final conv in conversations) {
      if (conv.isGlobal && !conv.memberIds.contains(user.id)) {
        conv.memberIds.add(user.id);
      }
    }
    _logActivity(
      'إنشاء حساب ${role == UserRole.admin ? 'أدمن' : 'مشرف'} بكود لمرة واحدة',
      '${user.name} (@${user.username})',
    );
    currentUserId = user.id;
    sessionUserId = user.id;
    rememberMe = true;
    lastLoginAt = DateTime.now();
    await _saveAndNotify();
    await _refreshAfterAuth();
    return null;
  }

  /// تسجيل الخروج (بيمسح الجلسة المحفوظة).
  Future<void> logout() async {
    // اللي خارج دلوقتي: مش متصل، وآخر ظهوره = دلوقتي.
    final leaving = users.where((u) => u.id == currentUserId).firstOrNull;
    if (leaving != null) {
      leaving.isOnline = false;
      leaving.lastSeenAt = DateTime.now();
    }
    _presenceTimer?.cancel();
    _presenceTimer = null;
    sessionUserId = null;
    activeGrantId = null;
    currentUserId = '';
    if (CloudSync.enabled) {
      await FirebaseBackend.signOut();
    }
    await _save();
    notifyListeners();
  }

  // ================= إعادة تعيين =================

  /// مسح كل البيانات والرجوع للبيانات التجريبية.
  Future<void> resetAll() async {
    _seedDemo();
    await _saveAndNotify();
  }
}
