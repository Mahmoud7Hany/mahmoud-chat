// media_picker_web.dart — نسخة الويب (dart:html):
// - اختيار صورة من الجهاز وتصغيرها بخطوات لحد ما تبقى
//   ~150–250KB (JPEG) فتتخزّن في مستند ميديا منفصل
//   تحت المحادثة (≤ 1MB) من غير ما تحتاج Storage.
// - تسجيل صوت من المايك بـ MediaRecorder (webm، 32kbps —
//   الدقيقة حوالي 240KB) بحد أقصى دقيقتين.
// - تشغيل صوت (رابط Storage أو data URL) عن طريق AudioElement.
// الإلغاء أو رفض إذن المايك أو أي خطأ بيرجع null/false
// من غير ما يعمل حاجة.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// منتقي الوسائط مدعوم على الويب.
bool get mediaPickerSupported => true;

/// بيفتح منتقي ملفات (صور بس)، بيصغّر الصورة المختارة
/// لحد ~250KB ويرجع بايتاتها JPEG، أو null لو ألغى.
Future<Uint8List?> pickChatImageBytes() async {
  final completer = Completer<Uint8List?>();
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
      completer.complete(await _resizeToJpegBytes(file));
    } catch (_) {
      input.remove();
      if (!completer.isCompleted) completer.complete(null);
    }
  });
  input.click();
  // لو المستخدم قفل النافذة من غير اختيار، الـ change مش
  // بيحصل — بنرجع null بعد مهلة.
  return completer.future.timeout(
    const Duration(minutes: 5),
    onTimeout: () {
      input.remove();
      return null;
    },
  );
}

/// بيصغّر الصورة بخطوات (1024px/0.75، بعدين 768px/0.6،
/// بعدين 512px/0.5) ويرجع أول نتيجة ≤ 250KB — فالصور
/// تفضل خفيفة وتتخزّن في مستند ميديا (≤ 1MB) مرتاحة.
/// لو ولا خطوة وصلت للحد، بيرجع أصغر نتيجة.
Future<Uint8List> _resizeToJpegBytes(html.File file) async {
  const targetBytes = 250 * 1024;
  const steps = [(1024, 0.75), (768, 0.6), (512, 0.5)];
  final objectUrl = html.Url.createObjectUrl(file);
  try {
    final image = html.ImageElement(src: objectUrl);
    await image.onLoad.first;
    final w = image.naturalWidth;
    final h = image.naturalHeight;
    Uint8List? last;
    for (final (maxSize, quality) in steps) {
      final scale =
          w <= maxSize && h <= maxSize ? 1.0 : maxSize / (w > h ? w : h);
      final outW = (w * scale).round().clamp(1, maxSize);
      final outH = (h * scale).round().clamp(1, maxSize);
      final canvas = html.CanvasElement(width: outW, height: outH);
      canvas.context2D.drawImageScaled(image, 0, 0, outW, outH);
      final dataUrl = canvas.toDataUrl('image/jpeg', quality);
      last = base64Decode(dataUrl.split(',').last);
      if (last.length <= targetBytes) return last;
    }
    return last!;
  } finally {
    html.Url.revokeObjectUrl(objectUrl);
  }
}

// ================= التسجيل الصوتي =================

html.MediaRecorder? _recorder;
html.MediaStream? _micStream;
final List<html.Blob> _chunks = <html.Blob>[];
DateTime? _recordStartedAt;
Completer<RecordedVoice?>? _stopCompleter;

