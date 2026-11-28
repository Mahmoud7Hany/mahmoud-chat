// logo_picker_stub.dart — نسخة غير الويب: رفع اللوجو غير مدعوم لسه.
// على الموبايل هيحتاج image_picker؛ لحد ما يتضاف، الزرار
// بيظهر رسالة إن الرفع متاح على الويب بس.

/// رفع اللوجو غير مدعوم على المنصة دي.
bool get logoPickerSupported => false;

/// بيرجع null دايماً — مفيش منتقي ملفات هنا.
Future<String?> pickAppLogo() async => null;
