import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';

Future<bool> verifyPhoneNumber(
  BuildContext context,
  ApiService api,
  String phone,
  String purpose,
) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          PhoneVerificationDialog(api: api, phone: phone, purpose: purpose),
    ) ??
    false;

class PhoneVerificationDialog extends StatefulWidget {
  const PhoneVerificationDialog({
    super.key,
    required this.api,
    required this.phone,
    required this.purpose,
  });
  final ApiService api;
  final String phone, purpose;
  @override
  State<PhoneVerificationDialog> createState() =>
      _PhoneVerificationDialogState();
}

class _PhoneVerificationDialogState extends State<PhoneVerificationDialog> {
  final _code = TextEditingController();
  String? _id, _error;
  bool _busy = false;
  int _remaining = 0;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _send();
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(widget.api.cancelPhoneVerification());
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy || _remaining > 0) return;
    setState(() {
      _busy = true;
      _error = null;
      _id = null;
      _code.clear();
    });
    try {
      final challenge = await widget.api.startPhoneVerification(
        widget.phone,
        widget.purpose,
      );
      if (!mounted) return;
      if (challenge['automaticallyVerified'] == true) {
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        _id = challenge['verificationId'] as String;
        _remaining = (challenge['resendAfterSeconds'] as num?)?.toInt() ?? 60;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _remaining <= 1) {
          timer.cancel();
          if (mounted) setState(() => _remaining = 0);
        } else {
          setState(() => _remaining--);
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    if (_busy || _id == null) return;
    if (!RegExp(r'^[0-9]{4,10}$').hasMatch(_code.text.trim())) {
      setState(() => _error = 'Nhập mã OTP gồm 4–10 chữ số');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.checkPhoneVerification(
        _id!,
        _code.text.trim(),
        widget.phone,
        widget.purpose,
      );
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Xác minh số điện thoại'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Số điện thoại: ${widget.phone}'),
          const Text(
            'Firebase (Google) xử lý số điện thoại để gửi mã và chống spam.',
          ),
          const SizedBox(height: 12),
          Text(
            _id != null
                ? 'Nhập mã SMS được gửi tới số này. Mã có hiệu lực tối đa 10 phút.'
                : _error != null
                ? 'Chưa gửi được mã OTP.'
                : 'Đang yêu cầu mã xác minh qua SMS.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            enabled: !_busy && _id != null,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 10,
            decoration: const InputDecoration(labelText: 'Mã OTP'),
            onSubmitted: (_) => _verify(),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          TextButton(
            onPressed: _busy || _remaining > 0 ? null : _send,
            child: Text(
              _remaining > 0 ? 'Gửi lại sau $_remaining giây' : 'Gửi lại mã',
            ),
          ),
          const Text('Không chia sẻ mã OTP cho người khác.'),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context, false),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: _busy || _id == null ? null : _verify,
        child: const Text('Xác minh'),
      ),
    ],
  );
}

Future<void> showPasswordRecovery(BuildContext context, ApiService api) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PasswordRecoveryDialog(api: api),
    );

class PasswordRecoveryDialog extends StatefulWidget {
  const PasswordRecoveryDialog({super.key, required this.api});
  final ApiService api;
  @override
  State<PasswordRecoveryDialog> createState() => _PasswordRecoveryDialogState();
}

class _PasswordRecoveryDialogState extends State<PasswordRecoveryDialog> {
  final _phone = TextEditingController(),
      _password = TextEditingController(),
      _confirmation = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final verified = await verifyPhoneNumber(
        context,
        widget.api,
        _phone.text.trim(),
        'RESET_PASSWORD',
      );
      if (!verified) return;
      await widget.api.resetPassword(_phone.text.trim(), _password.text);
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã đặt mật khẩu mới. Hãy đăng nhập lại.'),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Khôi phục mật khẩu'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại'),
              validator: (v) =>
                  RegExp(r'^0[35789][0-9]{8}$').hasMatch(v?.trim() ?? '')
                  ? null
                  : 'Nhập số di động Việt Nam gồm 10 chữ số',
            ),
            TextFormField(
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: const InputDecoration(labelText: 'Mật khẩu mới'),
              validator: (v) =>
                  (v?.length ?? 0) >= 8 &&
                      RegExp(r'[0-9]').hasMatch(v!) &&
                      RegExp(r'[a-zA-ZÀ-ỹ]').hasMatch(v)
                  ? null
                  : 'Mật khẩu ít nhất 8 ký tự, có chữ và số',
            ),
            TextFormField(
              controller: _confirmation,
              enabled: !_busy,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nhập lại mật khẩu mới',
              ),
              validator: (v) =>
                  v == _password.text ? null : 'Mật khẩu không khớp',
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Quay lại'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'Đang xử lý…' : 'Nhận OTP & đặt lại mật khẩu'),
      ),
    ],
  );
}
