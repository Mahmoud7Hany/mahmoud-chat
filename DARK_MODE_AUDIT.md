# تدقيق الوضع الليلي — Dark Mode Audit (قراءة فقط)

- التاريخ: 2026-11-30
- النطاق: `~/workspace/flutter-chat-app` — كل الشاشات والـ widgets والـ dialogs والـ sheets
- النتيجة: **49 مشكلة موثّقة** (منها 6 المُبلغ عنها + 43 من المسح الشامل)
- لم يتم تعديل أي كود — التقرير ده للتوثيق فقط.

---

## 1) إزاي الوضع الليلي متنفّذ حالياً (السبب الجذري)

- `lib/main.dart:74`: `themeMode: store.darkMode ? ThemeMode.dark : ThemeMode.light`
- `lib/core/app_theme.dart`: فيه `AppTheme.light()` و`AppTheme.dark()`.
- **الثيم الليلي ناقص جداً**: `dark()` بيعرّف بس `scaffoldBackgroundColor: 0xFF121212` و`cardTheme.color: 0xFF1E1E1E` و`colorScheme` غامق. **مفيش** `inputDecorationTheme` ولا `dialogTheme` ولا `bottomSheetTheme` ولا `switchTheme` ولا `textTheme` ولا ألوان hint/fill غامقة.
- **ألوان فاتحة ثابتة (هاردكود) في `AppTheme` نفسه** بتتستخدم في كل مكان من غير أي اعتبار للثيم:
  - `app_theme.dart:13` — `primaryLight = 0xFFE0F2F1` (تركوازي فاتح جداً)
  - `app_theme.dart:15` — `myBubble = 0xFFDCF8C6` (أخضر فاتح)
  - `app_theme.dart:16` — `otherBubble = Colors.white`
  - `app_theme.dart:17` — `background = 0xFFF0F2F5` (رمادي فاتح)
- **النمط الصح موجود أصلاً في الكود**: `screens/admin_screen.dart:40-66` فيه helpers واعية للثيم (`_bgC` / `_cardC` / `_txtC` / `_mutC` بتختار حسب `Theme.of(c).brightness`) — وده سبب إن المستخدم قال «اللوحة والقوايم حلوة». باقي التطبيق مش ماشي على النمط ده.
- **القاعدة العامة للعطل**: أي `Container`/`Card` بخلفية فاتحة هاردكود + نص من غير لون صريح (بياخد لون نص الثيم الليلي = أبيض) = **نص أبيض على خلفية فاتحة = مش باين**. والعكس: حقل إدخال بخلفية فاتحة + نص أبيض (لون الثيم الليلي) = **نص مش باين**.

---

## 2) جدول المشاكل

> العمود «الإصلاح» مختصر: `ثيم` = لون من `Theme.of(context)` أو من `AppTheme.dark()`، `غامق` = نظير غامق للون الفاتح.

### (أ) الصفحة الرئيسية — كروت «اقتراح أصدقاء» و«الشارة» و«أهلاً بيك»

