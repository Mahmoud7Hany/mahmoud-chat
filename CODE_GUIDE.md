# دليل سورس تطبيق الشات — CODE_GUIDE

دليل سريع بالعربي لصاحب التطبيق: فين كل حاجة، وإزاي تغيّر الحاجات الشائعة، وإزاي تضيف ميزة أو شاشة جديدة. كل معلومة هنا متأكدة من الكود نفسه (الإصدار 1.3.0+11).

> **تنبيه مهم — النسخة دي تجريبية محلية:** مفيش سيرفر. كل البيانات (مستخدمين، محادثات، نقاط، حظر) بتتحفظ على نفس الجهاز في `SharedPreferences` بمفتاح `chat_app_data_v1`، وكلمات السر التجريبية نص عادي. الرد التلقائي محاكاة، وإشعارات المتصفح على الويب بس وبإذن المستخدم، وحظر الجهاز بصمة محفوظة على الجهاز (مسح بيانات الموقع بيمسحها). المراسلة الحقيقية بين الأجهزة والـ AI الحقيقي والـ Push الحقيقي محتاجين سيرفر (Firebase) بعدين.

## 1) الفكرة العامة

تطبيق شات عربي RTL (Flutter). نقطة الدخول `lib/main.dart`: بتحمّل المخزن، وبعدين التوجيه بيمشي بالترتيب ده كل مرة يتفتح التطبيق:

1. حظر جهاز شامل ← شاشة حظر الجهاز (التطبيق ما يتفتحش أبداً).
2. مفيش جلسة ← بوابة الدعوة (لو مطلوبة) ثم الترحيب/الدخول.
3. المستخدم محظور ← شاشة "تم حظرك" بالسبب والمدة.
4. وضع الصيانة (والمستخدم مش أدمن) ← شاشة الصيانة.
5. رسالة/إشعار إجباري معلّق ← شاشة بملء الشاشة لحد ما يأكد.
6. غير كده ← الرئيسية.

كل شاشة بتسمع تغييرات المخزن لحظياً (`AnimatedBuilder`)، فأي تغيير الأدمن يعمله (حظر، ميزة، شارة، لون، صيانة) بينعكس فوراً من غير إعادة تشغيل.

## 2) خريطة الملفات (lib/)

