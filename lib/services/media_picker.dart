// media_picker.dart — منتقي الوسائط (تصدير شرطي حسب المنصة):
// على الويب بيفتح منتقي ملفات للصور (مع تصغير تلقائي) وبيسجّل
// صوت من المايك عن طريق MediaRecorder؛ على باقي المنصات
// بيرجع null/false (غير مدعوم لسه — هيحتاج image_picker
// و record بعدين على الموبايل).
export 'media_picker_stub.dart'
    if (dart.library.html) 'media_picker_web.dart';
