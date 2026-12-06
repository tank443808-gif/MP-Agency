import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/features/product/models/product.dart';

/// 카테고리 8개를 4개씩 두 줄로
/// (베이커리 · 간편식 · 카페 · 식사 / 디저트 · 샐러드 · 반찬 · 과일·채소)
/// 연한 살구색 원 + 오렌지 선 아이콘. 누르면 선택, 한 번 더 누르면 해제.
class CategoryMenu extends StatelessWidget {
  const CategoryMenu({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final ProductCategory? selected;
  final ValueChanged<ProductCategory?> onChanged;

  static const perRow = 4;

  @override
  Widget build(BuildContext context) {
    const all = ProductCategory.values;
    return Column(
      children: [
        for (var start = 0; start < all.length; start += perRow) ...[
          if (start > 0) const SizedBox(height: 14),
          Row(
            children: [
              for (var i = start; i < start + perRow; i++)
                Expanded(
                  child: i < all.length
                      ? _CategoryItem(
                          category: all[i],
                          selected: all[i] == selected,
                          onTap: () =>
                              onChanged(all[i] == selected ? null : all[i]),
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _CategoryItem extends StatelessWidget {
  const _CategoryItem({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final ProductCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? AppColors.orange : AppColors.iconBg,
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: AppColors.orange.withValues(alpha: 0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              category.icon,
              size: 28,
              color: selected ? Colors.white : AppColors.urgent,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            category.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.orange : AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
