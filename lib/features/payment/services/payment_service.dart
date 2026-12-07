import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'package:mp_agency/core/data/app_data.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/mypage/services/profile_service.dart';
import 'package:mp_agency/features/payment/models/payment_card.dart';

/// 결제수단 관리 (시연용 카드 등록·삭제)
///
/// 카드 목록은 `users/{uid}.paymentCards`에 저장하고,
/// [ProfileService.current]를 바꿔 화면들이 바로 따라 바뀌게 함.
class PaymentService {
  PaymentService._();
  static final instance = PaymentService._();

  /// 한 사람이 등록할 수 있는 카드 수
  static const maxCards = 5;

  ValueListenable<AppUser?> get user => ProfileService.instance.current;

  List<PaymentCard> get cards => user.value?.paymentCards ?? const [];

  Future<PaymentCard> add({
    required String company,
    required String last4,
    String? nickname,
  }) async {
    if (cards.length >= maxCards) {
      throw StateError('카드는 $maxCards개까지 등록할 수 있어요.');
    }
    final err = PaymentCard.validateLast4(last4);
    if (err != null) throw StateError(err);
    final name = nickname?.trim();
    final card = PaymentCard(
      id: 'c${DateTime.now().microsecondsSinceEpoch}',
      company: company,
      last4: last4.trim(),
      nickname: name == null || name.isEmpty ? null : name,
    );
    await _save([...cards, card]);
    return card;
  }

  Future<void> remove(String id) =>
      _save(cards.where((c) => c.id != id).toList());

  Future<void> _save(List<PaymentCard> list) async {
    final u = ProfileService.instance.current.value;
    if (u == null || u.isGuest) return;
    if (AppData.useFirestore) {
      await AppData.db.collection('users').doc(u.uid).update({
        'paymentCards': [for (final c in list) c.toMap()],
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    ProfileService.instance.current.value = u.copyWith(paymentCards: list);
  }
}
