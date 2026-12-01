// chat_logic.dart — دوال منطقية نقية (من غير اعتماد على Flutter أو التخزين).
// الهدف: المنطق ده يتختبر بسهولة في flutter test، والواجهة والمخزن يستخدموه.
// دوال: فحص الكلمات المحظورة، هرم الصلاحيات، المزايا المقفولة،
// حالات التذاكر وعلامات قراءة الرسائل، الشارات، الحظر، والسبام.
import '../models/models.dart';

// ================= الكلمات المحظورة =================

/// هل النص فيه كلمة محظورة؟ (مقارنة من غير حساسية لحالة الحروف والمسافات).
bool containsBlockedWord(String text, List<String> blockedWords) {
  final normalized = text.trim().toLowerCase();
  if (normalized.isEmpty) return false;
  for (final word in blockedWords) {
    final w = word.trim().toLowerCase();
    if (w.isNotEmpty && normalized.contains(w)) return true;
  }
  return false;
}

// ================= الصلاحيات والأدوار =================

/// مفاتيح الصلاحيات (مصفوفة صلاحيات كل دور — الأدمن الرئيسي يعدّلها).
class Permissions {
  Permissions._();

  static const String manageRoles = 'manageRoles'; // ترقية/سحب أدوار
  static const String banUsers = 'banUsers'; // حظر كامل
  static const String verifyUsers = 'verifyUsers'; // توثيق
  static const String broadcast = 'broadcast'; // بث وتنبيهات
  static const String controlUsers = 'controlUsers'; // إخفاء أقسام/حظر محادثة
  static const String deleteAnyMessage = 'deleteAnyMessage'; // حذف أي رسالة مخالفة
  static const String muteUsers = 'muteUsers'; // كتم مستخدم (رسايله توصل من غير إشعار)
  static const String replyTickets = 'replyTickets'; // الرد على تذاكر خدمة العملاء
  static const String changeSettings = 'changeSettings'; // إعدادات/كلمة سر
  static const String manageFeatures = 'manageFeatures'; // فتح مزايا مقفولة
  static const String manageBadges = 'manageBadges'; // إنشاء/منح شارات
  static const String manageInvites = 'manageInvites'; // أكواد دعوة
  static const String viewArchive = 'viewArchive'; // أرشيف الأدمن
  static const String manageReports = 'manageReports'; // مراجعة البلاغات

  /// الصلاحيات اللي ينفع المالك يمنحها في تصريح دخول مؤقت:
  /// كل الصلاحيات ما عدا إدارة الأدوار وتغيير الإعدادات —
  /// الاتنين دول للمالك بس دايماً ومينفعش يتمنحوا لحد.
  static const List<String> grantable = [
    banUsers,
    verifyUsers,
    broadcast,
    controlUsers,
    deleteAnyMessage,
    replyTickets,
    manageFeatures,
    manageBadges,
    manageInvites,
    viewArchive,
    manageReports,
  ];

  /// الاسم العربي لكل صلاحية (للنماذج: تصاريح الدخول ومصفوفة الأدوار).
  static const Map<String, String> arabicNames = {
    manageRoles: 'إدارة الأدوار والترقيات',
    banUsers: 'حظر المستخدمين وفك الحظر',
    verifyUsers: 'توثيق المستخدمين',
    broadcast: 'بث وتنبيهات للكل',
    controlUsers: 'التحكم في المستخدمين والمجموعات',
    deleteAnyMessage: 'حذف أي رسالة',
    muteUsers: 'كتم مستخدم (رسايله توصل من غير إشعار)',
    replyTickets: 'الرد على تذاكر الدعم',
    changeSettings: 'تغيير الإعدادات',
    manageFeatures: 'إدارة المزايا والنقاط والمكافآت',
    manageBadges: 'إدارة الشارات ومنحها',
    manageInvites: 'إدارة أكواد الدعوة',
    viewArchive: 'عرض الأرشيف وسجل النشاط',
    manageReports: 'مراجعة البلاغات',
  };

