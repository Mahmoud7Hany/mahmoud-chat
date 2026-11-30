// worker/src/index.js — Cloudflare Worker لبعت إشعارات Web Push (v1.5.3+48).
// التطبيق (المُرسل) بيبعت POST فيه اشتراكات المستلمين + العنوان +
// النص القصير + توكن Firebase ID بتاعه. الـ Worker بيتحقق من
// التوكن بمفاتيح Google العامة (من غير أي service account)،
// وبيعمل rate-limit بسيط، وبعدين بيبعت Web Push لكل اشتراك
// بمفتاح VAPID (الخاص secret في الـ Worker — أبداً في الريبو).
// مجاني (Free tier) ومن غير أي مفتاح سرّي في الكود.

import { createRemoteJWKSet, jwtVerify } from 'jose';
import * as webPush from 'web-push';

const FIREBASE_PROJECT_ID = 'mahmoud-chat-6a064';
const ISSUER = `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`;
// مفاتيح Google العامة للتحقق من توكنات Firebase ID.
const GOOGLE_JWKS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';
const JWKS = createRemoteJWKSet(new URL(GOOGLE_JWKS_URL));

// الأصل الوحيد المسموح يطلب من المتصفح (موقع التطبيق الحي).
const APP_ORIGIN = 'https://mahmoud7hany.github.io';
// موضوع VAPID — رابط التطبيق (مسموح يكون URL بدل بريد).
const VAPID_SUBJECT = 'https://mahmoud7hany.github.io/mahmoud-chat/';

// حد الإرسال: 30 طلب إرسال في الدقيقة لكل مُرسل (best-effort،
// لكل isolate — حماية بسيطة ضد التفريخ مش جدار كامل).
const MAX_SENDS_PER_MINUTE = 30;
const MAX_SUBSCRIPTIONS_PER_REQUEST = 100;

const rateLimits = new Map();

function isRateLimited(uid) {
  const now = Date.now();
  const entry = rateLimits.get(uid);
  if (!entry || now - entry.windowStart >= 60000) {
    rateLimits.set(uid, { windowStart: now, count: 1 });
    return false;
  }
  entry.count += 1;
  return entry.count > MAX_SENDS_PER_MINUTE;
}

function corsHeaders(origin) {
  const headers = {
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Max-Age': '86400',
  };
  if (origin === APP_ORIGIN) {
    headers['Access-Control-Allow-Origin'] = origin;
  }
  return headers;
}

function jsonResponse(obj, status, origin) {
  return new Response(JSON.stringify(obj), {
    status,
    headers: { 'Content-Type': 'application/json', ...corsHeaders(origin) },
  });
}

export default {
  async fetch(request, env) {
    const origin = request.headers.get('Origin') || '';

    // Preflight من المتصفح.
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(origin) });
    }
    if (request.method !== 'POST') {
      return jsonResponse({ error: 'method_not_allowed' }, 405, origin);
    }

    // 1) تحقق من توكن Firebase ID بتاع المُرسل.
    const auth = request.headers.get('Authorization') || '';
    const token = auth.startsWith('Bearer ') ? auth.slice(7) : '';
    if (!token) {
      return jsonResponse({ error: 'unauthorized' }, 401, origin);
    }
    let uid;
    try {
      const { payload } = await jwtVerify(token, JWKS, {
        issuer: ISSUER,
        audience: FIREBASE_PROJECT_ID,
      });
      uid = payload.sub;
    } catch (_) {
      return jsonResponse({ error: 'unauthorized' }, 401, origin);
    }
    if (!uid || typeof uid !== 'string') {
      return jsonResponse({ error: 'unauthorized' }, 401, origin);
    }

    // 2) Rate limit لكل مُرسل.
    if (isRateLimited(uid)) {
      return jsonResponse({ error: 'rate_limited' }, 429, origin);
    }

    // 3) جسم الطلب: الاشتراكات + العنوان + النص.
    let body;
    try {
      body = await request.json();
    } catch (_) {
      return jsonResponse({ error: 'bad_request' }, 400, origin);
    }
    const subs = Array.isArray(body.subscriptions) ? body.subscriptions : [];
    const title =
      typeof body.title === 'string' && body.title.length > 0
        ? body.title.slice(0, 100)
        : 'رسالة جديدة 💬';
    const text =
      typeof body.body === 'string' ? body.body.slice(0, 200) : '';
    if (subs.length === 0) {
      return jsonResponse({ sent: 0, failed: 0 }, 200, origin);
    }
    if (subs.length > MAX_SUBSCRIPTIONS_PER_REQUEST) {
      return jsonResponse({ error: 'too_many_subscriptions' }, 400, origin);
    }

    // 4) مفاتيح VAPID — secrets بيضبطها محمود في الداشبورد.
    if (!env.VAPID_PUBLIC_KEY || !env.VAPID_PRIVATE_KEY) {
      return jsonResponse({ error: 'not_configured' }, 500, origin);
    }
    webPush.setVapidDetails(
      VAPID_SUBJECT,
      env.VAPID_PUBLIC_KEY,
      env.VAPID_PRIVATE_KEY,
    );

    // 5) الإرسال لكل اشتراك — بنرجع عدّادات بس (من غير تفاصيل).
    const payloadStr = JSON.stringify({ title, body: text });
    let sent = 0;
    let failed = 0;
    await Promise.all(
      subs.map(async (sub) => {
        try {
          await webPush.sendNotification(sub, payloadStr);
          sent += 1;
        } catch (_) {
          // اشتراك منتهي (410/404) أو endpoint غلط — بنعدّه فشل بس.
          failed += 1;
        }
      }),
    );
    return jsonResponse({ sent, failed }, 200, origin);
  },
};
