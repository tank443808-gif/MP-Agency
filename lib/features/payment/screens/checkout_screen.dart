import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/core/utils/formatters.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/payment/models/payment_card.dart';
import 'package:mp_agency/features/payment/screens/payment_methods_screen.dart';
import 'package:mp_agency/features/payment/services/payment_service.dart';
import 'package:mp_agency/features/product/models/product.dart';
import 'package:mp_agency/features/product/services/product_service.dart'
    show StockException;
import 'package:mp_agency/features/product/widgets/product_card.dart';
import 'package:mp_agency/features/reservation/models/reservation.dart';
import 'package:mp_agency/features/reservation/screens/reservation_complete_screen.dart';
import 'package:mp_agency/features/reservation/services/reservation_service.dart';

/// 결제수단 하나 (매장에서 결제, 또는 등록한 카드 1장)
class _Option {
  const _Option.onSite() : card = null;
  const _Option.card(PaymentCard this.card);

  final PaymentCard? card;

  bool get isCard => card != null;
  PaymentMethod get method =>
      isCard ? PaymentMethod.card : PaymentMethod.onSite;

  bool same(_Option? o) => o != null && o.card?.id == card?.id;
}

/// 주문·결제 화면: 주문 확인 → 결제수단 선택 → 동의 → 결제 진행 → 예약 완료
///
/// 카드 결제는 시연용이라 실제로 돈이 나가지 않음 (PG 연동 전).
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    required this.userId,
    required this.product,
    required this.quantity,
    this.warning,
  });

  final String userId;
  final Product product;
  final int quantity;

  /// 노쇼 경고처럼 결제 전에 알려 줄 말
  final String? warning;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  /// 등록한 카드가 있으면 첫 카드를 먼저 골라 둠
  late _Option? _selected = PaymentService.instance.cards.isEmpty
      ? null
      : _Option.card(PaymentService.instance.cards.first);
  bool _agreed = false;
  bool _paying = false;

  Product get _p => widget.product;
  int get _total => _p.discountPrice * widget.quantity;
  int get _original => _p.originalPrice * widget.quantity;

  Future<void> _addCard() async {
    final card = await showAddCardSheet(context);
    if (card == null || !mounted) return;
    setState(() => _selected = _Option.card(card));
  }

  /// 결제 진행 → 예약 → 예약 완료 화면
  Future<void> _pay() async {
    final option = _selected;
    if (option == null || !_agreed || _paying) return;
    setState(() => _paying = true);

    final steps = option.isCard
        ? ['카드사에 연결하는 중', '결제 승인 요청', '예약 확정']
        : ['남은 수량 확인', '예약 확정'];
    final progress = ValueNotifier<int>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: _ProgressDialog(
          title: option.isCard ? '${formatWon(_total)} 결제 중' : '예약하는 중',
          steps: steps,
          progress: progress,
        ),
      ),
    );

    Future<void> next(int ms) async {
      await Future<void>.delayed(Duration(milliseconds: ms));
      progress.value++;
    }

    try {
      if (option.isCard) {
        await next(600); // 카드사 연결 (시연)
        await next(700); // 결제 승인 (시연)
      } else {
        await next(400);
      }
      // 예약 확정: 재고 차감 + 예약 저장 (카드는 결제 완료 상태로)
      final reservation = await ReservationService.instance.reserve(
        userId: widget.userId,
        product: _p,
        quantity: widget.quantity,
        paymentMethod: option.method,
        cardLabel: option.card?.label,
      );
      progress.value = steps.length;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      Navigator.of(context).pop(); // 진행 창 닫기
      // 결제 화면을 예약 완료 화면으로 교체
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ReservationCompleteScreen(reservation: reservation),
        ),
      );
    } on StockException catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      setState(() => _paying = false);
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: AppColors.cream,
          title: Text(
            option.isCard ? '결제를 완료하지 못했어요' : '예약하지 못했어요',
            style: AppFonts.display(size: 20),
          ),
          content: Text(
            option.isCard ? '${e.message}\n\n결제는 취소되어 돈이 나가지 않았어요.' : e.message,
            style: const TextStyle(height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('확인'),
            ),
          ],
        ),
      );
    } finally {
      progress.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final option = _selected;
    final ready = option != null && _agreed && !_paying;

    return Scaffold(
      appBar: AppBar(title: const Text('주문·결제')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(
            '이거 버리기 아까운데…\n다먹음?',
            style: AppFonts.display(size: 24, height: 1.3),
          ),
          const SizedBox(height: 14),
          _OrderCard(product: _p, quantity: widget.quantity, total: _total),
          if (widget.warning != null) ...[
            const SizedBox(height: 10),
            _WarningBox(text: widget.warning!),
          ],
          const SizedBox(height: 22),
          Text('결제수단', style: AppFonts.display(size: 18)),
          const SizedBox(height: 8),
          ValueListenableBuilder<AppUser?>(
            valueListenable: PaymentService.instance.user,
            builder: (context, _, _) => Column(
              children: [
                for (final c in PaymentService.instance.cards)
                  _OptionTile(
                    selected: _Option.card(c).same(option),
                    icon: Icons.credit_card_rounded,
                    title: c.label,
                    subtitle: [
                      if (c.nickname != null) c.nickname!,
                      '지금 바로 결제',
                    ].join(' · '),
                    onTap: () => setState(() => _selected = _Option.card(c)),
                  ),
                _AddCardTile(
                  hasCards: PaymentService.instance.cards.isNotEmpty,
                  onTap: _addCard,
                ),
                _OptionTile(
                  selected: const _Option.onSite().same(option),
                  icon: Icons.storefront_rounded,
                  title: PaymentMethod.onSite.label,
                  subtitle: '받을 때 매장에서 카드·현금으로 내요',
                  onTap: () =>
                      setState(() => _selected = const _Option.onSite()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text('결제 금액', style: AppFonts.display(size: 18)),
          const SizedBox(height: 8),
          _AmountCard(original: _original, total: _total, option: option),
          const SizedBox(height: 18),
          _PolicyBox(option: option),
          const SizedBox(height: 6),
          CheckboxListTile(
            value: _agreed,
            onChanged: (v) => setState(() => _agreed = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '[필수] 주문 내용을 확인했고, 결제·취소·노쇼 규정에 동의해요',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 4),
          const DemoPaymentNotice(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!ready && !_paying)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    option == null ? '결제수단을 골라 주세요' : '필수 동의에 체크해 주세요',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.urgent,
                    ),
                  ),
                ),
              FilledButton(
                onPressed: ready ? _pay : null,
                child: Text(
                  option?.isCard ?? false
                      ? '${formatWon(_total)} 결제하고 예약하기'
                      : '예약하기 (매장에서 ${formatWon(_total)} 결제)',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 주문 상품
class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.product,
    required this.quantity,
    required this.total,
  });

  final Product product;
  final int quantity;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          ProductThumbnail(product: p, size: 56),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.storeName,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.subText,
                  ),
                ),
                Text(
                  '${p.name} · $quantity개',
                  style: AppFonts.display(size: 16),
                ),
                Text(
                  '${formatTimeRange(p.pickupStartAt, p.pickupDeadline)} 픽업',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.urgent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Text(formatWon(total), style: AppFonts.display(size: 18)),
        ],
      ),
    );
  }
}

