// 내 주변 지도 아래 목록: 매장 카드, 매장 음식 패널, 카테고리 칩, 정렬 전환
part of '../screens/nearby_screen.dart';

/// 매장을 고르면 목록 자리에 나오는 판매 음식 리스트 (✕로 닫기)
class _StoreFoodPanel extends StatelessWidget {
  const _StoreFoodPanel({
    required this.spot,
    required this.now,
    required this.onClose,
    required this.onOpenStore,
    required this.onOpenProduct,
  });

  final _StoreSpot spot;
  final DateTime now;
  final VoidCallback onClose;
  final VoidCallback onOpenStore;
  final ValueChanged<Product> onOpenProduct;

  @override
  Widget build(BuildContext context) {
    final s = spot.store;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            color: AppColors.peach,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.orange, width: 1.5),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  s.displayEmoji,
                  style: const TextStyle(fontSize: 24),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name, style: AppFonts.display(size: 18)),
                    Text(
                      '${formatDistance(spot.distance)} · '
                      '판매 음식 ${spot.products.length}개',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onOpenStore,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.urgent,
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('매장 정보'),
              ),
              IconButton(
                tooltip: '매장 목록으로',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, color: AppColors.text),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final p in spot.products)
          ProductCard(
            product: p,
            now: now,
            distanceMeters: spot.distance,
            onTap: () => onOpenProduct(p),
          ),
      ],
    );
  }
}

class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.selected, required this.onChanged});

  final ProductCategory? selected;
  final ValueChanged<ProductCategory?> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, ProductCategory? value) {
      final on = selected == value;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: PillChip(
          label: label,
          selected: on,
          onTap: () => onChanged(value),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip('전체', null),
          for (final c in ProductCategory.values) chip(c.label, c),
        ],
      ),
    );
  }
}

class _StoreTile extends StatelessWidget {
  const _StoreTile({required this.spot, required this.onTap});

  final _StoreSpot spot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = spot.store;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: s.category.color,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    s.displayEmoji,
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name, style: AppFonts.display(size: 16)),
                      Text(
                        '${formatDistance(spot.distance)} · '
                        '${spot.products.length}개 판매 중',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.subText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '최대 ${spot.maxDiscount}% · ${formatWon(spot.minPrice)}부터',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.urgent,
                        ),
                      ),
                      if (spot.reason != null) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.paleGreen,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '✨ AI 추천 · ${spot.reason}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.deepGreen,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.subText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "가까운 순 | 추천 순" 정렬 전환
class _SortToggle extends StatelessWidget {
  const _SortToggle({required this.byRecommend, required this.onChanged});

  final bool byRecommend;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget item(String label, bool value) {
      final on = byRecommend == value;
      return InkWell(
        onTap: () => onChanged(value),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: on ? FontWeight.w800 : FontWeight.w500,
              color: on ? AppColors.orange : AppColors.subText,
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        item('가까운 순', false),
        const Text('|', style: TextStyle(color: AppColors.border)),
        item('AI 추천 순', true),
      ],
    );
  }
}
