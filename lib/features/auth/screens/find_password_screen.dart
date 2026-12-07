import 'dart:async';

import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/services/auth_service.dart';
import 'package:mp_agency/features/auth/widgets/role_selector.dart';

/// 비밀번호 찾기: 가입한 이메일로 재설정 링크 보내기
///
/// 메일 속 링크를 누르면 Firebase 화면에서 새 비밀번호를 정하고,
/// 다시 앱에서 새 비밀번호로 로그인하면 됨.
class FindPasswordScreen extends StatefulWidget {
  const FindPasswordScreen({super.key, this.initialEmail = ''});

  /// 로그인 화면에 적어 둔 이메일
  final String initialEmail;

  @override
  State<FindPasswordScreen> createState() => _FindPasswordScreenState();
}

class _FindPasswordScreenState extends State<FindPasswordScreen> {
  /// 다시 보내기까지 기다리는 시간
  static const _cooldown = 60;

  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  bool _sending = false;

  /// 메일을 보낸 주소 (보내기 전이면 null)
  String? _sentTo;
  int _wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    setState(() => _sending = true);
    try {
      await AuthService.instance.sendPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _sentTo = email;
        _wait = _cooldown;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        setState(() => _wait--);
        if (_wait <= 0) t.cancel();
      });
    } catch (e) {
      if (mounted) showSnack(context, authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('비밀번호 찾기')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _sentTo == null ? _form() : _sent(_sentTo!),
            ),
          ),
        ),
      ),
    );
  }

  /// ① 이메일 입력
  Widget _form() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('🔑', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 8),
          Text('비밀번호를 잊으셨나요?', style: AppFonts.display(size: 26, height: 1.3)),
          const SizedBox(height: 6),
          const Text(
            '가입할 때 쓴 이메일을 적어 주세요.\n새 비밀번호를 만들 수 있는 링크를 보내 드려요.',
            style: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: AppColors.subText,
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _email,
            autofocus: widget.initialEmail.isEmpty,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.send,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) => _sending ? null : _send(),
            decoration: const InputDecoration(
              labelText: '가입한 이메일',
              prefixIcon: Icon(Icons.mail_outline),
            ),
            validator: (v) => emailRegex.hasMatch(v?.trim() ?? '')
                ? null
                : '올바른 이메일을 입력해 주세요',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _sending ? null : _send,
            child: Text(_sending ? '보내는 중…' : '재설정 링크 받기'),
          ),
          const SizedBox(height: 20),
          const _Hint(
            icon: Icons.info_outline_rounded,
            text: '구글·애플로 가입했다면 다먹음 비밀번호가 없어요. 로그인 화면에서 같은 간편 로그인 버튼을 눌러 주세요.',
          ),
        ],
      ),
    );
  }

  /// ② 메일 보냄
  Widget _sent(String email) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: const BoxDecoration(
              color: AppColors.lightGreen,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.mark_email_read_outlined,
              size: 44,
              color: AppColors.deepGreen,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '메일을 확인해 주세요',
          textAlign: TextAlign.center,
          style: AppFonts.display(size: 26),
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: email,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                ),
              ),
              const TextSpan(text: '\n가입된 이메일이라면 비밀번호 재설정 링크가 도착해요.'),
            ],
          ),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            height: 1.5,
            color: AppColors.subText,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.paleGreen,
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Step(n: 1, text: '메일의 링크를 눌러요. (1시간 안에)'),
              _Step(n: 2, text: '새 비밀번호를 정해요.'),
              _Step(n: 3, text: '다먹음으로 돌아와 새 비밀번호로 로그인해요.'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const _Hint(
          icon: Icons.mail_lock_outlined,
          text: '메일이 안 보이면 스팸함·프로모션함도 확인해 주세요.',
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('로그인하러 가기'),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _wait > 0 || _sending ? null : _send,
          child: Text(_wait > 0 ? '메일 다시 보내기 ($_wait초 뒤)' : '메일 다시 보내기'),
        ),
        TextButton(
          onPressed: () => setState(() => _sentTo = null),
          style: TextButton.styleFrom(foregroundColor: AppColors.subText),
          child: const Text('다른 이메일로 받기'),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text});

  final int n;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.deepGreen,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$n',
              style: AppFonts.display(size: 12, color: Colors.white),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.subText),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              height: 1.5,
              color: AppColors.subText,
            ),
          ),
        ),
      ],
    );
  }
}
