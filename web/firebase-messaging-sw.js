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
