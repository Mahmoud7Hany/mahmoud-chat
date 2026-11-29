// media_picker_stub.dart — نسخة غير الويب: الوسائط غير مدعومة لسه.
// على الموبايل هتحتاج image_picker + record؛ لحد ما يتضافوا،
// الأزرار بتظهر رسالة إن الإرسال متاح على الويب بس.
import 'dart:typed_data';

/// منتقي الوسائط غير مدعوم على المنصة دي.
bool get mediaPickerSupported => false;

/// بيرجع null دايماً — مفيش منتقي ملفات هنا.
Future<Uint8List?> pickChatImageBytes() async => null;

/// بيرجع false دايماً — مفيش مايك هنا.
Future<bool> startVoiceRecording() async => false;

/// بيرجع null دايماً — مفيش تسجيل هنا.
Future<RecordedVoice?> stopVoiceRecording() async => null;

/// إلغاء التسجيل — مفيش حاجة تتلغي هنا.
void cancelVoiceRecording() {}

/// تشغيل صوت — غير مدعوم هنا.
Future<void> playAudioUrl(String url) async {}

/// إيقاف الصوت — غير مدعوم هنا.
void stopAudio() {}

/// نتيجة تسجيل صوتي: البايتات + المدة بالثواني.
class RecordedVoice {
  const RecordedVoice({required this.bytes, required this.seconds});

  /// بايتات الصوت (webm).
  final Uint8List bytes;

  /// مدة التسجيل بالثواني.
  final int seconds;
}
