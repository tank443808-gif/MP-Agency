import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/mypage/services/profile_service.dart';
import 'package:mp_agency/features/reservation/models/reservation.dart';
import 'package:mp_agency/features/review/models/review.dart';
import 'package:mp_agency/features/review/services/review_service.dart';
import 'package:mp_agency/features/review/widgets/star_rating.dart';

/// 후기 쓰기·고치기 창. 저장하면 true.
Future<bool> showReviewSheet(
  BuildContext context, {
  required Reservation reservation,
  Review? existing,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ReviewSheet(reservation: reservation, existing: existing),
  );
  return saved ?? false;
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.reservation, this.existing});

  final Reservation reservation;
  final Review? existing;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _rating = widget.existing?.rating ?? 0;
  late final _content = TextEditingController(
    text: widget.existing?.content ?? '',
  );
  bool _saving = false;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ReviewService.instance.write(
        reservation: widget.reservation,
        nickname: ProfileService.instance.current.value?.nickname ?? '손님',
        rating: _rating,
        content: _content.text,
        existing: widget.existing,
      );
      if (mounted) Navigator.pop(context, true);
    } on ReviewException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.reservation.product;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? '오늘 음식 어땠어요?' : '후기 고치기',
                style: AppFonts.display(size: 22),
              ),
              const SizedBox(height: 4),
              Text(
                '${p.storeName} · ${p.name}',
                style: const TextStyle(fontSize: 13, color: AppColors.subText),
              ),
              const SizedBox(height: 12),
              StarPicker(
                value: _rating,
                onChanged: (v) => setState(() => _rating = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _content,
                maxLines: 4,
                maxLength: Review.maxLength,
                decoration: const InputDecoration(
                  hintText: '맛·양·사장님 친절함 등 다른 손님에게 도움이 될 이야기를 남겨 주세요. (선택)',
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                '후기는 매장 페이지에 닉네임과 함께 보여요.',
                style: TextStyle(fontSize: 12, color: AppColors.subText),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _rating == 0 || _saving ? null : _save,
                child: Text(_saving ? '저장하는 중…' : '후기 남기기'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
