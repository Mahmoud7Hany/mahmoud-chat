// presence_visibility.dart — أحداث ظهور/اختفاء التاب على الويب
// (visibilitychange/pagehide) عشان نبضة الحضور تتوقف لحظة
// اختفاء التاب، وتتعلم «غير متصل» بأفضل جهد قبل القفل.
// الملف ده مجرد موزّع: بيصدّر نسخة الويب لو التطبيق شغال
// على الويب، ونسخة الـ stub الفاضية (من غير أي عمل) لو شغال
// موبايل/ديسكتوب — دورة حياة Flutter (AppLifecycleState)
// هي اللي بتغطي الموبايل، وأحداث الويب دي زيادة للتاب.
export 'presence_visibility_stub.dart'
    if (dart.library.html) 'presence_visibility_web.dart';