  /// القيم الافتراضية لمصفوفة الصلاحيات (للأدمن المعيّن والمشرف).
  /// الأدمن الرئيسي (Super Admin) عنده كل حاجة دايماً ومش في المصفوفة.
  static Map<String, Map<String, bool>> defaults() {
    return {
      'admin': {
        manageRoles: false, // الترقيات للأدمن الرئيسي بس — دايماً
        banUsers: true,
        verifyUsers: true,
        broadcast: true,
        controlUsers: true,
        deleteAnyMessage: true,
        muteUsers: true,
        replyTickets: true,
        changeSettings: false,
        manageFeatures: true, // الأدمن يقدر يفتح المزايا المقفولة
        manageBadges: true,
        manageInvites: true,
        viewArchive: true,
        manageReports: true,
      },
      // المشرف: الدور نفسه مبيمنحش أي صلاحية افتراضياً — الصلاحيات
      // بتتحدد لكل مودريتور على حدة من سجله (panelAccess +
      // modPermissions) والمالك هو اللي يمنحها/يسحبها. الصف ده
      // موجود بس عشان المصفوفة تفضل مكتملة؛ الفحص الفعلي بيقرا
      // سجل المودريتور مش الصف ده.
      'moderator': {
        manageRoles: false,
        banUsers: false,
        verifyUsers: false,
        broadcast: false,
        controlUsers: false,
        deleteAnyMessage: false,
        replyTickets: false,
        changeSettings: false,
        manageFeatures: false,
        manageBadges: false,
        manageInvites: false,
        viewArchive: false,
        manageReports: false,
        muteUsers: false,
      },
    };
  }
}

/// هل الدور ده عنده الصلاحية دي؟ الأدمن الرئيسي عنده كل الصلاحيات دايماً.
bool hasPermission(
  UserRole role,
  String permission, [
  Map<String, Map<String, bool>>? matrix,
]) {
  if (role == UserRole.superAdmin) return true;
  if (role == UserRole.user) return false;
  final m = matrix ?? Permissions.defaults();
  return m[role.name]?[permission] ?? false;
}

/// هل الدور ده يقدر يغيّر صلاحيات وأدوار غيره؟ (الأدمن الرئيسي بس —
//  ومحدش يقدر يسحب صلاحياته أو يعدّل عليه أبداً).
bool canManageRoles(UserRole role) => role == UserRole.superAdmin;

/// هل الدور ده يقدر يرد على تذاكر خدمة العملاء؟ (رئيسي/أدمن/مشرف).
bool canReplyToTickets(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.replyTickets, matrix);

/// هل الدور ده يقدر يحذف أي رسالة؟ (رئيسي/أدمن/مشرف).
bool canDeleteAnyMessage(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.deleteAnyMessage, matrix);

/// هل الدور ده يقدر يكتم مستخدم؟ (رئيسي/أدمن — أو مودريتور بصلاحية فردية).
bool canMuteUsers(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.muteUsers, matrix);

/// هل الدور ده يقدر يغيّر إعدادات التطبيق وكلمة السر؟ (الأدمن الرئيسي بس).
bool canChangeSettings(UserRole role) => role == UserRole.superAdmin;

/// هل الدور ده يقدر يفتح المزايا المقفولة للمستخدمين؟ (رئيسي/أدمن).
bool canManageFeatures(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.manageFeatures, matrix);

/// هل الدور ده يقدر يحظر مستخدمين حظر كامل ويفك الحظر؟
bool canBanUsers(UserRole role, [Map<String, Map<String, bool>>? matrix]) => hasPermission(role, Permissions.banUsers, matrix);

/// هل الدور ده يقدر يوثّق مستخدمين (صح زرقاء)؟
bool canVerifyUsers(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.verifyUsers, matrix);

/// هل الدور ده يقدر يبعت بث/إعلان وتنبيهات بارزة؟
bool canBroadcast(UserRole role, [Map<String, Map<String, bool>>? matrix]) => hasPermission(role, Permissions.broadcast, matrix);

/// هل الدور ده يقدر يخفي أقسام عن مستخدمين ويحظر محادثة بين اتنين؟
bool canControlUsers(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.controlUsers, matrix);

/// هل الدور ده يقدر يدير الشارات (إنشاء/منح/سحب)؟
bool canManageBadges(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.manageBadges, matrix);

/// هل الدور ده يقدر يدير أكواد الدعوة؟
bool canManageInvites(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.manageInvites, matrix);

/// هل الدور ده يقدر يشوف أرشيف الأدمن الكامل؟
bool canViewArchive(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.viewArchive, matrix);

/// هل الدور ده يقدر يراجع البلاغات؟
bool canManageReports(UserRole role, [Map<String, Map<String, bool>>? matrix]) =>
    hasPermission(role, Permissions.manageReports, matrix);

// ================= المزايا المقفولة =================

