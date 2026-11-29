// demo_data.dart — بيانات تجريبية أولية عشان التطبيق يبان شغال فوراً
// من غير سيرفر: مستخدمين بأدوار مختلفة، محادثات فردية وجماعية،
// وتذكرة خدمة عملاء جاهزة. كلها بتتحفظ محلياً وأي تعديل عليها بيفضل.
// ⛔ دي بيانات وهمية للتجربة بس — مش بيانات حقيقية: كلمات السر هنا
// نص صريح (plaintext) من غير أي تشفير، والبيانات الحقيقية (حسابات
// ورسايل وإشعارات) هتحتاج سيرفر وقاعدة بيانات وتشفير كلمات السر.
import '../core/constants.dart';
import '../models/models.dart';

/// المستخدمين التجريبيين (6 حسابات بأدوار مختلفة للتجربة فوراً).
/// كلمات السر هنا نص صريح للتجربة بس — لازم تتشفر وتتنقل لسيرفر
/// قبل أي نسخة حقيقية، ومحدش يستخدمها كحسابات فعلية.
/// حساب المالك الحقيقي الوحيد (محمود — superAdmin).
/// ده الحساب الوحيد اللي بيتزرع في النسخة الحقيقية؛
/// أي حساب تاني بيتعمل من شاشة التسجيل بس.
/// (حساب Firebase Auth المقابل: mahmoud@mahmoud-chat.app)
ChatUser ownerUser() {
  // نفس بيانات المالك من التجريبي، بس بالاسم الحقيقي
  // «محمود» من غير «(أنت)» — دي كانت علامة محلية للتجربة.
  final demo = demoUsers().firstWhere((u) => u.id == AppConstants.meId);
  return ChatUser(
    id: demo.id,
    name: 'محمود',
    role: demo.role,
    isOnline: demo.isOnline,
    lastSeenAt: demo.lastSeenAt,
    username: demo.username,
    password: demo.password,
    bio: demo.bio,
    joinedAt: demo.joinedAt,
    memberNumber: demo.memberNumber,
    badgeIds: demo.badgeIds,
    features: demo.features,
  );
}

List<ChatUser> demoUsers() {
  return [
    ChatUser(
      id: AppConstants.meId,
      name: 'محمود (أنت)',
      role: UserRole.superAdmin, // الأدمن الرئيسي الوحيد — محمي نهائياً
      isOnline: true,
      lastSeenAt: DateTime.now(),
      username: 'mahmoud', // حساب الأدمن الرئيسي (منفصل ولا يمكن حذفه)
      password: 'admin123', // دخول الأدمن بكلمة سر لوحة التحكم 1234 كمان
      bio: 'صاحب التطبيق 👋',
      joinedAt: DateTime(2026, 1, 1),
      memberNumber: '#1001',
      badgeIds: ['b_founder'],
      features: {
        AppConstants.featureImages: true,
        AppConstants.featureGroups: true,
        AppConstants.featureVoice: true,
        AppConstants.featurePin: true,
      },
    ),
    ChatUser(
      id: 'ahmed',
      name: 'أحمد محمد',
      role: UserRole.user,
      isOnline: true,
      lastSeenAt: DateTime.now(),
      username: 'ahmed',
      password: '123456',
      bio: 'بحب الكورة والقهوة ☕⚽',
      joinedAt: DateTime(2026, 1, 5),
      memberNumber: '#1002',
      features: {
        AppConstants.featureImages: true,
        AppConstants.featureGroups: false,
        AppConstants.featureVoice: false,
      },
    ),
    ChatUser(
      id: 'sara',
      name: 'سارة علي',
      role: UserRole.moderator, // مشرفة: ترد على خدمة العملاء وتحذف رسايل
      isOnline: true,
      lastSeenAt: DateTime.now(),
      username: 'sara',
      password: '123456',
      isVerified: true, // موثّقة (صح زرقاء) — مثال على التوثيق
      bio: 'مشرفة التطبيق 🌸',
      joinedAt: DateTime(2026, 1, 3),
      memberNumber: '#1003',
      badgeIds: ['b_verified'],
      features: {
        AppConstants.featureImages: true,
        AppConstants.featureGroups: true,
        AppConstants.featureVoice: true,
      },
    ),
    ChatUser(
      id: 'omar',
      name: 'عمر خالد',
      role: UserRole.user,
      isOnline: false,
      lastSeenAt: DateTime.now().subtract(const Duration(hours: 5)),
      username: 'omar',
      password: '123456',
      bio: 'مسافر كتير ✈️',
      joinedAt: DateTime(2026, 2, 10),
      memberNumber: '#1004',
      features: {
        AppConstants.featureImages: false,
        AppConstants.featureGroups: false,
        AppConstants.featureVoice: false,
      },
    ),
    ChatUser(
      id: 'laila',
      name: 'ليلى حسن',
      role: UserRole.user,
      isOnline: true,
      lastSeenAt: DateTime.now(),
      username: 'laila',
      password: '123456',
      bio: 'بحب القراءة والرسم 🎨',
      joinedAt: DateTime(2026, 2, 14),
      memberNumber: '#1005',
      features: {
        AppConstants.featureImages: true,
        AppConstants.featureGroups: false,
        AppConstants.featureVoice: true,
      },
    ),
    ChatUser(
      id: 'karim',
      name: 'كريم سامي',
      role: UserRole.user,
      isOnline: false,
      lastSeenAt: DateTime.now().subtract(const Duration(days: 1)),
      username: 'karim',
      password: '123456',
      bio: '...',
      joinedAt: DateTime(2026, 3, 1),
      memberNumber: '#1006',
      // مثال على الحظر الكامل المؤقت: محظور 7 أيام من تاريخ أول تشغيل،
      // عشان الأدمن يشوف شاشة "تم حظرك" وسجل الحظر شغالين فوراً.
      isBanned: true,
      banReason: 'إساءة استخدام ومخالفة قواعد التطبيق',
      banUntil: DateTime.now().add(const Duration(days: 7)),
    ),
  ];
}