/// بيطلب إذن المايك وبيبدأ التسجيل — بيرجع true لو بدأ،
/// و false لو المستخدم رفض الإذن أو المايك مش متاح.
Future<bool> startVoiceRecording() async {
  try {
    _micStream = await html.window.navigator.mediaDevices
        ?.getUserMedia({'audio': true});
    if (_micStream == null) return false;
    _chunks.clear();
    _recordStartedAt = DateTime.now();
    _stopCompleter = Completer<RecordedVoice?>();
    _recorder = html.MediaRecorder(_micStream!, {
      'mimeType': 'audio/webm',
      // 32kbps: الدقيقة حوالي 240KB — بتتخزّن مرتاحة
      // كـ base64 جوه مستند ميديا منفصل (حد المستند 1MB).
      'audioBitsPerSecond': 32000,
    });
    _recorder!.addEventListener('dataavailable', (event) {
      final blob = (event as html.BlobEvent).data;
      if (blob != null && blob.size > 0) _chunks.add(blob);
    });
    _recorder!.addEventListener('stop', (_) {
      _finishRecording();
    });
    _recorder!.start();
    return true;
  } catch (_) {
    _releaseMic();
    return false;
  }
}

/// بيوقف التسجيل ويرجع البايتات + المدة بالثواني،
/// أو null لو مفيش تسجيل شغال أو مفيش صوت اتسجّل.
Future<RecordedVoice?> stopVoiceRecording() async {
  if (_recorder == null || _stopCompleter == null) return null;
  final completer = _stopCompleter!;
  try {
    _recorder!.stop();
  } catch (_) {
    _releaseMic();
    if (!completer.isCompleted) completer.complete(null);
  }
  return completer.future.timeout(
    const Duration(seconds: 5),
    onTimeout: () {
      _releaseMic();
      return null;
    },
  );
}

/// إلغاء التسجيل من غير إرسال — بيقفل المايك وبيرمي الصوت.
void cancelVoiceRecording() {
  try {
    _recorder?.stop();
  } catch (_) {}
  _releaseMic();
  if (_stopCompleter != null && !_stopCompleter!.isCompleted) {
    _stopCompleter!.complete(null);
  }
  _recorder = null;
  _stopCompleter = null;
}

Future<void> _finishRecording() async {
  final completer = _stopCompleter;
  final startedAt = _recordStartedAt;
  _recorder = null;
  _stopCompleter = null;
  _releaseMic();
  if (completer == null || completer.isCompleted) return;
  try {
    if (_chunks.isEmpty) {
      completer.complete(null);
      return;
    }
    final blob = html.Blob(_chunks, 'audio/webm');
    final reader = html.FileReader();
    reader.readAsArrayBuffer(blob);
    await reader.onLoad.first;
    final bytes = (reader.result as ByteBuffer).asUint8List();
    final seconds = startedAt == null
        ? 0
        : DateTime.now().difference(startedAt).inSeconds;
    completer.complete(RecordedVoice(bytes: bytes, seconds: seconds));
  } catch (_) {
    completer.complete(null);
  }
}

void _releaseMic() {
  try {
    _micStream?.getTracks().forEach((track) => track.stop());
  } catch (_) {}
  _micStream = null;
}

// ================= تشغيل الصوت =================

html.AudioElement? _audio;

/// بيشغّل صوت من رابط (Storage أو data URL) وبيكمل
/// لما يخلص التشغيل أو يحصل خطأ.
Future<void> playAudioUrl(String url) async {
  stopAudio();
  final audio = html.AudioElement(url);
  _audio = audio;
  final completer = Completer<void>();
  void done() {
    if (!completer.isCompleted) completer.complete();
  }

  audio.onEnded.listen((_) => done());
  audio.onError.listen((_) => done());
  try {
    await audio.play();
  } catch (_) {
    done();
  }
  await completer.future.timeout(
    const Duration(minutes: 5),
    onTimeout: () {},
  );
  if (_audio == audio) _audio = null;
}

/// إيقاف التشغيل الحالي (لو فيه).
void stopAudio() {
  try {
    _audio?.pause();
  } catch (_) {}
  _audio = null;
}

/// نتيجة تسجيل صوتي: البايتات + المدة بالثواني.
class RecordedVoice {
  const RecordedVoice({required this.bytes, required this.seconds});

  /// بايتات الصوت (webm).
  final Uint8List bytes;

  /// مدة التسجيل بالثواني.
  final int seconds;
}
