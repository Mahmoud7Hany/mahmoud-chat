# Cloudflare Worker — إشعارات Web Push (v1.5.3+48)

الـ Worker ده هو اللي بيبعت إشعارات Web Push للمستلمين بعد كل
رسالة DM/مجموعة. التطبيق بيبعتله اشتراكات المستلمين + العنوان +
النص + توكن Firebase ID بتاع المُرسل، والـ Worker بيتحقق من
التوكن بمفاتيح Google العامة (من غير أي service account)،
وبيعمل rate-limit، وبعدين بيبعت بمفتاح VAPID.

## خطوات النشر (محمود ينفذها بنفسه)

من مجلد `worker/`:

```bash
npm install
# 1) توليد زوج مفاتيح VAPID (مرة واحدة):
npx web-push generate-vapid-keys
# هيطبع مفتاح عام (Public Key) ومفتاح خاص (Private Key).
# 2) حفظ المفتاحين كـ secrets في الـ Worker (مش في أي ملف):
npx wrangler secret put VAPID_PUBLIC_KEY
npx wrangler secret put VAPID_PRIVATE_KEY
# 3) النشر:
npm run deploy
```

بعد النشر هيظهر رابط الـ Worker شبه:
`https://mahmoud-chat-push.<subdomain>.workers.dev`

## اللي بيرجع لمحمود بعد النشر (من غير أي سرّ في الشات)

1. **رابط الـ Worker بالظبط** — عشان أحطه ثابت في التطبيق
   (طول ما هو فاضي الإرسال بيعمل no-op).
2. **المفتاح العام VAPID بس** — عشان أحطه ثابت في التطبيق
   (المفتاح العام مش سرّي). المفتاح الخاص يفضل secret
   في الـ Worker بس، ومبيتكتبش في الشات ولا في الريبو أبداً.

## ملحوظات

- Free tier بس — من غير كارت ولا ترقية.
- الـ Worker مبيحتاجش Firebase service account أبداً.
- الـ CORS مسموح لموقع التطبيق الحي بس
  (`https://mahmoud7hany.github.io`).
- حد الإرسال: 30 طلب في الدقيقة لكل مُرسل + 100 اشتراك
  كحد أقصى في الطلب الواحد.
- لو `wrangler deploy` طلب تسجيل دخول، الدخول بحساب
  Cloudflare بتاع محمود (Google sign-in) من المتصفح.
