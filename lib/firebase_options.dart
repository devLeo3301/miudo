// File generated for FlutterFire configuration of Miúdo (miudo-financas-app).
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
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
      case TargetPlatform.macOS:
        return macos;
      case TargetPlatform.windows:
        return windows;
      case TargetPlatform.linux:
        throw UnsupportedError(
          'DefaultFirebaseOptions have not been configured for linux - '
          'you can reconfigure this by running the FlutterFire CLI again.',
        );
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDUQKNV2ShMMRM4GHxsNqZqqnl2gqwc34w',
    appId: '1:525102024670:web:64cb77506cb9eaee14ff4f',
    messagingSenderId: '525102024670',
    projectId: 'miudo-financas-app',
    authDomain: 'miudo-financas-app.firebaseapp.com',
    storageBucket: 'miudo-financas-app.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBbLjfR2qGSeVDwXFvDbuZDwaB6p_m7bno',
    appId: '1:525102024670:android:f95afb90bc4ad25d14ff4f',
    messagingSenderId: '525102024670',
    projectId: 'miudo-financas-app',
    storageBucket: 'miudo-financas-app.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyD384vRpSjm4wpzAxX9JdJkKvvkDPOuwfk',
    appId: '1:525102024670:ios:93bd4f772fffd45b14ff4f',
    messagingSenderId: '525102024670',
    projectId: 'miudo-financas-app',
    storageBucket: 'miudo-financas-app.firebasestorage.app',
    iosBundleId: 'dev.leonard.miudo',
  );

  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyD384vRpSjm4wpzAxX9JdJkKvvkDPOuwfk',
    appId: '1:525102024670:ios:93bd4f772fffd45b14ff4f',
    messagingSenderId: '525102024670',
    projectId: 'miudo-financas-app',
    storageBucket: 'miudo-financas-app.firebasestorage.app',
    iosBundleId: 'dev.leonard.miudo',
  );

  static const FirebaseOptions windows = FirebaseOptions(
    apiKey: 'AIzaSyDUQKNV2ShMMRM4GHxsNqZqqnl2gqwc34w',
    appId: '1:525102024670:web:64cb77506cb9eaee14ff4f',
    messagingSenderId: '525102024670',
    projectId: 'miudo-financas-app',
    authDomain: 'miudo-financas-app.firebaseapp.com',
    storageBucket: 'miudo-financas-app.firebasestorage.app',
  );
}
