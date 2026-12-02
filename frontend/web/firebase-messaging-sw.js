// Give the service worker access to Firebase Messaging.
// Note that you can only use Firebase Messaging here. Other Firebase libraries
// are not available in the service worker.
importScripts("https://www.gstatic.com/firebasejs/10.7.0/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/10.7.0/firebase-messaging-compat.js");

// Initialize the Firebase app in the service worker by passing in
// your app's Firebase config object.
// https://firebase.google.com/docs/web/setup#config-object
firebase.initializeApp({
    apiKey: "AIzaSyBXcueTXGHoYEmpiD_R_f80rB6oEIY5Zdg",
    authDomain: "scorepatner.firebaseapp.com",
    projectId: "scorepatner",
    storageBucket: "scorepatner.firebasestorage.app",
    messagingSenderId: "685168729318",
    appId: "1:685168729318:web:ea72a840c2a3d635976f27",
    measurementId: "G-KXD40X4KF2"
});

// Retrieve an instance of Firebase Messaging so that it can handle background
// messages.
const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
    console.log(
        '[firebase-messaging-sw.js] Received background message ',
        payload
    );
    // Customize notification here
    const notificationTitle = payload.notification?.title ?? 'ScorePartner';
    const notificationOptions = {
        body: payload.notification?.body ?? '',
        icon: '/favicon.png'
    };

    self.registration.showNotification(notificationTitle, notificationOptions);
});