| # | الملف:السطر | الوصف | الإصلاح المقترح |
|---|---|---|---|
| A1 | `screens/home_screen.dart:526` | كارت الترحيب + اقتراح الأصدقاء: `color: AppTheme.primaryLight` (فاتح ثابت) | خلفية من الثيم (`colorScheme.surfaceContainer` أو `primary` بشفافية 0.12 في الليلي) |
| A2 | `screens/home_screen.dart:542` | عنوان «👥 اقتراح أصدقاء جدد:» من غير لون — في الليلي أبيض على خلفية فاتحة = مش باين | لون نص صريح غامق على الفاتح، أو يتبع لون خلفية الكارت الجديدة |
| A3 | `screens/home_screen.dart:575` (تقريباً — اسم المستخدم المقترح) | اسم المستخدم المقترح `TextStyle(fontSize: 12)` من غير لون — أبيض على فاتح = مش باين | نفس إصلاح A2 |
| A4 | `screens/home_screen.dart:706` | كارت تقدّم الشارة: `color: Colors.amber.shade50` + نص افتراضي (أبيض في الليلي) = مش باين | خلفية `amber` غامقة (`Colors.amber.shade900` بشفافية) + نص `amber.shade100`، أو خلفية من الثيم |
| A5 | `screens/home_screen.dart:720` | `LinearProgressIndicator backgroundColor: Colors.amber.shade100` فاتح | `amber.shade900` مع شفافية في الليلي |
| A6 | `screens/home_screen.dart:859` | كارت «👋 أهلاً بيك» (`welcomeMessage`): `color: AppTheme.primaryLight` — بيفضل فاتح (النص هنا `AppTheme.primary` فمقروء، بس الكارت نفسه خارج الثيم الليلي) | نفس إصلاح A1 |
| A7 | `screens/home_screen.dart:734` | كارت طلب مراسلة: `color: Colors.blue.shade50` + نص افتراضي (أبيض) = مش باين | خلفية `blue.shade900` بشفافية + نص فاتح |
| A8 | `screens/home_screen.dart:782` | تنبيه الأدمن: `color: Colors.red.shade100` + نص bold افتراضي (أبيض) = مش باين | خلفية `red.shade900` بشفافية + نص `red.shade100` |
| A9 | `screens/home_screen.dart:807` | بث/إعلان الأدمن: `color: 0xFFFFF3C4` (أصفر فاتح ثابت) + نص bold افتراضي = مش باين | خلفية ذهبية غامقة + نص فاتح |
| A10 | `screens/home_screen.dart:210` | ديالوج قفل المجموعة: أيقونة القفل على `Colors.amber.shade100` (دائرة فاتحة) | لون دائرة غامق في الليلي (`amber.shade900` بشفافية) |

### (ب) كروت الإشعارات

| # | الملف:السطر | الوصف | الإصلاح المقترح |
|---|---|---|---|
| B1 | `screens/notifications_screen.dart:378` | كارت إشعار **غير مقروء**: `color: AppTheme.primaryLight` (فاتح) + عنوان `Text` من غير لون (أبيض في الليلي) = **العنوان مش باين إطلاقاً**. الكروت المقروءة `color: null` سليمة (بتاخد لون `CardTheme` الغامق) | خلفية غير-المقروء من الثيم: `colorScheme.primaryContainer` الغامق أو `primary` بشفافية 0.15 |
| B2 | `screens/notifications_screen.dart:339` | بانر «رد الأدمن»: `color: Colors.green.shade50` + نص افتراضي (أبيض) = مش باين | `green.shade900` بشفافية + نص `green.shade100` |
| B3 | `screens/notifications_screen.dart:384-388` | أفاتار الإشعار المقروء: `backgroundColor: AppTheme.primaryLight` (دائرة فاتحة) — شكلياً خارج الثيم | دائرة من `colorScheme.surfaceContainerHighest` في الليلي |

### (ج) خانة البحث (بيضاء)

| # | الملف:السطر | الوصف | الإصلاح المقترح |
|---|---|---|---|
| C1 | `screens/home_screen.dart:478` | بحث الرئيسية: `fillColor: Colors.white` — خانة بيضاء في الليلي، **والنص المكتوب بياخد لون الثيم الليلي (أبيض) فبيبقى أبيض على أبيض = مش باين**، والـ hint رمادي باهت | `fillColor: Theme.of(context).colorScheme.surfaceContainerHighest` + `hintStyle` بلون `onSurfaceVariant` |
| C2 | `screens/users_screen.dart:66` | بحث «كل المستخدمين»: `fillColor: Colors.white` — نفس عطل C1 بالظبط | نفس إصلاح C1 |
| C3 | `screens/support_ai_screen.dart:313` | بحث/إدخال المساعد الذكي: `fillColor: Colors.white` — نفس العطل | نفس إصلاح C1 |
| C4 | `lib/core/app_theme.dart` (ناقص) | مفيش `inputDecorationTheme` في الثيم الليلي أصلاً — كل `TextField` من غير `fillColor` صريح بياخد خلفية افتراضية فاتحة/شفافة + hint رمادي باهت | إضافة `inputDecorationTheme` في `dark()`: `filled: true` + `fillColor` غامق + `hintStyle` بلون واضح |