/// سجل الحظر التجريبي (بيظهر في لوحة الأدمن — تبويب الحظر).
List<BanRecord> demoBanRecords() {
  final now = DateTime.now();
  return [
    BanRecord(
      id: 'b1',
      userId: 'karim',
      userName: 'كريم سامي',
      reason: 'إساءة استخدام ومخالفة قواعد التطبيق',
      bannedAt: now.subtract(const Duration(days: 1)),
      bannedUntil: now.add(const Duration(days: 7)),
      bannedBy: 'محمود (أنت)',
      isActive: true,
    ),
    BanRecord(
      id: 'b2',
      userId: 'omar',
      userName: 'عمر خالد',
      reason: 'إرسال رسائل مزعجة متكررة',
      bannedAt: now.subtract(const Duration(days: 10)),
      bannedUntil: now.subtract(const Duration(days: 3)),
      bannedBy: 'محمود (أنت)',
      isActive: false, // اتفك: مدة الحظر المؤقت خلصت
      unbannedAt: now.subtract(const Duration(days: 3)),
    ),
  ];
}

/// ردود جاهزة بيرد بيها الطرف التاني تلقائياً (محاكاة محلية للرد الفوري).
const List<String> demoAutoReplies = [
  'تمام يا صاحبي، فهمتك 👍',
  'حلو أوي، كمّل وأنا معاك',
  'أيوه كده، ده اللي كنت مستنيه',
  'تمام، هرد عليك بالتفصيل بعد شوية',
  '😂😂 حلوة دي',
  'اتفقنا، نكمّل بكرة إن شاء الله',
];

