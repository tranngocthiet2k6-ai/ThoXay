import 'dart:async';

import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/firebase_email_auth.dart';

bool validEmail(String value) =>
    value.trim().length <= 254 &&
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());

Future<bool> verifyEmail(
  BuildContext context,
  ApiService api,
  String email,
  String password,
) async {
  final verified =
      await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            EmailVerificationDialog(api: api, email: email, password: password),
      ) ??
      false;
  if (!verified) await api.cancelEmailVerification();
  return verified;
}

class EmailVerificationDialog extends StatefulWidget {
  const EmailVerificationDialog({
    super.key,
    required this.api,
    required this.email,
    required this.password,
  });
  final ApiService api;
  final String email, password;
  @override
  State<EmailVerificationDialog> createState() =>
      _EmailVerificationDialogState();
}

class _EmailVerificationDialogState extends State<EmailVerificationDialog> {
  bool _busy = true;
  EmailVerificationStatus? _status;
  bool get _sent => _status != null;
  bool get _alreadyVerified =>
      _status == EmailVerificationStatus.alreadyVerified;
  String? _error;
  int _cooldown = 0;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    unawaited(_send());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _countdown() {
    _timer?.cancel();
    _cooldown = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _cooldown--);
      if (_cooldown == 0) timer.cancel();
    });
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = _sent
          ? await widget.api.resendVerificationEmail()
          : await widget.api.startEmailVerification(
              widget.email,
              widget.password,
            );
      if (mounted) {
        setState(() {
          _status = status;
          if (status == EmailVerificationStatus.sent) {
            _countdown();
          } else {
            _timer?.cancel();
            _cooldown = 0;
          }
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.confirmEmailVerification();
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: Text(_alreadyVerified ? 'Email đã xác minh' : 'Xác minh email'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(widget.email),
            const SizedBox(height: 16),
            Text(
              _alreadyVerified
                  ? 'Email này đã được xác minh trước đó. Bấm Tiếp tục đăng ký để hoàn tất thông tin tài khoản.'
                  : _sent
                  ? 'Mở thư từ Thợ Xây / Firebase và bấm liên kết xác minh. Sau đó quay lại đây để hoàn tất đăng ký.'
                  : (_busy
                        ? 'Đang kiểm tra email…'
                        : 'Chưa gửi được email xác minh.'),
            ),
            if (_sent && !_alreadyVerified) ...[
              const SizedBox(height: 12),
              const Text(
                'Không cần nhập mã OTP. Nếu chưa thấy thư, kiểm tra mục Spam / Thư rác.',
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            if (!_alreadyVerified)
              TextButton(
                onPressed: _busy || _cooldown > 0 ? null : _send,
                child: Text(
                  _cooldown > 0 ? 'Gửi lại sau ${_cooldown}s' : 'Gửi lại email',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: _busy || !_sent ? null : _confirm,
          child: Text(
            _busy
                ? 'Đang xử lý…'
                : _alreadyVerified
                ? 'Tiếp tục đăng ký'
                : 'Tôi đã xác minh',
          ),
        ),
      ],
    ),
  );
}

Future<void> showEmailPasswordRecovery(BuildContext context, ApiService api) =>
    showDialog<void>(
      context: context,
      builder: (_) => EmailPasswordRecovery(api: api),
    );

class EmailPasswordRecovery extends StatefulWidget {
  const EmailPasswordRecovery({super.key, required this.api});
  final ApiService api;
  @override
  State<EmailPasswordRecovery> createState() => _EmailPasswordRecoveryState();
}

class _EmailPasswordRecoveryState extends State<EmailPasswordRecovery> {
  final _email = TextEditingController(), _form = GlobalKey<FormState>();
  bool _busy = false, _sent = false;
  String? _error;
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.sendPasswordResetEmail(_email.text.trim().toLowerCase());
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: const Text('Khôi phục mật khẩu'),
      content: SingleChildScrollView(
        child: _sent
            ? const Text(
                'Nếu email có tài khoản, bạn sẽ nhận được liên kết đặt mật khẩu mới. Hãy kiểm tra cả mục Spam / Thư rác, sau đó quay lại đăng nhập.',
              )
            : Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: _email,
                      enabled: !_busy,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      maxLength: 254,
                      decoration: const InputDecoration(
                        labelText: 'Email đăng ký',
                      ),
                      validator: (v) =>
                          validEmail(v ?? '') ? null : 'Nhập email hợp lệ',
                    ),
                    if (_error != null)
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(_sent ? 'Đóng' : 'Hủy'),
        ),
        if (!_sent)
          FilledButton(
            onPressed: _busy ? null : _send,
            child: Text(_busy ? 'Đang gửi…' : 'Gửi liên kết'),
          ),
      ],
    ),
  );
}