### (د) فقاعة الرسالة وشريط الكتابة وبادج الدور

| # | الملف:السطر | الوصف | الإصلاح المقترح |
|---|---|---|---|
| D1 | `widgets/message_bubble.dart:102-112` | **كل ألوان الفقاعات هاردكود فاتحة وملهاش نظير ليلي**: محذوفة `grey.shade200`، أدمن `0xFFE3F2FD`، مشرف `0xFFF3E5F5`، رسايلي `AppTheme.myBubble` (أخضر فاتح)، غيري `AppTheme.otherBubble` (أبيض) | نظير غامق لكل نوع في الليلي (مثلاً رسايلي `0xFF1B4D3E`، غيري `0xFF2A2A2A`، أدمن `0xFF0D2B45`، مشرف `0xFF2D1B3D`) + نص أبيض |
| D2 | `widgets/message_bubble.dart:340` | نص الرسالة `color: Colors.black87` ثابت — مقروء على الفقاعة الفاتحة حالياً، بس **هيتكسر لو اتطبّق D1 من غير ما يتغيّر معاه** | لون النص يتبع الثيم: `Theme.of(context).colorScheme.onSurface` (أبيض في الليلي) مع الفقاعات الغامقة |
| D3 | `widgets/message_bubble.dart:349,353` | وقت الرسالة `TextStyle(fontSize: 11, color: Colors.grey)` — صغير ورمادي على فقاعة فاتحة = تباين ضعيف جداً (وده جزء من «النص صغير ومش باين») | `onSurfaceVariant` أو رمادي أغمق/أفتح حسب الثيم + تكبير لـ 12 |
| D4 | `widgets/message_bubble.dart:248-258` | شارة المستوى `⭐ levelLabel`: `TextStyle(fontSize: 10)` **من غير لون** على شريحة `Colors.amber.shade100` — في الليلي النص أبيض على أصفر فاتح = مش باين | لون نص صريح (`amber.shade900` على الفاتح / `amber.shade100` على الغامق) |
| D5 | `widgets/message_bubble.dart:265-276` | الاقتباس (رد): نص `Colors.grey` بحجم 12 على خلفية `black 6%` فوق فقاعة فاتحة = تباين ضعيف | `onSurfaceVariant` |
| D6 | `widgets/message_bubble.dart:163-190` + `widgets/badge_chip.dart:136-139,164-190` | بادج الدور `RoleTag` داخل الرسالة: ألوان `roleAccent` غامقة (ذهبي `0xFFB8860B` / أزرق `0xFF1565C0` / بنفسجي `0xFF6A1B9A`) على خلفية `color 15%` — مقروءة على فقاعة فاتحة، بس **على فقاعة المالك الذهبية المتدرجة التباين ضعيف**، والنص 10px صغير | في الليلي: افتح ألوان الدور (ذهبي `0xFFFFD54F`، أزرق `0xFF64B5F6`، بنفسجي `0xFFBA68C8`) + خلفية أغمق |
| D7 | `widgets/message_bubble.dart:368-380` | شريحة الريأكشن: `color: Colors.white` + حد `grey.shade300` — بيضاء في الليلي | `colorScheme.surfaceContainerHighest` |
| D8 | `screens/chat_screen.dart:948` | **شريط الكتابة كله**: `Container(color: Colors.white)` — أبيض في الليلي | `colorScheme.surface` أو `scaffoldBackgroundColor` الغامق |
| D9 | `screens/chat_screen.dart:1012` | حقل الكتابة: `fillColor: AppTheme.background` (`0xFFF0F2F5` فاتح) + نص/placeholder افتراضي — **النص المكتوب أبيض (لون الثيم الليلي) على خلفية فاتحة = مش باين، والـ placeholder رمادي باهت** | `fillColor` غامق من الثيم + `hintStyle` واضح + لون نص يتبع الثيم |
| D10 | `screens/chat_screen.dart:931` | بانر وضع التعديل: `color: Colors.amber.shade100` + نص افتراضي (أبيض) = مش باين | `amber.shade900` بشفافية + نص فاتح |
| D11 | `screens/chat_screen.dart:868,909` | بانر الرد / البحث: `color: AppTheme.primaryLight` + نص افتراضي (أبيض) = مش باين | خلفية غامقة من الثيم |
| D12 | `screens/chat_screen.dart:843` | بانر الرسالة المثبّتة: `color: Colors.amber.shade100` + نص افتراضي = مش باين | نفس إصلاح D10 |
| D13 | `screens/chat_screen.dart:818,830` | بانرات الحظر/المحظور: `color: Colors.red.shade100` + نص أحمر صريح (مقروء نسبياً، بس الكارت بيفضل فاتح خارج الثيم) | `red.shade900` بشفافية + نص `red.shade100` |
| D14 | `screens/chat_screen.dart:520` | كارت الاستطلاع: `Card(color: Colors.white)` + نص افتراضي (أبيض في الليلي) = **مش باين إطلاقاً** | `color: null` (يسيب `CardTheme` الغامق) أو لون من الثيم |
| D15 | `screens/support_ai_screen.dart:188` | فقاعات المساعد الذكي: AI = `Colors.white`، وأنا = `AppTheme.myBubble` (فاتح) + نص `Text` من غير لون (أبيض في الليلي) = **النص مش باين في الاتجاهين** | نفس إصلاح D1 (فقاعات غامقة + نص يتبع الثيم) |
| D16 | `screens/support_ai_screen.dart:163` | بانر تعريف المساعد: `color: AppTheme.primaryLight` + نص `AppTheme.primary` (مقروء، بس الكارت فاتح خارج الثيم) | نفس إصلاح A1 |