| الملف | شغلته في سطر |
|---|---|
| `lib/main.dart` | نقطة الدخول + التوجيه بين الشاشات حسب الحالة |
| `lib/core/app_theme.dart` | ألوان وثيم التطبيق (فاتح/ليلي) |
| `lib/core/constants.dart` | الثوابت: مفاتيح المزايا وأسماؤها وأوصافها ومجموعاتها + كلمة سر الأدمن الافتراضية + مفتاح التخزين |
| `lib/data/chat_store.dart` | **المخزن المركزي** (`ChangeNotifier`): كل حالة التطبيق وكل عمليات التعديل + الحفظ المحلي |
| `lib/data/demo_data.dart` | البيانات التجريبية الأولية (مستخدمون، محادثات، إشعارات، مكافآت) |
| `lib/data/support_ai.dart` | المساعد الذكي المحلي: قواعد الردود وتحويل المشاكل للأدمن |
| `lib/logic/chat_logic.dart` | دوال منطق خالصة: الصلاحيات، الأدوار، الفلاتر، الترتيب، مستويات النقاط |
| `lib/models/models.dart` | كل موديلات البيانات (مستخدم، محادثة، رسالة، تذكرة، بلاغ، شارة، نقطة، مكافأة، حظر، إشعار...) |
| `lib/screens/admin_login_screen.dart` | دخول الأدمن (حساب أدمن أو كود لمرة واحدة) + سويتش الدعوة الإجباري |
| `lib/screens/admin_screen.dart` | لوحة تحكم الأدمن بكل تبويباتها (الدخلة الفخمة + المستخدمون + المزايا + الشارات + الدعوات + النقاط + الصيانة...) |
| `lib/screens/auth_screen.dart` | الترحيب والدخول والتسجيل |
| `lib/screens/banned_screen.dart` | شاشة "تم حظرك" بالسبب والمدة + الاعتراض عبر الدعم |
| `lib/screens/chat_screen.dart` | شاشة المحادثة (رسايل، رد، ريأكشن، تثبيت، بحث، حفظ...) |
| `lib/screens/device_banned_screen.dart` | شاشة حظر الجهاز الشامل |
| `lib/screens/forced_message_screen.dart` | رسالة الأدمن الإجبارية بملء الشاشة |
| `lib/screens/forced_notification_screen.dart` | الإشعار الإجباري بملء الشاشة |
| `lib/screens/home_screen.dart` | الرئيسية: بحث + قوائم المحادثات/المجموعات + الشريط السفلي |
| `lib/screens/invite_gate_screen.dart` | بوابة كود الدعوة قبل التسجيل |
| `lib/screens/leaderboard_screen.dart` | المتصدرون بالنقاط |
| `lib/screens/locked_features_screen.dart` | المزايا المقفولة + طلب التفعيل + حالة الطلب ورد الأدمن |
| `lib/screens/maintenance_screen.dart` | شاشة وضع الصيانة |
| `lib/screens/media_gallery_screen.dart` | معرض وسائط المحادثة |
| `lib/screens/my_badges_screen.dart` | شاراتي |
| `lib/screens/my_reports_screen.dart` | بلاغاتي وحالتها ورد الأدمن |
| `lib/screens/new_chat_screen.dart` | محادثة جديدة / إنشاء مجموعة |
| `lib/screens/notifications_screen.dart` | مركز الإشعارات (تبويبا «إشعاراتي» و«إشعارات الإدارة») |
| `lib/screens/points_screen.dart` | نقاطي: الرصيد والمستوى والمكافآت وسجل النقاط |
| `lib/screens/profile_screen.dart` | البروفايل الكامل والإعدادات |
| `lib/screens/saved_messages_screen.dart` | الرسايل المحفوظة |
| `lib/screens/statuses_screen.dart` | الحالات (تختفي بعد 24 ساعة) |
| `lib/screens/support_ai_screen.dart` | شاشة محادثة المساعد الذكي |
| `lib/screens/support_screen.dart` | الدعم: تذاكري + إنشاء تذكرة |
| `lib/screens/theme_store_screen.dart` | متجر الثيمات (تغيير لون التطبيق) |
| `lib/screens/ticket_details_screen.dart` | تفاصيل التذكرة والردود + بطاقة طلب الميزة المرتبط |
| `lib/screens/users_screen.dart` | قائمة كل المستخدمين (بحث وفلترة) |
| `lib/services/web_notifications.dart` | تصدير مشروط لإشعارات المتصفح (ويب/غير ويب) |
| `lib/services/web_notifications_stub.dart` | نسخة غير الويب (كل الدوال no-op وبترجع false) |
| `lib/services/web_notifications_web.dart` | نسخة الويب (`dart:html`: طلب الإذن وعرض إشعار نظام) |
| `lib/widgets/badge_chip.dart` | شارة الدور (وسم الطاقم) + ألوان وميداليات المستوى |
| `lib/widgets/feature_request_dialog.dart` | نافذة قرار الأدمن على طلب ميزة (موافقة/رفض مع سبب/تجاهل) |
| `lib/widgets/message_bubble.dart` | فقاعة الرسالة (ألوانها حسب الدور — الذهبي للمالك وحده) |
| `lib/widgets/report_dialog.dart` | نموذج الإبلاغ عن مستخدم/رسالة/مشكلة |
| `lib/widgets/user_avatar.dart` | صورة المستخدم + الإطارات الفخمة حسب الدور والمستوى |

## 3) فين تغيّر الحاجات الشائعة