/// المحادثات التجريبية: فردية + مجموعة.
List<Conversation> demoConversations() {
  final now = DateTime.now();
  return [
    // 🌍 الشات العالمي: غرفة عامة واحدة لكل المستخدمين — بتظهر أول
    // حاجة في قائمة المحادثات. أي مستخدم جديد بيتضاف ليها تلقائياً.
    Conversation(
      id: 'c_global',
      title: 'الشات العالمي 🌍',
      memberIds: [
        AppConstants.meId,
        'ahmed',
        'sara',
        'omar',
        'laila',
        'karim',
      ],
      isGroup: true,
      isGlobal: true,
      messages: [
        ChatMessage(
          id: 'mg0',
          senderId: AppConstants.meId,
          senderName: 'محمود',
          text:
              'أهلاً بيكم في الشات العالمي 🌍 — دي غرفة عامة لكل المستخدمين، اتكلموا براحتكم باحترام!',
          time: now.subtract(const Duration(hours: 5)),
          status: MessageStatus.read,
          type: MessageType.announcement,
        ),
        ChatMessage(
          id: 'mg1',
          senderId: 'sara',
          senderName: 'سارة علي',
          text: 'أهلاً بالجميع 👋 مبسوطة إن التطبيق بقى فيه شات عالمي!',
          time: now.subtract(const Duration(hours: 4, minutes: 30)),
          status: MessageStatus.read,
        ),
        ChatMessage(
          id: 'mg2',
          senderId: 'ahmed',
          senderName: 'أحمد محمد',
          text: 'فكرة حلوة أوي، كده كلنا في مكان واحد 😄',
          time: now.subtract(const Duration(hours: 4)),
          status: MessageStatus.read,
          reaction: '👍',
        ),
        ChatMessage(
          id: 'mg3',
          senderId: 'omar',
          senderName: 'عمر خالد',
          text: 'حد جرّب الوضع المجهول؟ 🕶️',
          time: now.subtract(const Duration(hours: 3)),
          status: MessageStatus.read,
          isAnonymous: true,
        ),
        ChatMessage(
          id: 'mg4',
          senderId: 'laila',
          senderName: 'ليلى حسن',
          text:
              'أيوه، بتفعّل "انشر كمجهول" قبل ما تبعت والرسالة بتظهر باسم مجهول — بس الأدمن بيعرف إنت مين 😉',
          time: now.subtract(const Duration(hours: 2, minutes: 45)),
          status: MessageStatus.read,
        ),
      ],
    ),
    Conversation(
      id: 'c_ahmed',
      title: 'أحمد محمد',
      memberIds: [AppConstants.meId, 'ahmed'],
      messages: [
        ChatMessage(
          id: 'm1',
          senderId: 'ahmed',
          text: 'أهلاً يا محمود، عامل إيه؟',
          time: now.subtract(const Duration(hours: 2)),
          status: MessageStatus.read,
        ),
        ChatMessage(
          id: 'm2',
          senderId: AppConstants.meId,
          text: 'الحمد لله تمام، إنت عامل إيه؟',
          // الدقايق السالبة هنا مقصودة: ساعتين ناقص 5 دقايق = قبل ساعة
          // و55 دقيقة، عشان الرد يبان بعد رسالة أحمد (نفس الحيلة في m6 وm9).
          time: now.subtract(const Duration(hours: 2, minutes: -5)),
          status: MessageStatus.read,
        ),
        ChatMessage(
          id: 'm3',
          senderId: 'ahmed',
          text: 'بقولك، التطبيق الجديد شكله حلو أوي، جرّبته؟',
          time: now.subtract(const Duration(minutes: 40)),
          status: MessageStatus.read,
          reaction: '❤️',
        ),
        ChatMessage(
          id: 'm4',
          senderId: AppConstants.meId,
          text: 'أيوه جرّبته، الشات فيه سريع ونضيف',
          time: now.subtract(const Duration(minutes: 35)),
          status: MessageStatus.delivered,
        ),
      ],
    ),
    Conversation(
      id: 'c_sara',
      title: 'سارة علي',
      memberIds: [AppConstants.meId, 'sara'],
      messages: [
        ChatMessage(
          id: 'm5',
          senderId: 'sara',
          text: 'مساء الخير، عندي سؤال عن لوحة التحكم',
          time: now.subtract(const Duration(hours: 5)),
          status: MessageStatus.read,
        ),
        ChatMessage(
          id: 'm6',
          senderId: AppConstants.meId,
          text: 'مساء النور، اتفضلي اسألي في أي وقت',
          time: now.subtract(const Duration(hours: 5, minutes: -2)),
          status: MessageStatus.read,
        ),
        ChatMessage(
          id: 'm7',
          senderId: 'sara',
          text: 'تمام، هبعتلك التفاصيل دلوقتي',
          time: now.subtract(const Duration(minutes: 12)),
          status: MessageStatus.delivered,
        ),
      ],
    ),
    Conversation(
      id: 'c_group',
      title: 'شلة الأصحاب 👥',
      memberIds: [AppConstants.meId, 'ahmed', 'sara', 'omar', 'laila'],
      isGroup: true,
      messages: [
        ChatMessage(
          id: 'm8',
          senderId: 'ahmed',
          text: 'يا جماعة، مين جاي القهوة النهاردة؟ ☕',
          time: now.subtract(const Duration(hours: 3)),
          status: MessageStatus.read,
        ),
        ChatMessage(
          id: 'm9',
          senderId: 'laila',
          text: 'أنا جاية إن شاء الله على 7',
          time: now.subtract(const Duration(hours: 3, minutes: -10)),
          status: MessageStatus.read,
          reaction: '👍',
        ),
        ChatMessage(
          id: 'm10',
          senderId: 'omar',
          text: 'وأنا كمان جاي، بس هتأخر شوية',
          time: now.subtract(const Duration(hours: 1)),
          status: MessageStatus.read,
        ),
        ChatMessage(
          id: 'm11',
          senderId: AppConstants.meId,
          text: 'تمام، نتقابل هناك يا رجالة',
          time: now.subtract(const Duration(minutes: 50)),
          status: MessageStatus.delivered,
        ),
      ],
    ),
    Conversation(
      id: 'c_omar',
      title: 'عمر خالد',
      memberIds: [AppConstants.meId, 'omar'],
      messages: [
        ChatMessage(
          id: 'm12',
          senderId: 'omar',
          text: 'بعتلك الملفات على الإيميل، شوفها وقولي رأيك',
          time: now.subtract(const Duration(days: 1)),
          status: MessageStatus.read,
        ),
      ],
    ),
  ];
}