### (هـ) الوقت بأرقام معكوسة — مشكلة اتجاه نص RTL

> **السبب الجذري (مؤكد من الكود)**: التطبيق كله RTL (`lib/main.dart:84-88` — `Directionality(textDirection: TextDirection.rtl)` على مستوى `MaterialApp`). كل الأوقات بتتبني كسلسلة نصية عادية بأرقام لاتينية + `:` + حرف عربي (`ص`/`م`)، وبتتعرض في `Text` عادي **من غير أي `Directionality` أو bidi isolates**. خوارزمية الاتجاه الثنائي (Unicode bidi) بتعيد ترتيب مقطع «أرقام + نقطتين» بصرياً: السلسلة المنطقية `"3:20 م"` بتظهر `"20:3 م"`، و`"3:41 م"` بتظهر `"41:3 م"` — مطابق تماماً لما بلّغ عنه المستخدم. **مفيش أي استخدام لـ `DateFormat` في المشروع كله** (اتأكدت بالبحث)، ومفيش أي `TextDirection.ltr` على أي وقت (الاستثناءان الوحيدان في المشروع: `profile_screen.dart:1028` و`admin_screen.dart:1922` — مش للأوقات). كمان الساعة مش متصفّرة بصفر في أماكن كتير (ساعة `3` بتظهر `3` مش `03`) بينما الدقيقة متصفّرة — فالشكل غير متناسق أصلاً.

| # | الموقع | النمط الحالي |
|---|---|---|
| H1 | `widgets/message_bubble.dart:75-77` | `'$hour:${minute.padLeft(2,'0')} $period'` — 12 ساعة + `ص`/`م`، الساعة مش متصفّرة |
| H2 | `screens/home_screen.dart:173-175` | نفس النمط (وقت آخر رسالة في القايمة) |
| H3 | `screens/notifications_screen.dart:414-416` | `'${day}/${month} ${hour}:${minute.padLeft}'` — 24 ساعة، الساعة مش متصفّرة |
| H4 | `screens/statuses_screen.dart:76-77` | `'من ${hour}:${minute.padLeft}'` — الساعة مش متصفّرة |
| H5 | `screens/ticket_details_screen.dart:409` | `'${hour}:${minute.padLeft}'` — الساعة مش متصفّرة |
| H6 | `screens/admin_screen.dart:1004,1470,3370,3608,5613` | 5 مواضع — بعضها متصفّر (`padLeft(2,'0')` للساعة والدقيقة) وبعضها لأ، بس **كلها بتتقلب بصرياً في RTL** |
| H7 | `data/chat_store.dart:3360,4330,5333-5334` | أوقات في نصوص (جدولة/سجل) — نفس المشكلة |
| H8 | `screens/maintenance_screen.dart:56,70` + `screens/auth_screen.dart:695` | أوقات صيانة / آخر دخول — نفس المشكلة |