/// هل الميزة مفعّلة للمستخدم؟ لازم تكون مفعّلة عالمياً ومفعّلة للمستخدم نفسه.
/// الأدمن الرئيسي والأدمن المعيّن عندهم كل المزايا دايماً.
bool isFeatureEnabled({
  required String feature,
  required ChatUser user,
  required Map<String, bool> globalFeatures,
}) {
  if (user.role == UserRole.superAdmin || user.role == UserRole.admin) {
    return true;
  }
  // غياب المفتاح من الخريطة العالمية = الميزة مفتوحة عالمياً (الأدمن بيقفلها صراحةً)،
  // لكن غيابه من مزايا المستخدم = مقفولة عنده (لازم الأدمن يفتحها له صراحةً).
  final globalOn = globalFeatures[feature] ?? true;
  final userOn = user.features[feature] ?? false;
  return globalOn && userOn;
}

// ================= الأدوار: الأسماء والترتيب والمظهر =================

/// الاسم العربي للدور.
String roleLabel(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return 'أدمن رئيسي 👑';
    case UserRole.admin:
      return 'أدمن';
    case UserRole.moderator:
      return 'مشرف';
    case UserRole.user:
      return 'مستخدم عادي';
  }
}

/// هل المستخدم ده من طاقم الإدارة (رئيسي/أدمن/مشرف)؟ — بيظهر
/// باسم وشكل مميزين في قوائم المستخدمين والمحادثات والبروفايل.
bool isStaffUser(ChatUser user) => user.role != UserRole.user;

/// ترتيب الدور في القوائم: الإدارة والمشرفين أولاً.
int roleOrder(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return 0;
    case UserRole.admin:
      return 1;
    case UserRole.moderator:
      return 2;
    case UserRole.user:
      return 3;
  }
}

/// الوسم الفخم اللي بيظهر جنب اسم عضو الطاقم (اسم مختلف مميز).
String staffTagLabel(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return '👑 الأدمن الرئيسي';
    case UserRole.admin:
      return '⚙️ أدمن';
    case UserRole.moderator:
      return '🛡️ مشرف';
    case UserRole.user:
      return '';
  }
}

/// عدد الأعضاء بصيغة عربية سليمة: 1 «عضو واحد»، 2 «عضوان»،
/// 3–10 «N أعضاء»، 11+ «N عضواً» — بدل «1 أعضاء» الغلط.
String membersCountLabel(int count) {
  if (count == 1) return 'عضو واحد';
  if (count == 2) return 'عضوان';
  if (count >= 3 && count <= 10) return '$count أعضاء';
  return '$count عضواً';
}

/// وصف مختصر لدور عضو الطاقم (بيظهر في البانر الفخم في البروفايل).
String staffDescription(UserRole role) {
  switch (role) {
    case UserRole.superAdmin:
      return 'الأدمن الرئيسي — صاحب التطبيق، بيتحكم في كل حاجة وبيعين الإدارة والمشرفين.';
    case UserRole.admin:
      return 'أدمن معيّن من الأدمن الرئيسي — بيدير المستخدمين والمزايا والإشعارات.';
    case UserRole.moderator:
      return 'مشرف التطبيق — بيساعد الأدمن، بيرد على خدمة العملاء، وبيحذف الرسايل المخالفة.';
    case UserRole.user:
      return '';
  }
}

// ================= الحضور (متصل/غير متصل) =================

/// مدة النبضة: كل دقيقتين وإنت فاتح التطبيق بس (مرئي/في المقدمة).
const presenceHeartbeatInterval = Duration(minutes: 2);

/// بعد 5 دقايق من غير نبضة المستخدم يتحسب غير متصل،
/// وبيظهر «آخر ظهور من كذا» بدل النقطة الخضرا.
const presenceStaleAfter = Duration(minutes: 5);

/// هل المستخدم متصل فعلاً؟ متصل بس لو علم isOnline مرفوع
/// والنبضة (presenceAt) أحدث من 5 دقايق — ده اللي بيمنع
/// «الأخضر المعلّق» لما حد يقفل التاب أو الموبايل من غير
/// ما يخرج. لو مفيش نبضة أصلاً (نسخة قديمة لسه متحدّثتش،
/// النبضة بتبدأ مع الدخول في النسخة الجديدة) بنصدّق علم
/// isOnline مؤقتاً لحد ما المستخدم يحدّث — عشان مفيش حد
/// فاتح فعلاً يبان غير متصل غلط في فترة الانتقال.
bool isActuallyOnline({
  required bool isOnline,
  DateTime? presenceAt,
  DateTime? now,
}) {
  if (!isOnline) return false;
  if (presenceAt == null) return true;
  final at = now ?? DateTime.now();
  return at.difference(presenceAt) <= presenceStaleAfter;
}

