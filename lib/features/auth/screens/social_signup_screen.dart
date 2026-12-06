import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/core/utils/korean.dart';
import 'package:mp_agency/features/auth/data/business_number.dart';
import 'package:mp_agency/features/auth/data/terms.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/auth/services/auth_service.dart';
import 'package:mp_agency/features/auth/widgets/role_selector.dart';
import 'package:mp_agency/features/auth/widgets/terms_agreement.dart';

/// 간편 로그인(Google·Apple)으로 처음 온 사람의 추가 정보 입력
/// (회원 유형 · 닉네임 · 약관, 사업자는 매장명 · 사업자등록번호)
///
/// 가입을 마치면 저장된 [AppUser]를 돌려주며 닫힘. 뒤로 가면 null.
class SocialSignupScreen extends StatefulWidget {
  const SocialSignupScreen({
    super.key,
    required this.signIn,
    this.initialRole = UserRole.customer,
  });

  final SocialSignIn signIn;
  final UserRole initialRole;

  @override
  State<SocialSignupScreen> createState() => _SocialSignupScreenState();
}

class _SocialSignupScreenState extends State<SocialSignupScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _nicknameCtrl = TextEditingController(
    text: (widget.signIn.displayName ?? '').trim(),
  );
  final _storeCtrl = TextEditingController();
  final _bizCtrl = TextEditingController();
  late UserRole _role = widget.initialRole;
  Set<TermsItem> _agreed = {};
  bool _termsError = false;
  bool _saving = false;

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _storeCtrl.dispose();
    _bizCtrl.dispose();
    super.dispose();
  }

  String? _required(String? v, String label) =>
      (v == null || v.trim().isEmpty) ? '${withObject(label)} 입력해 주세요' : null;

  Future<void> _submit() async {
    final formOk = _formKey.currentState!.validate();
    final termsOk = TermsAgreement.requiredDone(_agreed);
    setState(() => _termsError = !termsOk);
    if (!formOk || !termsOk) return;
    setState(() => _saving = true);
    try {
      final user = await AuthService.instance.completeSocialSignup(
        provider: widget.signIn.provider,
        nickname: _nicknameCtrl.text.trim(),
        role: _role,
        storeName: _storeCtrl.text.trim(),
        businessNumber: BusinessNumber.format(_bizCtrl.text),
        agreements: {
          'version': termsVersion,
          for (final t in TermsItem.values) t.name: _agreed.contains(t),
        },
      );
      if (mounted) Navigator.of(context).pop(user);
    } catch (e) {
      if (mounted) showSnack(context, authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSeller = _role == UserRole.seller;
    final provider = widget.signIn.provider.label;
    return Scaffold(
      appBar: AppBar(title: const Text('가입 마무리')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '$provider 계정으로 시작해요',
                      style: AppFonts.display(size: 22),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.signIn.email.isEmpty
                          ? '몇 가지만 더 알려 주세요.'
                          : '${widget.signIn.email} · 몇 가지만 더 알려 주세요.',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.subText,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      '어떤 회원으로 가입할까요?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    RoleSelector(
                      value: _role,
                      onChanged: (r) => setState(() => _role = r),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _nicknameCtrl,
                      maxLength: 20,
                      decoration: InputDecoration(
                        labelText: isSeller ? '대표자 이름' : '닉네임',
                        prefixIcon: const Icon(Icons.person_outline),
                        counterText: '',
                      ),
                      validator: (v) =>
                          _required(v, isSeller ? '대표자 이름' : '닉네임'),
                    ),
                    if (isSeller) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _storeCtrl,
                        maxLength: 50,
                        decoration: const InputDecoration(
                          labelText: '매장명',
                          hintText: '예) OO베이커리',
                          prefixIcon: Icon(Icons.storefront_outlined),
                          counterText: '',
                        ),
                        validator: (v) => _required(v, '매장명'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _bizCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: '사업자등록번호',
                          hintText: '000-00-00000',
                          prefixIcon: Icon(Icons.badge_outlined),
                          helperText: '사업자등록증에 있는 10자리 번호예요',
                        ),
                        onChanged: (v) {
                          final f = BusinessNumber.format(v);
                          if (f != v) {
                            _bizCtrl.value = TextEditingValue(
                              text: f,
                              selection: TextSelection.collapsed(
                                offset: f.length,
                              ),
                            );
                          }
                        },
                        validator: BusinessNumber.validate,
                      ),
                    ],
                    const SizedBox(height: 20),
                    TermsAgreement(
                      agreed: _agreed,
                      showError: _termsError,
                      onChanged: (v) => setState(() {
                        _agreed = v;
                        if (TermsAgreement.requiredDone(v)) _termsError = false;
                      }),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: _saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text('${_role.label}로 가입 완료'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
