// presence_visibility_stub.dart — نسخة الموبايل/الديسكتوب:
// مفيش أحداث ويب هنا — دورة حياة Flutter (AppLifecycleState)
// هي اللي بتغطي الخلفية/المقدمة، فالتسجيل ده فاضي.
void registerPresenceVisibilityCallbacks({
  required void Function() onHidden,
  required void Function() onVisible,
}) {}

/// على الموبايل الصفحة «ظاهرة» دايماً من وجهة نظر الويب.
bool get isPageVisible => true;