/// هل نبعت نبضة حضور دلوقتي؟ لا وإنت في الخلفية، ولا لو
/// النبضة اللي فاتت لسه أجدد من دقيقتين — الكتابة للنبضة
/// بس، ومفيش كتابة لو الحالة متغيرتش.
bool shouldSendHeartbeat({
  required bool foreground,
  DateTime? lastBeat,
  DateTime? now,
}) {
  if (!foreground) return false;
  if (lastBeat == null) return true;
  final at = now ?? DateTime.now();
  return at.difference(lastBeat) >= presenceHeartbeatInterval;
}

/// نص "آخر نشاط" في البروفايل:
/// - لو المستخدم فاتح دلوقتي (متصل) → "متصل الآن 🟢" — مش آخر وقت قديم.
/// - وإلا: الوقت اللي فات من آخر ظهور (أو آخر رسالة بعتها لو مفيش آخر ظهور).
/// - لو آخر ظهور مخفي عن اللي بيشوف → "مخفي 🔒".
String lastActivityLabel({
  required bool isOnline,
  DateTime? lastSeenAt,
  DateTime? lastMessageAt,
  bool hidden = false,
  DateTime? presenceAt,
  DateTime? now,
}) {
  if (hidden) return 'مخفي 🔒';
  if (isActuallyOnline(isOnline: isOnline, presenceAt: presenceAt, now: now)) {
    return 'متصل الآن 🟢';
  }
  // «آخر ظهور» العام = النبضة (أحدث إشارة عامة)، وبعدها
  // lastSeenAt (خاص — موجود لصاحب البروفايل بس)، وبعدها
  // آخر رسالة بعتها.
  final last = presenceAt ?? lastSeenAt ?? lastMessageAt;
  if (last == null) return 'لسه مفيش نشاط';
  final diff = (now ?? DateTime.now()).difference(last);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'من ${diff.inMinutes} دقيقة';
  if (diff.inHours < 24) return 'من ${diff.inHours} ساعة';
  return 'من ${diff.inDays} يوم';
}

// ================= لوحة الأدمن وقوائم المستخدمين =================

/// مجموعات أقسام لوحة الأدمن في الصفحة الرئيسية للوحة:
/// كل مجموعة عنوان + أقسامها — وبتتفلتر تلقائياً على الأقسام
/// المتاحة للدور اللي داخل (المشرف بيشوف مجموعاته بس، ومجموعة
/// «التحكم والحماية» بتختفي عنده لأنها مش متاحة ليه).
List<({String title, List<String> labels})> adminDashboardGroups(
  List<String> availableLabels,
) {
  const groups = <({String title, List<String> labels})>[
    (
      title: '👥 الناس والمحادثات',
      labels: ['المستخدمون', 'المجموعات', 'البلاغات', 'الأرشيف'],
    ),
    (
      title: '🎧 الدعم والتواصل',
      labels: ['التذاكر', 'الإشعارات', 'الدعوات', 'المجدولة والصيانة'],
    ),
    (
      title: '🔐 التحكم والحماية',
      labels: [
        'المزايا',
        'الشارات',
        'النقاط والمكافآت',
        'الكلمات والسبام',
        'الإغلاق الكامل',
      ],
    ),
    (
      title: '⚙️ النظام',
      labels: ['نظرة عامة', 'النشاط', 'الإعدادات'],
    ),
  ];
  return groups
      .map((g) => (
            title: g.title,
            labels: g.labels.where(availableLabels.contains).toList(),
          ))
      .where((g) => g.labels.isNotEmpty)
      .toList();
}

/// هل المظهر الفخم للمالك ظاهر؟ المالك (الأدمن الرئيسي) بيبان
/// بإطار ذهبي وتاج 👑 في كل مكان — إلا لو هو نفسه خفى المظهر
/// (بيبان مستخدم عادي من غير أي تمييز فخم).
bool ownerLuxuryVisible(ChatUser user) =>
    user.role == UserRole.superAdmin && !user.hideLuxuryLook;

/// قائمة المستخدمين الظاهرة للي بيشوفها: الأدمن الرئيسي لو خفى نفسه
/// بيختفي من القوائم عند المستخدمين العاديين، لكن طاقم الإدارة
/// بيفضل شايفه (بعلامة «مخفي») وهو نفسه بيشوف نفسه عادي.
/// الترتيب: الإدارة والمشرفين أولاً، بعدين المتصلين، بعدين بالاسم.
List<ChatUser> visibleUsersFor(List<ChatUser> users, ChatUser viewer) {
  final staffViewer = isStaffUser(viewer);
  final list = users.where((u) {
    if (u.isHiddenFromUsers && !staffViewer && u.id != viewer.id) {
      return false;
    }
    return true;
  }).toList();
  list.sort((a, b) {
    // المالك لو مخفي مظهره الفخم بيتعامل في الترتيب كمستخدم عادي.
    int orderOf(ChatUser u) => u.role == UserRole.superAdmin && u.hideLuxuryLook
        ? 3
        : roleOrder(u.role);
    final order = orderOf(a).compareTo(orderOf(b));
    if (order != 0) return order;
    final aOnline =
        isActuallyOnline(isOnline: a.isOnline, presenceAt: a.presenceAt);
    final bOnline =
        isActuallyOnline(isOnline: b.isOnline, presenceAt: b.presenceAt);
    if (aOnline != bOnline) return aOnline ? -1 : 1;
    return a.name.compareTo(b.name);
  });
  return list;
}

