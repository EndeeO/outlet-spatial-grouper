import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCCwQFi7YKkkLBuBj8pQWONB7BoJgYX0wU', // Reuse maps key if config is identical or placeholder
    appId: '1:1234567890:web:1234567890abcdef',
    messagingSenderId: '1234567890',
    projectId: 'outlet-grouper-spatial',
    authDomain: 'outlet-grouper-spatial.firebaseapp.com',
    storageBucket: 'outlet-grouper-spatial.appspot.com',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCCwQFi7YKkkLBuBj8pQWONB7BoJgYX0wU',
    appId: '1:1234567890:android:1234567890abcdef',
    messagingSenderId: '1234567890',
    projectId: 'outlet-grouper-spatial',
    storageBucket: 'outlet-grouper-spatial.appspot.com',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCCwQFi7YKkkLBuBj8pQWONB7BoJgYX0wU',
    appId: '1:1234567890:ios:1234567890abcdef',
    messagingSenderId: '1234567890',
    projectId: 'outlet-grouper-spatial',
    storageBucket: 'outlet-grouper-spatial.appspot.com',
    iosBundleId: 'com.example.outletGrouperFlutter',
  );
}