**الإصلاح المقترح (مركزي، مرة واحدة)**: دالة مساعدة واحدة لعرض الوقت (مثلاً في `core/app_theme.dart` أو `logic/chat_logic.dart`) ترجع `Widget` مش `String`:
```dart
Widget timeText(String label, {double fontSize = 11, Color? color}) =>
  Directionality(
    textDirection: TextDirection.ltr,
    child: Text(label, style: TextStyle(fontSize: fontSize, color: color)),
  );
```
أو — لو لازم `String` — لفّ السلسلة بـ bidi isolates: `'\u2066$label\u2069'` (LRI…PDI). + صفّر الساعة بصفر في كل المواضع (`padLeft(2, '0')`) عشان الشكل يبقى ثابت (`03:20 م`).

### (و) مفتاح الوضع الليلي نفسه

| # | الملف:السطر | الوصف | الإصلاح المقترح |
|---|---|---|---|
| F1 | `screens/profile_screen.dart:737-741` | `SwitchListTile(title: 'الوضع الليلي 🌙', value: store.darkMode, ...)` — **من غير أي `activeColor`/`activeTrackColor`/`thumbColor`**، و`AppTheme` مفيهوش `switchTheme` أصلاً. في الثيم الليلي الـ track بياخد الـ primary الغامق (تركوازي غامق أو لون مخصّص غامق) فالمفتاح كله غامق على خلفية غامقة وحالته مش بتتقرأ — وده مطابق لبلاغ المستخدم («الدايرة غامقة على غامق») | ألوان صريحة للمفتاح: `activeTrackColor` فاتح (مثلاً `Colors.teal.shade200` أو `primary` بدرجة أفتح) + `thumbColor` أبيض، أو `switchTheme` في `AppTheme.dark()`؛ والأفضل كمان label نصي للحالة (تشغيل/إيقاف) |
| F2 | `screens/theme_store_screen.dart:159-164` | نفس المفتاح بنفس العطل (من غير ألوان صريحة) | نفس إصلاح F1 |
| F3 | ملاحظة | باقي الـ switches في `profile_screen.dart` (حوالي سطر 700 و710) **فيها** `activeColor: AppTheme.primary` — يعني المفتاح الليلي هو الاستثناء الوحيد من غير ألوان، وده يفسّر ليه هو بس اللي مش باين | وحّد كل الـ switches على نمط واحد |

### كروت الصور والأفاتار