// ================= التذاكر وحالات الرسايل =================

/// الاسم العربي لحالة التذكرة.
String ticketStatusLabel(TicketStatus status) {
  switch (status) {
    case TicketStatus.open:
      return 'جديدة';
    case TicketStatus.ai:
      return 'عند الـ AI';
    case TicketStatus.inProgress:
      return 'قيد المعالجة';
    case TicketStatus.waitingAdmin:
      return 'بانتظار الأدمن';
    case TicketStatus.resolved:
      return 'تم الحل ✅';
    case TicketStatus.closed:
      return 'مغلقة';
  }
}

/// الحالة التالية للتذكرة (جديدة ← عند الـ AI ← بانتظار الأدمن ←
/// قيد المعالجة ← تم الحل ← مغلقة ← جديدة من جديد).
TicketStatus nextTicketStatus(TicketStatus status) {
  switch (status) {
    case TicketStatus.open:
      return TicketStatus.ai;
    case TicketStatus.ai:
      return TicketStatus.waitingAdmin;
    case TicketStatus.waitingAdmin:
      return TicketStatus.inProgress;
    case TicketStatus.inProgress:
      return TicketStatus.resolved;
    case TicketStatus.resolved:
      return TicketStatus.closed;
    case TicketStatus.closed:
      return TicketStatus.open;
  }
}

/// وصف علامة القراءة: صح واحدة = اتبعتت، صحين رمادي = اتسلمت، صحين أزرق = اتقرأت.
String messageStatusLabel(MessageStatus status) {
  switch (status) {
    case MessageStatus.sent:
      return 'تم الإرسال';
    case MessageStatus.delivered:
      return 'تم التسليم';
    case MessageStatus.read:
      return 'مقروءة';
  }
}

// ================= الحظر (بين اتنين / شخصي / أدمن / أقسام) =================

/// هل المحادثة بين الاتنين محظورة؟ (أي طرف مانع التاني).
bool isPairBlocked(ChatUser a, ChatUser b) {
  return a.blockedChatWithIds.contains(b.id) ||
      b.blockedChatWithIds.contains(a.id);
}

/// هل واحد من الاتنين حظر التاني بنفسه (حظر شخصي من البروفايل)؟
/// المحظور شخصياً ما يقدرش يبعت رسايل ولا يشوف حالات اللي حظره.
bool isPersonallyBlocked(ChatUser a, ChatUser b) {
  return a.personalBlockedIds.contains(b.id) ||
      b.personalBlockedIds.contains(a.id);
}

/// هل المستخدم ده أدمن (رئيسي أو معيّن)؟ — محدش يقدر يحظره إطلاقاً.
bool isAdminUser(ChatUser user) =>
    user.role == UserRole.superAdmin || user.role == UserRole.admin;

/// هل القسم ده مخفي عن المستخدم؟ (من لوحة الأدمن).
bool isSectionHidden(ChatUser user, String section) =>
    user.hiddenSections.contains(section);

/// هل المستخدم محظور حظر كامل ساري دلوقتي؟ (مع احتساب انتهاء الحظر المؤقت).
bool isUserBanned(ChatUser user, [DateTime? now]) {
  if (!user.isBanned) return false;
  if (user.banUntil == null) return true; // دائم
  return (now ?? DateTime.now()).isBefore(user.banUntil!);
}

/// وصف الحظر للعرض في شاشة "تم حظرك" ولوحة الأدمن.
String banLabel(ChatUser user) {
  if (!isUserBanned(user)) return 'غير محظور';
  if (user.banUntil == null) return 'حظر دائم';
  return 'حظر مؤقت';
}

// ================= الأرشيف والإحصائيات =================