/// تذكرة خدمة عملاء تجريبية (مفتوحة).
List<SupportTicket> demoTickets() {
  final now = DateTime.now();
  return [
    SupportTicket(
      id: 't1',
      userId: 'ahmed',
      userName: 'أحمد محمد',
      title: 'مش عارف أغيّر صورتي الشخصية',
      status: TicketStatus.open,
      createdAt: now.subtract(const Duration(hours: 6)),
      messages: [
        TicketMessage(
          id: 'tm1',
          senderId: 'ahmed',
          senderName: 'أحمد محمد',
          text:
              'السلام عليكم، كل ما أحاول أغيّر الصورة بيطلعلي خطأ، ممكن مساعدة؟',
          time: now.subtract(const Duration(hours: 6)),
        ),
      ],
    ),
  ];
}

/// تعريفات الشارات التجريبية (بشروط ومزايا جاهزة).
List<BadgeDef> demoBadgeDefs() {
  return [
    BadgeDef(
      id: 'b_founder',
      name: 'المؤسس 👑',
      icon: '👑',
      colorValue: 0xFFFFA000,
      shape: 'crown',
      conditionType: 'manual',
      nameStyle: 'gold',
      perks: {
        'sendImages': true,
        'createGroups': true,
        'voiceMessages': true,
        'prioritySupport': true,
        'customTheme': true,
        'savedMessages': true,
        'statuses': true,
        'pinMessages': true,
        'ephemeralMessages': true,
      },
      extraMessageLimit: 20,
    ),
    BadgeDef(
      id: 'b_gold',
      name: 'الذهبي ⭐',
      icon: '⭐',
      colorValue: 0xFFFFD600,
      shape: 'star',
      conditionType: 'messages',
      conditionValue: 50,
      nameStyle: 'gold',
      perks: {
        'sendImages': true,
        'createGroups': true,
        'voiceMessages': true,
        'prioritySupport': true,
        'customTheme': true, // الذهبي بيفتح تخصيص الشكل والألوان
        'savedMessages': true, // وبيفتح حفظ الرسائل المهمة
        'statuses': true, // وبيفتح نزول الحالات
        'pinMessages': true,
        'ephemeralMessages': true,
      },
      extraMessageLimit: 10,
    ),
    BadgeDef(
      id: 'b_silver',
      name: 'الفضي 🥈',
      icon: '🥈',
      colorValue: 0xFF90A4AE,
      shape: 'shield',
      conditionType: 'messages',
      conditionValue: 20,
      nameStyle: 'normal',
      perks: {
        'sendImages': true,
        'createGroups': true,
        'voiceMessages': false,
        'prioritySupport': false,
        'customTheme': false,
        'savedMessages': true, // الفضي بيفتح حفظ الرسائل المهمة
        'statuses': false,
        'pinMessages': false,
        'ephemeralMessages': false,
      },
      extraMessageLimit: 5,
    ),
    BadgeDef(
      id: 'b_bronze',
      name: 'البرونزي 🥉',
      icon: '🥉',
      colorValue: 0xFF8D6E63,
      shape: 'shield',
      conditionType: 'messages',
      conditionValue: 5,
      nameStyle: 'normal',
      perks: {
        'sendImages': true,
        'createGroups': false,
        'voiceMessages': false,
        'prioritySupport': false,
        'customTheme': false,
        'savedMessages': false,
        'statuses': true, // البرونزي بيفتح نزول الحالات
        'pinMessages': false,
        'ephemeralMessages': false,
      },
    ),
    BadgeDef(
      id: 'b_verified',
      name: 'موثّق ✅',
      icon: '✅',
      colorValue: 0xFF2196F3,
      shape: 'star',
      conditionType: 'manual',
      nameStyle: 'normal',
      perks: {
        'sendImages': false,
        'createGroups': false,
        'voiceMessages': false,
        'prioritySupport': true,
      },
    ),
    BadgeDef(
      id: 'b_veteran',
      name: 'قديم العضوية 🎖️',
      icon: '🎖️',
      colorValue: 0xFF7E57C2,
      shape: 'flame',
      conditionType: 'days',
      conditionValue: 30,
      nameStyle: 'normal',
      perks: {
        'sendImages': true,
        'createGroups': false,
        'voiceMessages': false,
        'prioritySupport': false,
      },
      extraMessageLimit: 5,
    ),
  ];
}