| # | الملف:السطر | الوصف | الإصلاح المقترح |
|---|---|---|---|
| G1 | `screens/media_gallery_screen.dart:57` | **كروت الصور/الصوت**: `color: AppTheme.primaryLight` (فاتح) + نص «صورة»/«رسالة صوتية» من غير لون (أبيض في الليلي) = مش باين + اسم المُرسل `Colors.grey` 11px باهت | خلفية غامقة من الثيم + نص يتبع الثيم |
| G2 | `widgets/user_avatar.dart:219` | حلقة فاصلة بيضاء 2px بين الإطار الفخم والأفاتار (`color: Colors.white`) — في الليلي بتبان كهالة بيضاء حوالين الصورة | لون الفاصل يتبع الثيم (`colorScheme.surface` في الليلي) |
| G3 | `widgets/user_avatar.dart:80` | إطار «بلاتيني»: التدرّج بيبدأ من `0xFFECEFF1` (أبيض تقريباً) — لو المالك مختاره، الإطار بيبان أبيض فاضي | غمّق بداية التدرّج أو بدّله بلون معدني أغمق |
| G4 | `screens/chat_screen.dart:636-638` | أفاتار الجروب في شريط المحادثة: `backgroundColor: Colors.white24` + أيقونة بيضاء — شفاف وباهت على شريط غامق | `colorScheme.onPrimary` بشفافية أعلى أو لون ثابت أوضح |
| G5 | — | **الأفاتار الأبيض الفاضي للمالك: لم يتحدد مكانه من الكود الثابت بدقة.** مفيش أي خلفية أفاتار بيضاء في الكود: `avatarBackgroundColor` (`user_avatar.dart:14-32`) بيرجع دايماً لون غامق (من الاسم أو من الـ picker اللي فيه 6 ألوان غامقة بس — `profile_screen.dart:107-114`، مفيهوش أبيض)، و`initial` بيرجع `'؟'` لو الاسم فاضي (`models/models.dart:195-196`). **المشتبه فيهم**: (1) إطار بلاتيني G3 + الحلقة البيضاء G2 مع بعض = قرص أبيض فاضي؛ (2) صورة بروفايل مرفوعة بخلفية بيضاء؛ (3) الأفاتار في شريط الحالات لو لون الحالة أبيض. **محتاج سكرين شوت من المستخدم لتحديد المكان بالظبط** | كإصلاح وقائي: خلّي `avatarBackgroundColor` يرجع لون غامق دايماً (fallback لو القيمة المخزّنة فاتحة/بيضاء)، وتأكد إن حرف الـ initial بيتعرض دايماً، وغمّق فاصل الإطار في الليلي |

### مسح إضافي — هاردكود فاتح في باقي الشاشات والـ dialogs والـ sheets

| # | الملف:السطر | الوصف |
|---|---|---|
| S1 | `screens/auth_screen.dart:906` | كارت مزايا كود الدعوة: `color: AppTheme.primaryLight` + نص افتراضي (أبيض) = مش باين |
| S2 | `screens/maintenance_screen.dart:21` | `Scaffold backgroundColor: AppTheme.background` (فاتح ثابت) — **خلفية الشاشة كلها فاتحة في الليلي** |
| S3 | `screens/maintenance_screen.dart:50` | حاوية `color: AppTheme.primaryLight` — نفس النمط |
| S4 | `screens/feature_request_dialog.dart:73` | ديالوج طلب ميزة: حاوية `color: Colors.amber.shade50` + نص افتراضي = مش باين |
| S5 | `widgets/report_dialog.dart` | **سليم** — مفيهوش أي لون هاردكود، ماشي على الثيم (نموذج يُحتذى) |
| S6 | `screens/chat_screen.dart:300` (الـ bottom sheet) | شيت خيارات الرسالة: ماشي على الثيم (مفيهوش لون هاردكود) — **سليم** |
| S7 | `screens/my_badges_screen.dart:127,191,209,215` | شرايح شارات `amber.shade100` / `grey.shade200` / `grey.shade400` + نص أبيض — نفس نمط الكروت الفاتحة |
| S8 | `screens/ticket_details_screen.dart:93,204,284,359,389,455` | بانرات `green.shade50` / `grey.shade100` / `amber.shade50` / `primaryLight` / `grey.shade200` + نص افتراضي — نفس النمط |
| S9 | `screens/banned_screen.dart:188,201` | بانرات `amber.shade50` / `green.shade50` / `orange.shade50` — نفس النمط |
| S10 | `screens/forced_message_screen.dart:40,49,55,73,91` | حاويات `Colors.white` + نص `white70` — **محتاج تحقق بصري**: لو الخلفية الأساسية غامقة فالنص الأبيض مقروء، ولو الحاوية البيضاء هي الخلفية فالنص مش باين |
| S11 | `screens/support_screen.dart:81,106,113` | كروت الدعم `color: AppTheme.primaryLight` + أيقونة بيضاء — نفس نمط الكروت الفاتحة |
| S12 | `screens/saved_messages_screen.dart:46` | أفاتار النجمة `backgroundColor: AppTheme.primaryLight` — دائرة فاتحة خارج الثيم |
| S13 | `screens/users_screen.dart` (باقي الشاشة) | بطاقات الطاقم بتدرّجات لونية غامقة — سليمة نسبياً؛ المشكلة الوحيدة هي البحث (C2) |
| S14 | `screens/admin_screen.dart` (كله تقريباً) | **سليم في معظمه** — ماشي على helpers `_cardC/_txtC/_mutC` الواعية للثيم. الباقي (`red.shade900`/`amber.shade900` مع نص أبيض في سطور 1685/1815، و`white12/white24` للفواصل) مقصود داخل كروت غامقة |
| S15 | `screens/locked_features_screen.dart:79-104` | نصوص بيضاء — غالباً مقصودة (الشاشة بخلفية ملوّنة غامقة) — **تحقق بصري فقط** |
| S16 | `screens/points_screen.dart`, `screens/groups_directory_screen.dart`, `screens/new_chat_screen.dart`, `screens/leaderboard_screen.dart` | مفيهاش هاردكود فاتح — سليمة من المسح |

