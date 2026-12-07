import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/screens/find_password_screen.dart';
import 'package:mp_agency/features/auth/services/auth_service.dart';

/// 새 비밀번호 규칙 (회원가입과 같음: 6자 이상)
String? validateNewPassword(String? v, {String? current}) {
  final t = v ?? '';
  if (t.length < 6) return '비밀번호는 6자 이상이어야 해요';
  if (t.length > 64) return '비밀번호는 64자 이하여야 해요';
  if (current != null && t == current) return '지금 쓰는 비밀번호와 달라야 해요';
  return null;
}

/// 비밀번호 변경: 현재 비밀번호 확인 → 새 비밀번호 두 번 입력
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.email = ''});

  /// 비밀번호를 잊었을 때 찾기 화면에 넘길 이메일
  final String email;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _hide = true;
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await AuthService.instance.changePassword(
        current: _current.text,
        next: _next.text,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('비밀번호를 바꿨어요. 다음 로그인부터 새 비밀번호를 써 주세요.')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(authErrorMessage(e))));
    }
  }

  InputDecoration _deco(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    suffixIcon: IconButton(
      tooltip: _hide ? '비밀번호 보기' : '비밀번호 숨기기',
      icon: Icon(
        _hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
      onPressed: () => setState(() => _hide = !_hide),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('비밀번호 변경')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text('새 비밀번호로 바꿔요', style: AppFonts.display(size: 22)),
            const SizedBox(height: 4),
            const Text(
              '본인 확인을 위해 지금 쓰는 비밀번호를 먼저 입력해 주세요.',
              style: TextStyle(fontSize: 13, color: AppColors.subText),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _current,
              obscureText: _hide,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.next,
              decoration: _deco('현재 비밀번호', Icons.lock_outline),
              validator: (v) =>
                  (v == null || v.isEmpty) ? '현재 비밀번호를 입력해 주세요' : null,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        FindPasswordScreen(initialEmail: widget.email),
                  ),
                ),
                style: TextButton.styleFrom(foregroundColor: AppColors.subText),
                child: const Text('현재 비밀번호가 기억나지 않아요'),
              ),
            ),
            const SizedBox(height: 4),
            TextFormField(
              controller: _next,
              obscureText: _hide,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              decoration: _deco('새 비밀번호 (6자 이상)', Icons.key_outlined),
              validator: (v) => validateNewPassword(v, current: _current.text),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _confirm,
              obscureText: _hide,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _saving ? null : _save(),
              decoration: _deco('새 비밀번호 확인', Icons.key_outlined),
              validator: (v) => v != _next.text ? '새 비밀번호가 서로 달라요' : null,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? '바꾸는 중…' : '비밀번호 바꾸기'),
            ),
          ],
        ),
      ),
    );
  }
}
