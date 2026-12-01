import 'package:flutter/material.dart';

import '../models/worker_profile.dart';
import '../services/api_service.dart';
import '../widgets/design_motion.dart';
import '../widgets/empty_state.dart';
import '../widgets/user_avatar.dart';
import 'worker_profile_screen.dart';

class WorkerLookupScreen extends StatefulWidget {
  const WorkerLookupScreen({super.key, required this.api});
  final ApiService api;
  @override
  State<WorkerLookupScreen> createState() => _WorkerLookupScreenState();
}

class _WorkerLookupScreenState extends State<WorkerLookupScreen> {
  final _form = GlobalKey<FormState>(), _phone = TextEditingController();
  List<WorkerProfile> _results = [];
  bool _busy = false, _searched = false;
  String? _error;
  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _results = [];
      _searched = false;
    });
    try {
      final results = await widget.api.findWorkerByPhone(_phone.text.trim());
      if (mounted) {
        setState(() {
          _results = results;
          _searched = true;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tìm thợ bằng SĐT')),
    body: ContentFrame(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Kết nối lại với người thợ bạn biết',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'Nhập đầy đủ số điện thoại người thợ đã đăng ký. Bạn có thể xem hồ sơ và lưu vào đội thợ của mình.',
          ),
          const SizedBox(height: 24),
          Form(
            key: _form,
            child: TextFormField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              maxLength: 15,
              decoration: const InputDecoration(
                labelText: 'Số điện thoại của thợ',
                prefixIcon: Icon(Icons.phone_outlined),
              ),
              validator: (v) =>
                  RegExp(r'^0[0-9]{9,14}$').hasMatch(v?.trim() ?? '')
                  ? null
                  : 'Nhập đầy đủ số điện thoại hợp lệ',
              onFieldSubmitted: (_) => _search(),
            ),
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _search,
            icon: const Icon(Icons.person_search_outlined),
            label: Text(_busy ? 'Đang tìm…' : 'Tìm thợ'),
          ),
          const SizedBox(height: 24),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (_searched && _results.isEmpty)
            const EmptyState(
              title: 'Không tìm thấy thợ',
              message: 'Kiểm tra lại số điện thoại. Tài khoản cần có vai trò thợ và đang hoạt động.',
            ),
          for (final worker in _results)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: UserAvatar(
                  api: widget.api,
                  name: worker.fullName,
                  path: worker.avatarUrl,
                  size: 48,
                ),
                title: Text(worker.fullName),
                subtitle: Text(
                  '${worker.rating.toStringAsFixed(1)} sao · ${worker.experienceYears} năm kinh nghiệm\n${worker.skills.join(' · ')}',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => WorkerProfileScreen(
                      api: widget.api,
                      workerId: worker.id,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
