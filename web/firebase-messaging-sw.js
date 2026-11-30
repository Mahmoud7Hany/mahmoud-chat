// firebase-messaging-sw.js — Service Worker لإشعارات FCM على الويب.
// لازم يكون موجود عشان المتصفح يقدر يستقبل إشعارات Push
// حتى والتطبيق مقفول. إعدادات Firebase هنا هي نفسها اللي في
// lib/firebase_options.dart (مفتاح الويب العام — مش سرّي،
// الحماية الحقيقية في قواعد Firestore/Storage).
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyA_3xpGb9u9aBaBA3oz8Tv49DgrR8-O85c',
  authDomain: 'mahmoud-chat-6a064.firebaseapp.com',
  projectId: 'mahmoud-chat-6a064',
  storageBucket: 'mahmoud-chat-6a064.firebasestorage.app',
  messagingSenderId: '909776592138',
  appId: '1:909776592138:web:07963a2b581a8d7b42eef3',
});

const messaging = firebase.messaging();

// ===== Web Push من Cloudflare Worker (مش FCM) — v1.5.3+48 =====
// الـ Worker بيبعت إشعار Web Push عادي (JSON فيه title/body)
// فالـ handler ده بيعرضه حتى والتطبيق مقفول. رسايل FCM
// نفسها ليها شكل تاني (فيها from + data) فبنتخطاها هنا
// عشان الـ handler بتاع Firebase هو اللي يعرضها (من غير ازدواج).
self.addEventListener('push', (event) => {
  let data = {};
  try {
    data = event.data ? event.data.json() : {};
  } catch (_) {
    data = {};
  }
  // رسالة FCM — سيبها للـ handler بتاع Firebase.
  if (data && data.from && data.data) return;
  const title = (data && data.title) || 'رسالة جديدة 💬';
  const body = (data && data.body) || '';
  const options = {
    body: body,
    icon: '/mahmoud-chat/icons/Icon-192.png',
    badge: '/mahmoud-chat/icons/Icon-192.png',
    data: { url: '/mahmoud-chat/' },
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

// الضغط على إشعار الـ Worker بيفتح التطبيق (أو بيركّز على
// التبويب المفتوح أصلاً) — وبيقفل الإشعار.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const url =
    (event.notification.data && event.notification.data.url) ||
    '/mahmoud-chat/';
  event.waitUntil(
    clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then((list) => {
        for (const client of list) {
          if ('focus' in client) return client.focus();
        }
        if (clients.openWindow) return clients.openWindow(url);
      }),
  );
});