class _WarningBox extends StatelessWidget {
  const _WarningBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.peach,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 18,
            color: AppColors.urgent,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w700,
                color: AppColors.urgent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 결제수단 한 줄 (라디오처럼 하나만 고름)
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.iconBg : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            color: selected ? AppColors.orange : AppColors.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? AppColors.orange : AppColors.subText,
                ),
                const SizedBox(width: 10),
                Icon(icon, color: AppColors.text),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.subText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddCardTile extends StatelessWidget {
  const _AddCardTile({required this.hasCards, required this.onTap});

  final bool hasCards;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: OutlinedButton.icon(
        onPressed:
            hasCards &&
                PaymentService.instance.cards.length >= PaymentService.maxCards
            ? null
            : onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: AppColors.orange,
          side: const BorderSide(color: AppColors.orange),
        ),
        icon: const Icon(Icons.add_card_rounded),
        label: Text(hasCards ? '다른 카드 등록하기' : '카드 등록하고 미리 결제하기'),
      ),
    );
  }
}

/// 정가 · 할인 · 결제 금액
class _AmountCard extends StatelessWidget {
  const _AmountCard({
    required this.original,
    required this.total,
    required this.option,
  });

  final int original;
  final int total;
  final _Option? option;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value, {Color? color, bool bold = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: bold ? 15 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                  color: bold ? AppColors.text : AppColors.subText,
                ),
              ),
              const Spacer(),
              Text(
                value,
                style: bold
                    ? AppFonts.display(size: 22)
                    : TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: color ?? AppColors.text,
                      ),
              ),
            ],
          ),
        );

    final o = option;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          row('정가', formatWon(original)),
          row(
            '다먹음 할인',
            '-${formatWon(original - total)}',
            color: AppColors.urgent,
          ),
          const Divider(height: 16),
          row(
            o?.isCard ?? false ? '지금 결제할 금액' : '매장에서 낼 금액',
            formatWon(total),
            bold: true,
          ),
          if (o != null)
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                o.isCard ? '${o.card!.label}로 결제' : '받을 때 매장에서 결제',
                style: const TextStyle(fontSize: 12, color: AppColors.subText),
              ),
            ),
        ],
      ),
    );
  }
}

/// 결제수단별 취소·환불·노쇼 규정
class _PolicyBox extends StatelessWidget {
  const _PolicyBox({required this.option});

  final _Option? option;

  @override
  Widget build(BuildContext context) {
    final card = option?.isCard ?? false;
    final lines = card
        ? ['상품 하자·매장 사정으로 취소되면 전액 환불돼요.', '단순 변심으로 취소하거나 픽업 시간을 놓치면 환불되지 않아요.']
        : [
            '받을 때 매장에서 결제하고, 미리 취소하면 낼 돈이 없어요.',
            '최근 30일 동안 픽업을 3번 놓치면 7일 동안 예약할 수 없어요.',
          ];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.paleGreen,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '취소·환불 안내',
            style: AppFonts.display(size: 14, color: AppColors.deepGreen),
          ),
          const SizedBox(height: 4),
          for (final l in lines)
            Text('· $l', style: const TextStyle(fontSize: 12, height: 1.5)),
        ],
      ),
    );
  }
}

/// 결제 진행 창: 단계별로 체크 표시
class _ProgressDialog extends StatelessWidget {
  const _ProgressDialog({
    required this.title,
    required this.steps,
    required this.progress,
  });

  final String title;
  final List<String> steps;
  final ValueNotifier<int> progress;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.cream,
      content: ValueListenableBuilder<int>(
        valueListenable: progress,
        builder: (context, done, _) {
          final finished = done >= steps.length;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (finished)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.deepGreen,
                      size: 28,
                    )
                  else
                    const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      finished ? '완료됐어요!' : title,
                      style: AppFonts.display(size: 18),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        i < done
                            ? Icons.check_circle_rounded
                            : i == done
                            ? Icons.more_horiz_rounded
                            : Icons.circle_outlined,
                        size: 20,
                        color: i < done
                            ? AppColors.deepGreen
                            : AppColors.subText,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        steps[i],
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: i == done
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: i <= done ? AppColors.text : AppColors.subText,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
