// presence_visibility_web.dart — نسخة الويب من أحداث الحضور:
// - visibilitychange: التاب اتخفى (تبديل تاب/تصغير) أو رجع.
// - pagehide: التاب بيتقفل/بيتنقّل منه — آخر فرصة نعلّم فيها
//   «غير متصل» قبل ما الصفحة تختفي (بأفضل جهد، ممكن الرفع
//   ميلحقش — النبضة القديمة هي الضمان بعد 5 دقايق).
// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// سجّل ردّي فعل على اختفاء/ظهور التاب. بيتنده مرة واحدة
/// من startPresenceTracking().
void registerPresenceVisibilityCallbacks({
  required void Function() onHidden,
  required void Function() onVisible,
}) {
  html.document.addEventListener('visibilitychange', (_) {
    if (html.document.hidden == true) {
      onHidden();
    } else {
      onVisible();
    }
  });
  html.window.addEventListener('pagehide', (_) => onHidden());
}

/// هل التاب ظاهر دلوقتي؟
bool get isPageVisible => html.document.hidden != true;
