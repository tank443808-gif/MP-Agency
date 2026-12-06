import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:mp_agency/core/theme/app_theme.dart';
import 'package:mp_agency/core/utils/formatters.dart';

/// 시간 고르기 (아래에서 올라오는 창)
///
/// 시계 바늘 대신
/// - "30분 뒤 · 1시간 뒤 …" 버튼으로 한 번에 고르거나
/// - 오전/오후 · 시 · 분 휠을 위아래로 굴려 고름 (분은 5분 단위)
///
/// 고른 시:분이 이미 지났으면 내일 그 시각으로 돌려줌.
Future<DateTime?> showTimeWheelSheet(
  BuildContext context, {
  required String title,
  required DateTime initial,
}) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _TimeWheelSheet(title: title, initial: initial),
  );
}

/// 시:분 → 지금 이후 가장 가까운 시각 (지났으면 내일)
DateTime nextOccurrence(int hour, int minute, {DateTime? now}) {
  final n = now ?? DateTime.now();
  var t = DateTime(n.year, n.month, n.day, hour, minute);
  if (!t.isAfter(n)) t = t.add(const Duration(days: 1));
  return t;
}

class _TimeWheelSheet extends StatefulWidget {
  const _TimeWheelSheet({required this.title, required this.initial});

  final String title;
  final DateTime initial;

  @override
  State<_TimeWheelSheet> createState() => _TimeWheelSheetState();
}

class _TimeWheelSheetState extends State<_TimeWheelSheet> {
  static const _step = 5; // 분 단위
  static const _quick = [30, 60, 120, 180];

  late bool _pm;
  late int _hour12; // 1~12
  late int _minute; // 0, 5, … 55

  late final _ampmCtrl = FixedExtentScrollController(initialItem: _pm ? 1 : 0);
  late final _hourCtrl = FixedExtentScrollController(initialItem: _hour12 - 1);
  late final _minuteCtrl = FixedExtentScrollController(
    initialItem: _minute ~/ _step,
  );

  @override
  void initState() {
    super.initState();
    _set(_roundUp(widget.initial));
  }

  @override
  void dispose() {
    _ampmCtrl.dispose();
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    super.dispose();
  }

  /// 5분 단위로 올림
  DateTime _roundUp(DateTime t) {
    final extra = (_step - t.minute % _step) % _step;
    return DateTime(t.year, t.month, t.day, t.hour, t.minute + extra);
  }

  void _set(DateTime t) {
    _pm = t.hour >= 12;
    _hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    _minute = t.minute;
  }

  int get _hour24 => (_hour12 % 12) + (_pm ? 12 : 0);

  DateTime get _result => nextOccurrence(_hour24, _minute);

  /// 빠른 버튼: 지금부터 N분 뒤로 휠을 옮김
  void _jump(int minutes) {
    final t = _roundUp(DateTime.now().add(Duration(minutes: minutes)));
    setState(() => _set(t));
    _spin(_ampmCtrl, _pm ? 1 : 0, 2, looping: false);
    _spin(_hourCtrl, _hour12 - 1, 12);
    _spin(_minuteCtrl, _minute ~/ _step, 60 ~/ _step);
  }

  /// 휠을 가장 가까운 방향으로 굴려 index 칸에 맞춤 (반복 휠은 한 바퀴 넘게 돌지 않게)
  void _spin(
    FixedExtentScrollController c,
    int index,
    int count, {
    bool looping = true,
  }) {
    var target = index;
    if (looping) {
      final cur = c.selectedItem;
      var delta = (index - cur) % count; // 0..count-1
      if (delta > count ~/ 2) delta -= count;
      target = cur + delta;
    }
    c.animateToItem(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  String _quickLabel(int m) => m < 60 ? '$m분 뒤' : '${m ~/ 60}시간 뒤';

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(widget.title, style: AppFonts.display(size: 20)),
            const SizedBox(height: 4),
            const Text(
              '버튼을 누르거나 숫자를 위아래로 굴려서 골라 주세요.',
              style: TextStyle(fontSize: 13, color: AppColors.subText),
            ),
            const SizedBox(height: 14),
            // 빠른 선택
            Row(
              children: [
                for (final m in _quick) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _jump(m),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        foregroundColor: AppColors.orange,
                        side: const BorderSide(color: AppColors.orange),
                      ),
                      child: Text(
                        _quickLabel(m),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (m != _quick.last) const SizedBox(width: 8),
                ],
              ],
            ),
            const SizedBox(height: 12),
            // 오전/오후 · 시 · 분 휠
            Container(
              height: 190,
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: _Wheel(
                      controller: _ampmCtrl,
                      labels: const ['오전', '오후'],
                      onChanged: (i) => setState(() => _pm = i == 1),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: _Wheel(
                      controller: _hourCtrl,
                      labels: [for (var h = 1; h <= 12; h++) '$h시'],
                      looping: true,
                      onChanged: (i) => setState(() => _hour12 = i + 1),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: _Wheel(
                      controller: _minuteCtrl,
                      labels: [
                        for (var m = 0; m < 60; m += _step)
                          '${m.toString().padLeft(2, '0')}분',
                      ],
                      looping: true,
                      onChanged: (i) => setState(() => _minute = i * _step),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // 고른 결과 미리 보기 (오늘/내일 포함)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.paleGreen,
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
              child: Text(
                '${formatClock(result)}  ·  ${_fromNow(result)}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.deepGreen,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('취소'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, result),
                    child: const Text('이 시간으로 정하기'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// "2시간 10분 뒤"
  String _fromNow(DateTime t) {
    final mins = (t.difference(DateTime.now()).inSeconds / 60).ceil();
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h == 0) return '$m분 뒤';
    return m == 0 ? '$h시간 뒤' : '$h시간 $m분 뒤';
  }
}

/// 위아래로 굴리는 숫자 휠 하나
class _Wheel extends StatelessWidget {
  const _Wheel({
    required this.controller,
    required this.labels,
    required this.onChanged,
    this.looping = false,
  });

  final FixedExtentScrollController controller;
  final List<String> labels;
  final ValueChanged<int> onChanged;
  final bool looping;

  @override
  Widget build(BuildContext context) {
    return CupertinoPicker(
      scrollController: controller,
      itemExtent: 44,
      looping: looping,
      selectionOverlay: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: AppColors.orange.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      onSelectedItemChanged: onChanged,
      children: [
        for (final l in labels)
          Center(
            child: Text(
              l,
              style: AppFonts.display(size: 22, color: AppColors.text),
            ),
          ),
      ],
    );
  }
}
