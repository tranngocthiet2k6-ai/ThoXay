import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'api_service.dart';

abstract class PhoneAuthClient {
  bool get automaticallyVerified => false;
  Future<void> start(String localPhone);
  Future<String> confirm(String code);
  Future<void> cancel();
}

class FirebasePhoneAuthClient extends PhoneAuthClient {
  FirebaseAuth? _auth;
  ConfirmationResult? _web;
  String? _verificationId, _token;
  int _generation = 0;
  @override
  bool get automaticallyVerified => _token != null;
  Future<FirebaseAuth> _client() async {
    if (_auth != null) return _auth!;
    try {
      FirebaseApp app;
      if (Firebase.apps.isNotEmpty) {
        app = Firebase.app();
      } else if (kIsWeb) {
        const key = String.fromEnvironment('FIREBASE_API_KEY');
        const id = String.fromEnvironment('FIREBASE_APP_ID');
        const project = String.fromEnvironment('FIREBASE_PROJECT_ID');
        const sender = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
        const domain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
        if ([key, id, project, sender, domain].any((v) => v.isEmpty)) {
          throw const ApiException(
            'Firebase Web chưa được cấu hình xác minh điện thoại.',
            503,
          );
        }
        app = await Firebase.initializeApp(
          options: const FirebaseOptions(
            apiKey: key,
            appId: id,
            messagingSenderId: sender,
            projectId: project,
            authDomain: domain,
          ),
        );
      } else {
        app = await Firebase.initializeApp();
      }
      _auth = FirebaseAuth.instanceFor(app: app);
      if (kIsWeb) await _auth!.setPersistence(Persistence.NONE);
      await _auth!.setLanguageCode('vi');
      return _auth!;
    } on ApiException {
      rethrow;
    } on Object {
      throw const ApiException(
        'Firebase xác minh điện thoại chưa được cấu hình trên thiết bị.',
        503,
      );
    }
  }

  @override
  Future<void> start(String phone) async {
    if (!RegExp(r'^0[35789][0-9]{8}$').hasMatch(phone)) {
      throw const ApiException('Nhập số di động Việt Nam gồm 10 chữ số.');
    }
    final generation = ++_generation;
    _web = null;
    _verificationId = null;
    _token = null;
    try {
      final auth = await _client();
      await auth.signOut();
      final e164 = '+84${phone.substring(1)}';
      if (kIsWeb) {
        final confirmation = await auth.signInWithPhoneNumber(e164);
        if (generation == _generation) _web = confirmation;
        return;
      }
      final sent = Completer<void>();
      await auth.verifyPhoneNumber(
        phoneNumber: e164,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          if (generation != _generation) return;
          try {
            final result = await auth.signInWithCredential(credential);
            final token = await result.user!.getIdToken(true);
            if (generation == _generation) _token = token;
            if (!sent.isCompleted) sent.complete();
          } catch (e) {
            if (!sent.isCompleted) sent.completeError(_error(e));
          }
        },
        verificationFailed: (error) {
          if (!sent.isCompleted) sent.completeError(_error(error));
        },
        codeSent: (id, _) {
          if (generation == _generation) _verificationId = id;
          if (!sent.isCompleted) sent.complete();
        },
        codeAutoRetrievalTimeout: (id) {
          if (generation == _generation) _verificationId ??= id;
          if (!sent.isCompleted) sent.complete();
        },
      );
      await sent.future.timeout(
        const Duration(seconds: 65),
        onTimeout: () => throw const ApiException(
          'Chưa nhận được phản hồi gửi mã. Hãy thử lại.',
        ),
      );
    } on FirebaseAuthException catch (e) {
      throw _error(e);
    }
  }

  @override
  Future<String> confirm(String code) async {
    if (_token != null) return _token!;
    final auth = await _client();
    try {
      final UserCredential result;
      if (kIsWeb) {
        if (_web == null) throw const ApiException('Hãy nhận mã OTP trước.');
        result = await _web!.confirm(code);
      } else {
        if (_verificationId == null) {
          throw const ApiException('Hãy nhận mã OTP trước.');
        }
        result = await auth.signInWithCredential(
          PhoneAuthProvider.credential(
            verificationId: _verificationId!,
            smsCode: code,
          ),
        );
      }
      final token = await result.user!.getIdToken(true);
      if (token == null) {
        throw const ApiException(
          'Không lấy được bằng chứng xác minh Firebase.',
        );
      }
      _token = token;
      await auth.signOut();
      return token;
    } on FirebaseAuthException catch (e) {
      throw _error(e);
    }
  }

  ApiException _error(Object error) {
    final code = error is FirebaseAuthException ? error.code : '';
    return ApiException(switch (code) {
      'invalid-verification-code' =>
        'Mã OTP không đúng. Hãy kiểm tra tin nhắn.',
      'session-expired' => 'Mã OTP đã hết hạn. Hãy nhận mã mới.',
      'too-many-requests' || 'quota-exceeded' =>
        'Firebase đang giới hạn gửi mã. Vui lòng thử lại sau.',
      'invalid-phone-number' => 'Số điện thoại không hợp lệ.',
      'operation-not-allowed' =>
        'Firebase chưa bật đăng nhập bằng số điện thoại.',
      _ => 'Chưa xác minh được số điện thoại với Firebase. Hãy thử lại.',
    });
  }

  @override
  Future<void> cancel() async {
    ++_generation;
    _web = null;
    _verificationId = null;
    _token = null;
    try {
      await _auth?.signOut();
    } on Object {
      /* Session data stays local to this challenge. */
    }
  }
}