/// فلترة رسائل الأرشيف في لوحة الأدمن: حسب المُرسل، المجموعة/المحادثة،
/// نوع الرسالة، ونطاق التاريخ. كل الفلاتر اختيارية (null = الكل).
List<ChatMessage> filterArchiveMessages({
  required List<Conversation> conversations,
  String? senderId,
  String? conversationId,
  MessageType? type,
  DateTime? from,
  DateTime? to,
  String? query,
}) {
  final result = <ChatMessage>[];
  for (final conv in conversations) {
    if (conversationId != null && conv.id != conversationId) continue;
    for (final msg in conv.messages) {
      if (senderId != null && msg.senderId != senderId) continue;
      if (type != null && msg.type != type) continue;
      if (from != null && msg.time.isBefore(from)) continue;
      if (to != null && msg.time.isAfter(to)) continue;
      if (query != null &&
          query.trim().isNotEmpty &&
          !msg.text.toLowerCase().contains(query.trim().toLowerCase())) {
        continue;
      }
      result.add(msg);
    }
  }
  result.sort((a, b) => b.time.compareTo(a.time)); // الأحدث أولاً
  return result;
}

/// عدد الرسائل اللي اتبعتت النهاردة (لإحصائيات لوحة الأدمن).
int countTodayMessages(List<Conversation> conversations, [DateTime? now]) {
  final day = now ?? DateTime.now();
  // بداية النهاردة (12 نص الليل) — أي رسالة من بعدها بتتحسب ضمن رسايل النهاردة.
  final start = DateTime(day.year, day.month, day.day);
  var count = 0;
  for (final conv in conversations) {
    for (final msg in conv.messages) {
      if (!msg.time.isBefore(start)) count++;
    }
  }
  return count;
}

// ================= حماية السبام =================

/// هل النص فيه رابط؟ (حماية من السبام: منع الروابط).
bool containsLink(String text) {
  final lower = text.toLowerCase();
  return lower.contains('http://') ||
      lower.contains('https://') ||
      lower.contains('www.') ||
      lower.contains('.com') ||
      lower.contains('.net') ||
      lower.contains('.ly');
}

/// هل الرسالة تكرار للرسالة اللي قبلها مباشرة؟ (حماية من السبام).
bool isDuplicateMessage(String text, String? lastText) {
  if (lastText == null) return false;
  return text.trim().isNotEmpty && text.trim() == lastText.trim();
}

/// عدد الرسائل المبعوتة خلال آخر N ثانية (لحد الرسائل في الدقيقة).
int countRecentMessages(List<DateTime> sentTimes, int withinSeconds,
    [DateTime? now]) {
  final current = now ?? DateTime.now();
  final cutoff = current.subtract(Duration(seconds: withinSeconds));
  return sentTimes.where((t) => t.isAfter(cutoff)).length;
}

// ================= إحصائيات النشاط =================

/// عدد رسائل كل مستخدم (لرسم "أكثر المستخدمين نشاطاً").
Map<String, int> countMessagesPerUser(List<Conversation> conversations) {
  final counts = <String, int>{};
  for (final conv in conversations) {
    for (final msg in conv.messages) {
      if (msg.isDeleted) continue;
      counts[msg.senderId] = (counts[msg.senderId] ?? 0) + 1;
    }
  }
  return counts;
}

/// عدد الرسائل في كل يوم من آخر 7 أيام (للرسم البياني).
/// بيرجع قائمة من 7 عناصر: الأقدم أولاً، كل عنصر (اليوم، العدد).
List<MapEntry<DateTime, int>> messagesLast7Days(
    List<Conversation> conversations,
    [DateTime? now]) {
  final today = now ?? DateTime.now();
  final days = <MapEntry<DateTime, int>>[];
  // من 6 أيام فاتوا لحد النهاردة (الأقدم أولاً في القائمة).
  for (var i = 6; i >= 0; i--) {
    final day = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: i));
    final next = day.add(const Duration(days: 1));
    var count = 0;
    for (final conv in conversations) {
      for (final msg in conv.messages) {
        if (!msg.time.isBefore(day) && msg.time.isBefore(next)) {
          count++;
        }
      }
    }
    days.add(MapEntry(day, count));
  }
  return days;
}

// ================= المستويات والشارات والمزايا =================

/// مستوى المستخدم حسب عدد رسائله: برونزي/فضي/ذهبي + لقب ونجوم.
/// (label: اللقب، tier: برونزي/فضي/ذهبي/جديد، stars: عدد النجوم 0-3)
({String label, String tier, int stars}) userLevel(int messageCount) {
  if (messageCount >= 100) {
    return (label: 'أسطورة الشات', tier: 'ذهبي', stars: 3);
  }
  if (messageCount >= 50) {
    return (label: 'نشط جداً', tier: 'ذهبي', stars: 2);
  }
  if (messageCount >= 20) {
    return (label: 'نشط', tier: 'فضي', stars: 2);
  }
  if (messageCount >= 5) {
    return (label: 'عضو نشط', tier: 'برونزي', stars: 1);
  }
  return (label: 'عضو جديد', tier: 'جديد', stars: 0);
}

