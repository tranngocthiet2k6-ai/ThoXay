import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'api_service.dart';

Future<FirebaseAuth> configuredFirebaseAuth() async {
  try {
    if (Firebase.apps.isEmpty) {
      if (kIsWeb) {
        const key = String.fromEnvironment('FIREBASE_API_KEY');
        const id = String.fromEnvironment('FIREBASE_APP_ID');
        const project = String.fromEnvironment('FIREBASE_PROJECT_ID');
        const sender = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
        const domain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
        if ([key, id, project, sender, domain].any((v) => v.isEmpty)) {
          throw const ApiException(
            'Dịch vụ xác minh chưa được cấu hình. Vui lòng liên hệ hỗ trợ.',
            503,
          );
        }
        await Firebase.initializeApp(
          options: const FirebaseOptions(
            apiKey: key,
            appId: id,
            messagingSenderId: sender,
            projectId: project,
            authDomain: domain,
          ),
        );
      } else {
        await Firebase.initializeApp();
      }
    }
    final auth = FirebaseAuth.instance;
    if (kIsWeb) await auth.setPersistence(Persistence.NONE);
    await auth.setLanguageCode('vi');
    return auth;
  } on ApiException {
    rethrow;
  } on Object {
    throw const ApiException(
      'Dịch vụ xác minh chưa sẵn sàng. Vui lòng thử lại sau.',
      503,
    );
  }
}
