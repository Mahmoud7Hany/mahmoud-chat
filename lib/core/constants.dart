// constants.dart — ثوابت التطبيق: مفاتيح التخزين وكلمة سر الأدمن الافتراضية.
// كل القيم دي بتتخزن محلياً وبتتغير من لوحة التحكم.
class AppConstants {
  AppConstants._();

  /// مفتاح التخزين الرئيسي في SharedPreferences (كل بيانات التطبيق JSON واحد).
  static const String storageKey = 'chat_app_data_v1';

  /// كلمة سر لوحة التحكم الافتراضية — قابلة للتغيير من داخل لوحة التحكم.
  static const String defaultAdminPassword = '1234';

  /// معرّف المستخدم الحالي (صاحب الجهاز — محمود، الأدمن الرئيسي).
  static const String meId = 'me';

  /// أسماء المزايا المقفولة اللي الأدمن بيتحكم فيها لكل مستخدم.
  /// مبدئياً (قابلة للتعديل من الأدمن، ولسه هيتحدد النهائي مع المستخدم):
  /// إرسال صور، رسائل صوتية، إنشاء مجموعات، تثبيت رسائل —
  /// كلها مقفولة افتراضياً لحد ما الأدمن يفتحها.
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
}
