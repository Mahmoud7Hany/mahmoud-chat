// constants.dart — ثوابت التطبيق: مفاتيح التخزين وكلمة سر الأدمن الافتراضية.
// كل القيم دي بتتخزن محلياً وبتتغير من لوحة التحكم.
/// ثوابت التطبيق كلها في مكان واحد: مفتاح التخزين المحلي، كلمة سر
/// لوحة التحكم الافتراضية، معرّف المستخدم الحالي، ومفاتيح المزايا
/// وأسماؤها وأوصافها وأيقوناتها ومجموعاتها. أي شاشة أو لوحة تحكم
/// محتاجة اسم/وصف ميزة بتجيبه من هنا عشان يفضل موحّد في كل التطبيق.
class AppConstants {
  AppConstants._();

  /// مفتاح التخزين الرئيسي في SharedPreferences (كل بيانات التطبيق JSON واحد).
  static const String storageKey = 'chat_app_data_v1';

  /// كلمة سر لوحة التحكم الافتراضية — قابلة للتغيير من داخل لوحة التحكم.
  static const String defaultAdminPassword = '1234';

  /// معرّف المستخدم الحالي (صاحب الجهاز — محمود، الأدمن الرئيسي).
  static const String meId = 'me';

  /// مفاتيح المزايا اللي الأدمن بيتحكم فيها لكل مستخدم.
  /// الخمسة الأوائل (صور، صوتي، مجموعات، تثبيت، مؤقتة)
  /// مقفولة افتراضياً لحد ما الأدمن يفتحها، والتلاتة الأخيرة
  /// مفعّلة افتراضياً (تخصيص الشكل، حفظ الرسائل، الحالات).
  static const String featureImages = 'sendImages'; // إرسال صور
  static const String featureGroups = 'createGroups'; // إنشاء مجموعات
  static const String featureVoice = 'voiceMessages'; // رسائل صوتية
  static const String featurePin = 'pinMessages'; // تثبيت رسائل
  static const String featureEphemeral = 'ephemeralMessages'; // رسائل مؤقتة
  // مميزات مفعّلة افتراضياً للمستخدم العادي (الأدمن يقدر يقفلها لو حب):
  static const String featureCustomTheme = 'customTheme'; // تخصيص الشكل
  static const String featureSavedMessages = 'savedMessages'; // حفظ الرسائل
  static const String featureStatuses = 'statuses'; // الحالات

  /// كل المزايا المتاحة في التطبيق.
  static const List<String> allFeatures = [
    featureImages,
    featureGroups,
    featureVoice,
    featurePin,
    featureEphemeral,
    featureCustomTheme,
    featureSavedMessages,
    featureStatuses,
  ];

  /// الاسم العربي لكل ميزة (للعرض في لوحة التحكم).
  static const Map<String, String> featureNames = {
    featureImages: 'إرسال الصور',
    featureGroups: 'إنشاء المجموعات',
    featureVoice: 'الرسائل الصوتية',
    featurePin: 'تثبيت الرسائل',
    featureEphemeral: 'الرسائل المؤقتة',
    featureCustomTheme: 'تخصيص الشكل والألوان',
    featureSavedMessages: 'حفظ الرسائل المهمة',
    featureStatuses: 'الحالات (تختفي بعد 24 ساعة)',
  };

  /// وصف قصير لكل ميزة (بيظهر في قائمة "المزايا" عند المستخدم).
  static const Map<String, String> featureDescriptions = {
    featureImages: 'ابعت صور في الشات بدل الكلام بس',
    featureGroups: 'اعمل مجموعة ولمّ صحابك في شات واحد',
    featureVoice: 'سجّل وابعت رسايل صوتية بسرعة',
    featurePin: 'ثبّت رسالة مهمة فوق في المحادثة',
    featureEphemeral: 'رسايل بتتمسح لوحدها بعد وقت',
    featureCustomTheme: 'غيّر لون التطبيق وشكل الفقاعات والوضع الليلي',
    featureSavedMessages: 'احفظ الرسايل المهمة وارجعلها أي وقت',
    featureStatuses: 'نزّل حالة (نص أو صورة) تختفي بعد 24 ساعة',
  };

  /// أيقونة كل ميزة (للعرض في قائمة "المزايا").
  static const Map<String, String> featureIcons = {
    featureImages: '🖼️',
    featureGroups: '👥',
    featureVoice: '🎤',
    featurePin: '📌',
    featureEphemeral: '⏳',
    featureCustomTheme: '🎨',
    featureSavedMessages: '⭐',
    featureStatuses: '✨',
  };

  /// مجموعات المزايا بالترتيب (للعرض المنظم في قائمة "المزايا"):
  /// عنوان المجموعة ← مفاتيح المزايا اللي فيها.
  static const List<({String title, List<String> features})> featureGroupsList =
      [
    (
      title: '💬 الرسايل والمحادثة',
      features: [
        featureImages,
        featureVoice,
        featurePin,
        featureEphemeral,
      ],
    ),
    (
      title: '👥 المجموعات والمجتمع',
      features: [featureGroups, featureStatuses],
    ),
    (
      title: '🎨 التخصيص والحفظ',
      features: [featureCustomTheme, featureSavedMessages],
    ),
  ];
}