---

## 3) التوصية العامة للإصلاح (مرة واحدة بدل 49 تعديل متناثر)

1. **إصلاح مركزي في `lib/core/app_theme.dart`** (يحل ~70% من المشاكل لوحده):
   - أضف نظائر غامقة لكل لون ثابت (`primaryLightDark` / `myBubbleDark` / `otherBubbleDark` / `surfaceDark`) أو دوال `...ForBrightness`.
   - أضف لـ `dark()`: `inputDecorationTheme` (fill غامق + hint واضح)، `dialogTheme` (خلفية `0xFF1E1E1E`)، `bottomSheetTheme`، `switchTheme` (thumb أبيض + track فاتح)، `dividerTheme`، و`textTheme` بألوان فاتحة مضمونة.
   - أو — الأفضل معمارياً — اعمل helper واحد على نمط `admin_screen.dart` (زي `_cardC/_txtC`) يتستخدم في كل الشاشات بدل الهاردكود.
2. **دالة وقت مركزية** (قسم هـ): `Directionality(ltr)` + تصفير الساعة، وتستبدل كل مواضع H1–H8.
3. **قاعدة**: أي `Text` جوه `Container`/`Card` بلون خلفية صريح **لازم** ياخد `color` صريح مناسب للخلفية دي (مش لون الثيم الافتراضي) — أو الخلفية نفسها تبقى من الثيم.
4. **تحقق بصري بعد الإصلاح**: سكرينات لكل شاشة في الوضعين (فاتح/ليلي) لأن بعض الحالات (G5، S10، S15) مش محسومة من الكود الثابت.

---

## 4) أخطر 5 مشاكل (بالترتيب)

1. **(ج) حقول البحث والإدخال — C1/C2/C3 + D9**: النص المكتوب **أبيض على خلفية بيضاء/فاتحة** (لون نص الثيم الليلي + fill فاتح) = المستخدم مش شايف اللي بيكتبه أصلاً. ده عطل وظيفي مش شكلي.
2. **(د) فقاعات المساعد الذكي — D15**: نص الرسايل (AI والمستخدم) أبيض على فقاعات بيضاء/خضراء فاتحة = **مش باين خالص**.
3. **(د) كارت الاستطلاع — D14**: `Card(color: Colors.white)` + نص أبيض = محتوى الاستطلاع كله مش باين في الليلي.
4. **(ب) كروت الإشعارات غير المقروءة — B1**: العنوان (أهم معلومة في الكارت) أبيض على `primaryLight` = مش باين.
5. **(هـ) الوقت المعكوس — H1–H8**: كل الأوقات في الرسايل والإشعارات (وغيرها) بتظهر معكوسة (`20:3` بدل `3:20`) بسبب غياب `Directionality(ltr)` — عطل شامل في كل الشاشات.
