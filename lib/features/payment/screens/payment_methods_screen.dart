import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/payment/models/payment_card.dart';
import 'package:mp_agency/features/payment/services/payment_service.dart';

/// 결제수단 관리: 등록한 카드 목록 · 카드 등록 · 삭제
class PaymentMethodsScreen extends StatelessWidget {
  const PaymentMethodsScreen({super.key});

  Future<void> _remove(BuildContext context, PaymentCard card) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.cream,
        title: Text('카드를 삭제할까요?', style: AppFonts.display(size: 20)),
        content: Text('${card.label} 카드를 결제수단에서 뺄게요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('그냥 둘게요'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await PaymentService.instance.remove(card.id);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('카드를 삭제하지 못했어요. 잠시 후 다시 시도해 주세요.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('결제수단 관리')),
      body: ValueListenableBuilder<AppUser?>(
        valueListenable: PaymentService.instance.user,
        builder: (context, _, _) {
          final cards = PaymentService.instance.cards;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text('예약할 때 결제 방법을 골라요', style: AppFonts.display(size: 20)),
              const SizedBox(height: 6),
              const Text(
                '· 매장에서 결제: 음식을 받을 때 매장에서 카드·현금으로 내요.\n'
                '· 카드로 미리 결제: 여기 등록한 카드로 예약할 때 바로 결제해요.',
                style: TextStyle(fontSize: 13, height: 1.6),
              ),
              const SizedBox(height: 18),
              Text('등록한 카드 ${cards.length}', style: AppFonts.display(size: 16)),
              const SizedBox(height: 8),
              if (cards.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.paleGreen,
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: const Text(
                    '아직 등록한 카드가 없어요. 카드를 등록하면 예약할 때 미리 결제할 수 있어요.',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                )
              else
                for (final c in cards)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.credit_card_rounded,
                        color: AppColors.orange,
                      ),
                      title: Text(
                        c.label,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: c.nickname == null ? null : Text(c.nickname!),
                      trailing: IconButton(
                        tooltip: '카드 삭제',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.subText,
                        ),
                        onPressed: () => _remove(context, c),
                      ),
                    ),
                  ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: cards.length >= PaymentService.maxCards
                    ? null
                    : () => showAddCardSheet(context),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  cards.length >= PaymentService.maxCards
                      ? '카드는 ${PaymentService.maxCards}개까지 등록할 수 있어요'
                      : '카드 등록하기',
                ),
              ),
              const SizedBox(height: 16),
              const DemoPaymentNotice(),
            ],
          );
        },
      ),
    );
  }
}

/// 시연용 결제 안내
class DemoPaymentNotice extends StatelessWidget {
  const DemoPaymentNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, size: 14, color: AppColors.subText),
        SizedBox(width: 4),
        Expanded(
          child: Text(
            '지금은 시연용 결제예요. 실제로 돈이 나가지 않고, 카드 번호 전체·유효기간·CVC는 받지 않아요. '
            '실제 출시 때는 PG사(토스페이먼츠 등) 결제창에서 카드를 등록해요.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.subText,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// 카드 등록 창. 등록한 카드를 돌려줌 (닫으면 null).
Future<PaymentCard?> showAddCardSheet(BuildContext context) {
  return showModalBottomSheet<PaymentCard>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _AddCardSheet(),
  );
}

class _AddCardSheet extends StatefulWidget {
  const _AddCardSheet();

  @override
  State<_AddCardSheet> createState() => _AddCardSheetState();
}

class _AddCardSheetState extends State<_AddCardSheet> {
  final _form = GlobalKey<FormState>();
  final _last4 = TextEditingController();
  final _nickname = TextEditingController();
  String _company = PaymentCard.companies.first;
  bool _saving = false;

  @override
  void dispose() {
    _last4.dispose();
    _nickname.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final card = await PaymentService.instance.add(
        company: _company,
        last4: _last4.text,
        nickname: _nickname.text,
      );
      if (mounted) Navigator.pop(context, card);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is StateError ? e.message : '카드를 등록하지 못했어요. 잠시 후 다시 시도해 주세요.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('카드 등록', style: AppFonts.display(size: 20)),
                const SizedBox(height: 14),
                const Text(
                  '카드사',
                  style: TextStyle(fontSize: 13, color: AppColors.subText),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in PaymentCard.companies)
                      ChoiceChip(
                        label: Text(c),
                        selected: _company == c,
                        onSelected: (_) => setState(() => _company = c),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _last4,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: '카드 번호 끝 4자리',
                    hintText: '1234',
                    counterText: '',
                  ),
                  validator: PaymentCard.validateLast4,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nickname,
                  maxLength: 12,
                  decoration: const InputDecoration(
                    labelText: '카드 별칭 (선택)',
                    hintText: '예: 생활비 카드',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                const DemoPaymentNotice(),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? '등록하는 중…' : '카드 등록'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