/// مستوى النقاط: لقب + أيقونة + النقاط المطلوبة للمستوى الجاي + التقدّم.
/// المستويات: 0 جديد 🌱، 100 نشط ⚡، 300 مميز ⭐، 600 خبير 💎، 1000 أسطورة 👑.
({String label, String icon, int nextAt, double progress}) pointsLevel(
    int points) {
  const levels = [
    (at: 0, label: 'جديد', icon: '🌱'),
    (at: 100, label: 'نشط', icon: '⚡'),
    (at: 300, label: 'مميز', icon: '⭐'),
    (at: 600, label: 'خبير', icon: '💎'),
    (at: 1000, label: 'أسطورة', icon: '👑'),
  ];
  var current = levels.first;
  var next = levels.last;
  // بيمشي على المستويات بالترتيب: current = أعلى مستوى وصلّه المستخدم،
  // وnext = أول مستوى لسه ما وصلّوش (عشان يتحسب التقدّم ليه).
  for (var i = 0; i < levels.length; i++) {
    if (points >= levels[i].at) current = levels[i];
    if (points < levels[i].at) {
      next = levels[i];
      break;
    }
  }
  if (points >= levels.last.at) {
    return (label: current.label, icon: current.icon, nextAt: current.at, progress: 1.0);
  }
  final span = next.at - current.at;
  final progress = span <= 0 ? 1.0 : (points - current.at) / span;
  return (
    label: current.label,
    icon: current.icon,
    nextAt: next.at,
    progress: progress.clamp(0.0, 1.0),
  );
}

/// شرح كل شارة (بيظهر لما المستخدم يضغط على الشارة).
String badgeExplanation(String badge) {
  switch (badge) {
    case 'verified':
      return 'علامة التوثيق (صح زرقاء): الأدمن أكّد إن الحساب ده رسمي وموثوق.';
    case 'gold':
      return 'المستوى الذهبي: بعت 50 رسالة أو أكتر — من أنشط أعضاء التطبيق.';
    case 'silver':
      return 'المستوى الفضي: بعت 20 رسالة أو أكتر — عضو نشط ومتفاعل.';
    case 'bronze':
      return 'المستوى البرونزي: بعت 5 رسائل أو أكتر — بداية التفاعل.';
    case 'admin':
      return 'شارة الأدمن: ده أدمن التطبيق ومسؤول عن إدارته والإشراف عليه.';
    case 'moderator':
      return 'شارة المشرف: بيساعد الأدمن في الرد على خدمة العملاء وحذف الرسائل المخالفة.';
    default:
      return 'شارة في التطبيق.';
  }
}

/// شرح قصير للميزة — بيتبعت للمستخدم لما تتفتح له الميزة.
/// ("تقدر دلوقتي تعمل كذا" — مع زر "جرّبها" في الإشعار).
String featureUnlockMessage(String feature) {
  switch (feature) {
    case 'sendImages':
      return 'اتفتحت لك ميزة إرسال الصور 📷: تقدر دلوقتي تبعت صور في أي محادثة من أيقونة الصورة جنب صندوق الكتابة.';
    case 'createGroups':
      return 'اتفتحت لك ميزة إنشاء المجموعات 👥: تقدر دلوقتي تعمل مجموعة جديدة من زر + وتضيف أصحابك فيها.';
    case 'voiceMessages':
      return 'اتفتحت لك ميزة الرسائل الصوتية 🎤: تقدر دلوقتي تبعت رسالة صوتية من أيقونة المايك في المحادثة.';
    case 'pinMessages':
      return 'اتفتحت لك ميزة تثبيت الرسائل 📌: تقدر دلوقتي تثبّت أي رسالة مهمة فوق المحادثة بالضغط المطوّل عليها.';
    case 'ephemeralMessages':
      return 'اتفتحت لك ميزة الرسائل المؤقتة ⏳: تقدر دلوقتي تبعت رسالة بتختفي لوحدها بعد وقت تحدده من أيقونة الساعة.';
    case 'customTheme':
      return 'اتفتحت لك ميزة تخصيص الشكل 🎨: تقدر دلوقتي تغيّر لون التطبيق وشكل الفقاعات والوضع الليلي من "حسابي".';
    case 'savedMessages':
      return 'اتفتحت لك ميزة حفظ الرسائل المهمة ⭐: تقدر دلوقتي تحفظ أي رسالة بالضغط المطوّل عليها وترجع لها من "الرسائل المحفوظة".';
    case 'statuses':
      return 'اتفتحت لك ميزة الحالات 📸: تقدر دلوقتي تنزل حالة (نص بخلفية ملوّنة) وتختفي بعد 24 ساعة.';
    default:
      return 'اتفتحت لك ميزة جديدة — جرّبها دلوقتي!';
  }
}