| عايز تغيّر إيه | فين |
|---|---|
| اسم التطبيق الافتراضي (`شات`) | `lib/data/chat_store.dart`: حقل `appName` (الافتراضي `'شات'`) — وبيتغير من لوحة الأدمن ← الإعدادات (تخصيص التطبيق) |
| الألوان الأساسية | `lib/core/app_theme.dart`: `primary` (افتراضي `0xFF00796B` تركوازي غامق)، `accent`، `myBubble`، `otherBubble`، `background`، `readBlue` — واللون الافتراضي في المخزن `primaryColorValue` (`lib/data/chat_store.dart`) |
| المستخدمون التجريبيون وكلمات السر | `lib/data/demo_data.dart`: دالة `demoUsers()` — محمود (سوبر أدمن، `mahmoud` / `admin123`)، أحمد (`ahmed` / `1234`)، سارة (مشرفة، `sara` / `1234`)، عمر، ليلى، كريم (كلمات السر نص عادي للتجربة بس) |
| كلمة سر لوحة التحكم | `lib/core/constants.dart`: `defaultAdminPassword` (الافتراضي `'1234'`) — وتتغير من داخل لوحة التحكم |
| كود الدعوة التجريبي | بيتزرع في `lib/data/chat_store.dart` (دالة البذرة `_seedDemo`): `CHAT-2026` — والأدمن يقدر يولّد/يلغي أكواد من لوحة الأدمن ← الدعوات |
| هل كود الدعوة إجباري | `lib/data/chat_store.dart`: حقل `inviteRequired` (الافتراضي `true`) — ويتقلب من صفحة دخول الأدمن ومن تبويب الدعوات |
| قواعد النقاط | `lib/data/chat_store.dart`: `pointsPerMessage = 1` (نقطة/رسالة)، `pointsDailyLogin = 5` (دخول يومي)، `pointsPerGroup = 10` (إنشاء مجموعة)، `pointsPerBadge = 20` (الحصول على شارة)، `pointsMessageDailyCap = 50` (سقف نقاط الرسايل في اليوم) — وتتغير من لوحة الأدمن ← النقاط والمكافآت |
| مستويات النقاط | `lib/logic/chat_logic.dart`: دالة `pointsLevel` — جديد (0) / نشط (100) / مميز (300) / خبير (600) / أسطورة (1000) |
| المكافآت التجريبية | `lib/data/demo_data.dart`: دالة `demoRewards()` — شارة البرونزي (100 نقطة)، فتح الصوت (150)، فتح الصور (150) |
| قائمة المزايا المقفولة | `lib/core/constants.dart`: مفاتيح المزايا (`featureImages`، `featureGroups`، `featureVoice`، `featurePin`، `featureEphemeral`، `featureCustomTheme`، `featureSavedMessages`، `featureStatuses`) + `featureNames` (الاسم العربي) + `featureDescriptions` + `featureIcons` + `featureGroupsList` (تقسيمها في شاشة المزايا). المقفولة افتراضياً: الصور/المجموعات/الصوت/التثبيت/المؤقتة — والمفعّلة افتراضياً: تخصيص الشكل/حفظ الرسايل/الحالات (من `_featureDefaultOn` في `chat_store.dart`) |
| المفتاح العام للمزايا | `lib/data/chat_store.dart`: خريطة `globalFeatures` — لو ميزة مقفولة عالمياً بتتقفل على الكل حتى لو مفتوحة لشخص (المفتاح العام هو الماستر) |
| بيانات الدخول التجريبية | `README.md`: جدول «بيانات الدخول التجريبية» (نفس بيانات `demo_data.dart`) |

## 4) إزاي تضيف ميزة جديدة (مقفولة يفتحها الأدمن)

