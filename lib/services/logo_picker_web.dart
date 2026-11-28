// logo_picker_web.dart — نسخة الويب (dart:html):
// بيفتح نافذة اختيار ملف (صور بس)، وبيصغّر الصورة المختارة
// لـ 256px كحد أقصى (مع الحفاظ على النسبة) عن طريق canvas،
// وبيرجع data URL بصيغة PNG — جاهز يتخزّن في الإعدادات.
// الإلغاء أو أي خطأ بيرجع null من غير ما يعمل حاجة.
import 'dart:async';

// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// رفع اللوجو مدعوم على الويب.
bool get logoPickerSupported => true;

/// بيفتح منتقي الملفات ويرجع data URL للصورة المصغّرة، أو null.
Future<String?> pickAppLogo() async {
  final completer = Completer<String?>();
  // عنصر input مخفي في الصفحة (لازم يبقى في الـ DOM عشان
  // المتصفح يسمح بفتح نافذة الاختيار من كليك برمجي).
  final input = html.FileUploadInputElement()
    ..accept = 'image/*'
    ..style.display = 'none';
  html.document.body?.append(input);
  input.onChange.listen((_) async {
    try {
      final file = input.files?.firstOrNull;
      input.remove();
      if (file == null) {
        completer.complete(null);
        return;
      }
      completer.complete(await _resizeToDataUrl(file));
    } catch (_) {
      input.remove();
      if (!completer.isCompleted) completer.complete(null);
    }
  });
  input.click();
  // لو المستخدم قفل النافذة من غير اختيار، الـ change مش
  // بيحصل — بنرجع null بعد مهلة (المتصفح بيقفّل النافذة).
  return completer.future.timeout(
    const Duration(minutes: 5),
    onTimeout: () {
      input.remove();
      return null;
    },
  );
}

/// بيصغّر الصورة لـ 256px كحد أقصى (مع الحفاظ على النسبة)
/// وبيرجعها data URL بصيغة PNG (بتحافظ على الشفافية للوجو).
Future<String> _resizeToDataUrl(html.File file) async {
  const maxSize = 256;
  final objectUrl = html.Url.createObjectUrl(file);
  try {
    final image = html.ImageElement(src: objectUrl);
    await image.onLoad.first;
    final w = image.naturalWidth;
    final h = image.naturalHeight;
    final scale = w <= maxSize && h <= maxSize
        ? 1.0
        : maxSize / (w > h ? w : h);
    final outW = (w * scale).round().clamp(1, maxSize);
    final outH = (h * scale).round().clamp(1, maxSize);
    final canvas = html.CanvasElement(width: outW, height: outH);
    canvas.context2D.drawImageScaled(image, 0, 0, outW, outH);
    return canvas.toDataUrl('image/png');
  } finally {
    html.Url.revokeObjectUrl(objectUrl);
  }
}
