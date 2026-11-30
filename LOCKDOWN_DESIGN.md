# Lockdown (إغلاق الموقع بالكامل) — تصميم v1.5.0

## القرارات (أقرّها المالك ضمناً بطلبه — تُذكر في تقرير التسليم)
- **الكود لشخص واحد**: الكود بيتربط بمستخدم واحد عند أول استخدام (boundUserId). نفس المستخدم يقدر يستخدمه على كل أجهزته؛ مستخدم تاني مينفعش يستخدمه. المالك يقدر ينشئ أكتر من كود دفعة واحدة.
- **المستثنون**: المالك (superAdmin) + الأدمن (admin) + أي مودريتور (role == moderator، حتى من غير panelAccess) — الإعفاء بالدور مش بإذن اللوحة. ده إعفاء خاص بالإغلاق بس؛ مش بيغيّر تصميم الصلاحيات ولا إذن اللوحة.
- **الإغلاق on/off مش بيلغي المنح**: منح الدخول (lockdownAccess) بتفضل سارية لو الإغلاق اتقفل واتفتح تاني، لحد ما الكود يتلغي أو ينتهي. المالك يلغي الأكواد عشان يجبر إعادة دخول.
- **التحقق في السيرفر**: القواعد هي اللي بتمنع؛ التطبيق واجهة بس. أي REST بتوكن مستخدم عادي من غير منح صالح → 403 على كل المجموعات.

## نموذج البيانات (Firestore)
- `lockdown/state` (مستند واحد): `{ enabled: bool, enabledAt: timestamp, enabledBy: userId }`. غياب المستند = مقفول off.
- `lockdownCodes/{code}` — الـ id هو الكود نفسه (12 حرف عشوائي من أبجدية بدون التباس: `ABCDEFGHJKMNPQRSTUVWXYZ23456789`):
  `{ code, createdBy, createdAt, expiresAt: timestamp|null (null = دائم), boundUserId: string|null, revoked: bool, revokedAt: timestamp|null, note: string }`
- `lockdownAccess/{userId}`: `{ userId, codeId, grantedAt: timestamp, expiresAt: timestamp|null }` (منحة غير قابلة للتعديل؛ الإلغاء بيتم من الكود).
- `lockdownAttempts/{userId}`: `{ userId, failedCount: int, lockedUntil: timestamp|null, lastAttemptAt: timestamp }` (قفل 15 دقيقة بعد كل 5 محاولات فاشلة).

## القواعد (firestore.rules) — مبادئ
- دوال جديدة (تعبيرات فقط، مفيش if داخل الدوال):
  - `lockdownOn()` = `get(lockdown/state).data.get('enabled', false) == true`
  - `isLockdownExempt()` = `signedIn() && myRole() in ['superAdmin','admin','moderator']`
  - `lockdownCode(codeId)` = `get(lockdownCodes/{codeId}).data` (helper)
  - `hasValidGrant()` = فيه lockdownAccess ليّا + codeId مش فاضي + المنحة مش منتهية + الكود مش ملغي + الكود مربوط بيّا + الكود مش منتهي (let + ternary عشان الـ get ميتنفذش لو codeId فاضي)
  - `lockdownAllows()` = `!lockdownOn() || isLockdownExempt() || hasValidGrant()`
  - `attemptLocked()` = `lockdownAttempts/{myUid}.lockedUntil > request.time`
