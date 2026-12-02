// 내 주변 지도 위에 그리는 표시: 내 위치 점, 매장 핀
part of '../screens/nearby_screen.dart';

class _MyDot extends StatelessWidget {
  const _MyDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF3D8BFF),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
      ),
    );
  }
}

/// 지도 위 매장 핀: 그림 + 판매 개수. 선택되면 크게 + 매장 이름.
class _StorePin extends StatelessWidget {
  const _StorePin({
    required this.spot,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  final _StoreSpot spot;
  final bool selected;

  /// 다른 매장이 선택돼서 흐리게
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: dimmed ? 0.45 : 1,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: selected ? 10 : 6,
                vertical: selected ? 6 : 4,
              ),
              decoration: BoxDecoration(
                color: selected ? AppColors.orange : Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? Colors.white : AppColors.orange,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: selected
                        ? AppColors.orange.withValues(alpha: 0.5)
                        : Colors.black26,
                    blurRadius: selected ? 12 : 4,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    spot.store.displayEmoji,
                    style: TextStyle(fontSize: selected ? 22 : 16),
                  ),
                  const SizedBox(width: 3),
                  if (selected)
                    Flexible(
                      child: Text(
                        spot.store.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.display(size: 13, color: Colors.white),
                      ),
                    )
                  else
                    Text(
                      '${spot.products.length}',
                      style: AppFonts.display(
                        size: 13,
                        color: AppColors.orange,
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              color: AppColors.orange,
              size: selected ? 28 : 20,
            ),
          ],
        ),
      ),
    );
  }
}