/// رسالة قفل الميزة (مع السبب اللي كتبه الأدمن).
String featureLockMessage(String feature, [String reason = '']) {
  final name = featureUnlockMessage(feature);
  // بياخد الجزء اللي قبل النقطتين بس (اسم الميزة المختصر من رسالة الفتح).
  final short = name.split(':').first;
  return 'اتقفلت عندك ميزة $short 🔒'
      '${reason.isNotEmpty ? ' — السبب: $reason' : ' — كلّم الأدمن لو محتاجها تاني.'}';
}

/// الشارة اليدوية (manual) لا تُمنح تلقائياً أبداً.
/// شارة «قديم العضوية» ممنوحة بالغلط؟ (1.5.3+42) — الشارة
/// موجودة بس تاريخ الانضمام معروف وحقيقي وأقل من 30 يوم.
/// التاريخ «مش معروف» (2026/1/1) بيتخطى — مفيش دليل إن
/// المنح غلط (التاريخ الحقيقي ممكن يكون قديم).
/// معرّفات المستخدمين التجريبيين (بذرة الاختبار) — عمرهم ما
/// يبقوا في بيانات الإنتاج (السحابة أو الكاش). معرّفات
/// المستخدمين الحقيقيين بتبقى 'me' أو 'u_<millis>' فالتمييز آمن.
const demoUserIds = {'ahmed', 'sara', 'omar', 'laila', 'karim'};

/// محادثات تجريبية بس (بذرة الاختبار).
const demoConversationIds = {'c_ahmed', 'c_sara', 'c_omar', 'c_group'};

/// شيل بيانات تجريبية من قوائم الإنتاج (pure — للاختبار):
/// مستخدمين تجريبيين + محادثاتهم + معرّفاتهم من كل memberIds.
void stripDemoState(
  List<ChatUser> users,
  List<Conversation> conversations,
) {
  users.removeWhere((u) => demoUserIds.contains(u.id));
  conversations
      .removeWhere((c) => demoConversationIds.contains(c.id));
  for (final c in conversations) {
    c.memberIds.removeWhere((id) => demoUserIds.contains(id));
  }
}

bool hasWrongVeteranBadge({
  required List<String> badgeIds,
  required DateTime joinedAt,
  DateTime? now,
}) {
  if (!badgeIds.contains('b_veteran')) return false;
  if (joinedAt.year == 2026 && joinedAt.month == 1 && joinedAt.day == 1) {
    return false;
  }
  final current = now ?? DateTime.now();
  return current.difference(joinedAt).inDays < 30;
}

bool badgeEligible({
  required BadgeDef badge,
  required int messageCount,
  required DateTime joinedAt,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  switch (badge.conditionType) {
    case 'messages':
      return messageCount >= badge.conditionValue;
    case 'days':
      // تاريخ الانضمام الافتراضي 2026-01-01 معناه «مش معروف»
      // (نسخة مبنية من البروفايل العام من غير مستند users) —
      // مش «عضو قديم». من غير الحارس ده أي حساب جديد بياخد
      // شارة «قديم العضوية» (30 يوم) بعد يوم واحد (عطل حي 1.5.2:
      // mosta9 خدها مرتين من عميلين مختلفين).
      if (joinedAt.year == 2026 &&
          joinedAt.month == 1 &&
          joinedAt.day == 1) {
        return false;
      }
      return current.difference(joinedAt).inDays >= badge.conditionValue;
    default:
      return false;
  }
}

/// رقم العضوية التالي — من أعلى رقم موجود مش من عدد المستخدمين.
/// العدد المحلي ممكن يبقى ناقص بعد قراءة جزئية (لقطة ناقصة) فبيكرر
/// رقم حد تاني — mosta9 خد #1006 بتاع mosta3 (عطل حي 1.5.2).
/// الأعلى الموجود أأمن بكتير (التصادم ممكن بس لو أعلى مستخدم
/// نفسه غايب من اللقطة).
String nextMemberNumber(Iterable<String> existing) {
  var max = 1000;
  for (final n in existing) {
    final v = int.tryParse(n.replaceAll('#', '').trim());
    if (v != null && v > max) max = v;
  }
  return '#${max + 1}';
}