- **البوابة**: `&& lockdownAllows()` بتتضاف لكل `allow` في كل المجموعات ما عدا الاستثناءات تحت. القواعد الموجودة مش بتتضعّف — البوابة AND إضافي بس.
- **استثناءات (من غير بوابة)** — اللي لازم يفضل شغال عشان الدخول/التسجيل:
  - `lockdown/state`: قراءة أي مسجّل؛ كتابة المالك بس.
  - `lockdownCodes/{code}`: get أي مسجّل + مش مقفول محاولات؛ list للطاقم؛ create/delete للمالك؛ update للمالك أو انتقال الربط (boundUserId: null→أنا أو أنا→أنا، وحقل واحد بس، والكود مش ملغي ومش منتهي).
  - `lockdownAccess/{userId}`: قراءة صاحبه/الطاقم؛ create لصاحبه بشروط (userId == أنا، حقول مسموحة بس، الكود مربوط بيّا + مش ملغي + مش منتهي + expiresAt المكتوبة == expiresAt الكود)؛ update ممنوع؛ delete للمالك.
  - `lockdownAttempts/{userId}`: قراءة/كتابة صاحبه بس؛ create بـ failedCount==1؛ update بزيادة 1 بالظبط وحقول مسموحة بس وlockedUntil متتزايدش للورا.
  - إنشاء البروفايل وقت التسجيل (`users`/`publicProfiles`/`userAccess` create لصاحبه بالحقول الافتراضية) — من غير بوابة، عشان مستخدم جديد يقدر يسجّل أثناء الإغلاق وبعدين يدخل كود.
  - `passwordResetAttempts` create — استرجاع كلمة السر يفضل شغال.
  - `authUsers` — حل الهوية (الـ get الداخلي في القواعد مش بيتأثر بالـ allow أصلاً).
  - `deviceBans` قراءة — فحص الحظر عند الدخول.
  - `adminCodes` get و`accessGrants` get — الكود نفسه هو السر (زي inviteCodes get)؛ المنح دي للوحة مش بتتجاوز الإغلاق.
  - `inviteCodes` get — قراءة كود بالـ id (الكود هو السر)؛ الـ list للطاقم. التسجيل بكود دعوة يفضل شغال أثناء الإغلاق.
- **كل حاجة تانية** (conversations/messages/joinAttempts/groupDirectory/tickets/notifications/reports/featureRequests/badgeDefs/rewards/activityLog/pointsLog/nameChangeHistory/banRecords/pairBlocks/chatRequests/scheduledMessages/polls/statuses/forcedMessages/notices/broadcasts/settings/deviceBans-write/users-read+update/publicProfiles-read+update/userAccess-read+update): `&& lockdownAllows()`.
- **حد الـ get في القواعد**: 10 لكل طلب — أسوأ حالة (قراءة محادثة أثناء الإغلاق) ≈ 6 gets. متتجاوزش.

## تدفق الاسترداد (التطبيق — transaction على مرحلتين)
1. قراءة الكود (get): مش موجود → كود غلط (سجّل محاولة فاشلة). ملغي/منتهي/مربوط بحد تاني → رسالة مناسبة.
2. ربط الكود: update لـ boundUserId=أنا (قاعدة الربط). لو فشل (حد سبقني) → «الكود مستخدم».
3. إنشاء المنحة: create لـ lockdownAccess/{أنا} (قاعدة التحقق من الكود). لو الكود اتربط بيّا بس المنحة مكملتش (الشبكة قطعت) → إعادة المحاولة بتنجح لأن الكود مربوط بيّا أصلاً.
- **المحاولات**: كل كود غلط → failedCount+1؛ كل 5 → lockedUntil = الآن + 15 دقيقة. القاعدة بتمنع قراءة الأكواد طول ما lockedUntil في المستقبل.

## التطبيق (Flutter)
- **نماذج جديدة** في `lib/models/models.dart`: `LockdownState`, `LockdownCode`, `LockdownAccess` + fromJson/toJson + `copyWith` لو لزم.
- **ChatStore**:
  - `LockdownState? lockdownState` + `LockdownAccess? myLockdownAccess` + `bool get isLockedOut` (الإغلاق شغال && مش معفي && مفيش منحة صالحة).
  - مستمع مباشر (doc snapshots مش الـ sync العام) على `lockdown/state` من أول التشغيل + على `lockdownAccess/{uid}` + على الكود المربوط بعد الدخول. أي تغيير → إعادة حساب → notifyListeners (طرد فوري).
  - عند `isLockedOut`: إيقاف الـ push للسحابة (تأجيل مش فشل) + عدم تحميل بيانات السحابة في الـ boot.
  - دوال: `redeemLockdownCode(code)` (بيرجع نتيجة: ok / wrongCode / expired / revoked / alreadyUsed / attemptsLocked + رسالة)، `setLockdownEnabled(bool)`، `createLockdownCode({Duration? expiresIn, String? note})`، `createLockdownCodesBulk(int count, ...)`، `revokeLockdownCode(code)`، `deleteLockdownCode(code)`، `recordFailedAttempt()`.
  - توليد الكود: 12 حرف عشوائي آمن (`Random.secure`، أبجدية بدون 0/O/1/I/L).