/// بث ترحيبي من الأدمن (بيظهر بشكل مميز في الرئيسية عند الكل).
List<AdminBroadcast> demoBroadcasts() {
  return [
    AdminBroadcast(
      id: 'bc0',
      text:
          'أهلاً بيكم في شات 👋 أي مشكلة كلّموا خدمة العملاء من التبويب اللي تحت.',
      createdAt: DateTime.now(),
      fromAdminName: 'محمود (أنت)',
    ),
  ];
}

/// إشعار ترحيبي أول مرة.
List<AppNotification> demoNotifications() {
  return [
    AppNotification(
      id: 'n0',
      title: 'أهلاً بيك في شات 👋',
      body: 'جرّب تبعت رسالة لأحمد أو تفتح مجموعة شلة الأصحاب.',
      time: DateTime.now(),
      kind: 'system',
    ),
  ];
}

/// مكافآت تجريبية: شارة برونزية + فتح ميزتين بالنقاط.
List<Reward> demoRewards() {
  return [
    Reward(
      id: 'r_bronze',
      title: 'شارة البرونزي 🥉',
      description: 'شارة برونزية تظهر جنب اسمك في البروفايل والمحادثات.',
      icon: '🥉',
      cost: 100,
      rewardType: 'badge',
      rewardValue: 'b_bronze',
    ),
    Reward(
      id: 'r_voice',
      title: 'فتح الرسائل الصوتية 🎤',
      description: 'ابعت رسايل صوتية في أي محادثة — من غير ما تستنى الأدمن.',
      icon: '🎤',
      cost: 150,
      rewardType: 'feature',
      rewardValue: 'voiceMessages',
    ),
    Reward(
      id: 'r_images',
      title: 'فتح إرسال الصور 🖼️',
      description: 'ابعت صور في المحادثات — من غير ما تستنى الأدمن.',
      icon: '🖼️',
      cost: 150,
      rewardType: 'feature',
      rewardValue: 'sendImages',
    ),
  ];
}