1. في `lib/core/constants.dart`: ضيف ثابت مفتاح جديد (مثال `featureX = 'myFeature'`)، وضيفه في `allFeatures`، وفي `featureNames` و`featureDescriptions` و`featureIcons`، وحطّه في مجموعة مناسبة في `featureGroupsList`.
2. لو الميزة مفعّلة افتراضياً لكل مستخدم، ضيفها في `_featureDefaultOn` في `lib/data/chat_store.dart` (غير كده بتبقى مقفولة افتراضياً). ولو عايزها مقفولة عالمياً من الأول، ضيفها بـ `false` في خريطة `globalFeatures`.
3. في مكان استخدام الميزة في الواجهة: قفلها بشرط `store.hasFeature(user, key)` (ولو فيه زر طلب، شاشة `locked_features_screen.dart` و`requestFeature` بيشتغلوا تلقائياً — طلب الميزة بيعمل تذكرة دعم مرتبطة والقرار من الأدمن موافقة/رفض مع سبب/تجاهل).
4. لوحة الأدمن ← المزايا (`_FeaturesTab` في `admin_screen.dart`) وشاشة «المزايا 🔓» بيعرضوا أي ميزة في `allFeatures` تلقائياً — مش محتاج تعديل فيهم.
5. (اختياري) اربطها بشارة: `perks` في تعريف الشارة (`badgeDefs`)، أو بمكافأة في `demoRewards()` أو من لوحة الأدمن.
6. ضيف اختبار في `test/widget_test.dart` (طلب → موافقة → الميزة مفتوحة) وشغّل `flutter test`.

## 5) إزاي تضيف شاشة جديدة

1. اعمل ملف جديد `lib/screens/my_screen.dart` — الشاشة `StatelessWidget` أو `StatefulWidget` وبتاخد `required this.store` (زي باقي الشاشات).
2. افتحها من أي مكان بـ:
   ```dart
   Navigator.of(context).push(
     MaterialPageRoute(builder: (_) => MyScreen(store: store)),
   );
   ```
3. حطّ نقطة وصول ليها: زر/صف في `home_screen.dart` أو `profile_screen.dart` (للمستخدمين)، أو تبويب/صف جديد في `admin_screen.dart` (للأدمن — راجع قائمة `_tabs` وأقسام الدخلة).
4. لو الشاشة محتاجة بيانات جديدة تتخزن: ضيف الحقل في `ChatStore` (`lib/data/chat_store.dart`) + اقرأه في `load()` واحفظه في `_save()` (ولو في الباك أب: `exportBackupJson()`)، ولو ليه موديل ضيفه في `lib/models/models.dart` مع `toJson`/`fromJson`.
5. ضيف اختبار واجهة في `test/widget_test.dart` لو الشاشة مهمة.

## 6) التشغيل والتحليل والاختبار والبناء

```bash
cd ~/workspace/flutter-chat-app
export PATH="$HOME/flutter-sdk/flutter/bin:$PATH"   # لو flutter مش على PATH
flutter pub get

flutter analyze        # لازم يطلع بلا مشاكل
flutter test           # لازم 68/68 ينجحوا

flutter run -d chrome --web-renderer html            # تشغيل للتجربة
flutter build web --release --web-renderer html --base-href /mahmoud-chat/   # بناء نسخة الموقع الحي
```

ملاحظات ثابتة (دروس من مشروع سابق — متغيرهاش من غير فهم):
- لا `google_fonts` إطلاقاً — خط Cairo محلي من `assets/fonts/` (عشان يشتغل أوفلاين).
- `<html dir="ltr">` في `web/index.html` — والـ RTL من Flutter بس (لو اتحط `dir="rtl"` على الـ HTML، الـ glass pane بتاع HTML renderer بيطلع بره الشاشة والصفحة بتبيض).
- البناء لازم `--web-renderer html`.
- رقم الإصدار في `pubspec.yaml` (مثال `1.3.0+11`) — زوّده مع كل نسخة جديدة.

## 7) أسلوب التعليقات في الكود (عشان تحافظ عليه)

- الترويسة فوق كل ملف (2-5 سطور) بتقول الملف بيعمل إيه.
- `///` فوق كل class ودالة عامة وحقل مهم: بيعمل إيه **وليه** (مش إعادة صياغة للاسم).
- `//` على المنطق غير الواضح: شروط معقدة، حسابات، وقيود النسخة التجريبية.
- عناوين أقسام `// ================= ... =================` في الملفات الكبيرة (`chat_store.dart`، `admin_screen.dart`، `models.dart`، `home_screen.dart`، `profile_screen.dart`، `chat_screen.dart`، `auth_screen.dart`، `chat_logic.dart`).
- التعليقات عربي (لهجة مصرية)، والمصطلحات التقنية إنجليزي مسموحة جوه العربي.