- **شاشة جديدة** `lib/screens/lockdown_screen.dart`: أيقونة قفل، «الموقع مغلق مؤقتاً»، حقل إدخال كود + زرار، المحاولات المتبقية، رسائل الخطأ، ولو عنده منحة بوقت: وقت الانتهاء + عدّاد تنازلي حي. زر «تسجيل خروج».
- **لوحة المالك**: تبويب جديد «الإغلاق الكامل 🔒» يظهر للمالك بس (superAdmin) — سويتش رئيسي + إنشاء كود (مدة اختيارية أو دائم + ملاحظة) + إنشاء دفعة + قائمة الأكواد (الكود، الحالة: نشط/مربوط بمين/منتهي/ملغي، الانتهاء، زر إلغاء، زر حذف). الأكواد بتتقرا مباشرة من Firestore (مش من الـ sync العام — الـ list للطاقم بس).
- **الجذر (main.dart)**: لو `store.isLockedOut` → `LockdownScreen` بدل `HomeScreen`. الفحص يتم بعد قراءة حالة الإغلاق في الـ boot وقبل تحميل باقي البيانات.
- **التسجيل أثناء الإغلاق**: بعد التسجيل/الدخول، لو الإغلاق شغال ومفيش منحة ومش معفي → شاشة الإغلاق (مش الرئيسية).
- **الأوفلاين**: آخر حالة معروفة «إغلاق شغال» + مفيش منحة → يفضل مقفول. منحة موجودة → تتفحص صلاحيتها بالساعة المحلية لحد انتهائها.

## الحالات المطلوب تغطيتها (تحقق حي)
1. كود انتهى وأنا في الجلسة → طرد فوري لشاشة الإغلاق.
2. كود اتلغى وأنا في الجلسة → طرد فوري + REST يترفض.
3. الإغلاق اتشغّل واتقفل تاني → الدخول بيرجع فوراً (المنح القديمة سارية).
4. تسجيل جديد أثناء الإغلاق → يسجّل وبعدين شاشة الإغلاق.
5. محاولات كود غلط → بعد 5 محاولات قفل 15 دقيقة.
6. أكتر من جهاز لنفس المستخدم → المنحة على مستوى المستخدم؛ الإلغاء بيطرد كل الأجهزة.
7. reload → يفضل مقفول لو مفيش منحة.
8. أوفلاين → fail-closed على آخر حالة معروفة.
9. REST بتوكن مستخدم عادي من غير كود → 403 على conversations/messages/publicProfiles وكل حاجة؛ وcode get → 200.
10. المالك/المشرفين → مش بيشوفوا شاشة الإغلاق أصلاً.

## حدود معروفة (تُذكر بصراحة في التقرير)
- التحقق الحي بتوكن مستخدم عادي للواجهة (شاشة الإغلاق/الكود/الطرد) محتاج جلسة مستخدم عادي — باسوردات mosta1-4 مش معروفة؛ التحقق الكامل للواجهة على المستخدم (هو قال هيختبر كل حالة حي). التحقق من عندي: REST بتوكن مجهول + واجهة المالك + قواعد.
- قفل المحاولات بيتسجّل من التطبيق (عميل متعاون)؛ الحماية الحقيقية ضد التخمين هي الكود العشوائي 12 حرف (مستحيل تخمينه عملياً).
