import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/data/terms.dart';

/// 회원가입 약관 동의: 전체 동의 + 항목별 동의 + 전문 보기
class TermsAgreement extends StatelessWidget {
  const TermsAgreement({
    super.key,
    required this.agreed,
    required this.onChanged,
    this.showError = false,
  });

  final Set<TermsItem> agreed;
  final ValueChanged<Set<TermsItem>> onChanged;

  /// 가입을 눌렀는데 필수 항목이 빠졌을 때 안내
  final bool showError;

  static bool requiredDone(Set<TermsItem> agreed) =>
      TermsItem.values.where((t) => t.required).every(agreed.contains);

  void _toggle(TermsItem t, bool on) {
    final next = {...agreed};
    on ? next.add(t) : next.remove(t);
    onChanged(next);
  }

  void _showBody(BuildContext context, TermsItem t) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cream,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          children: [
            Text(t.title, style: AppFonts.display(size: 20)),
            const SizedBox(height: 12),
            Text(
              t.body!,
              style: const TextStyle(
                fontSize: 14,
                height: 1.6,
                color: AppColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = agreed.length == TermsItem.values.length;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: showError ? AppColors.urgent : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            value: all,
            onChanged: (v) =>
                onChanged(v == true ? TermsItem.values.toSet() : <TermsItem>{}),
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: AppColors.orange,
            title: Text('약관 전체 동의', style: AppFonts.display(size: 16)),
            subtitle: const Text(
              '선택 항목(위치, 마케팅)을 포함해 모두 동의해요',
              style: TextStyle(fontSize: 12, color: AppColors.subText),
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          for (final t in TermsItem.values)
            Row(
              children: [
                Expanded(
                  child: CheckboxListTile(
                    dense: true,
                    value: agreed.contains(t),
                    onChanged: (v) => _toggle(t, v == true),
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: AppColors.orange,
                    title: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: t.required ? '[필수] ' : '[선택] ',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: t.required
                                  ? AppColors.orange
                                  : AppColors.subText,
                            ),
                          ),
                          TextSpan(text: t.title),
                        ],
                      ),
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ),
                if (t.body != null)
                  TextButton(
                    onPressed: () => _showBody(context, t),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.subText,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('보기'),
                  ),
              ],
            ),
          if (showError)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                '필수 약관에 동의해 주세요.',
                style: TextStyle(fontSize: 13, color: AppColors.urgent),
              ),
            ),
        ],
      ),
    );
  }
}
