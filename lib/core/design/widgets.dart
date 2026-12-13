import 'package:flutter/material.dart';

import '../format/won.dart';
import 'tokens.dart';

/// 카드 한 장(흰 바탕, 둥근 모서리 20, 안쪽 16, 그림자 없음). 카드 사이 간격 8(위아래 4씩).
/// [onTap] 이 있으면 카드 전체가 눌린다.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(AppGap.lg), this.color, this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final inner = Padding(padding: padding, child: child);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppGap.page, vertical: AppGap.xs),
      child: Material(
        color: color ?? context.palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? inner : InkWell(onTap: onTap, child: inner),
      ),
    );
  }
}

/// 구획 카드(7.1 SectionCard): 머리(제목 · 오른쪽 요약)가 카드 **안** 첫 줄. 카드 밖 제목 줄을 없애 위아래 공간을 아낀다.
/// [list] = 행 목록(AmountRow)을 담는 카드. 행이 좌우 4씩 들여 쓰므로 카드 안쪽은 12 — 글자 시작선은 어느 카드든 16으로 같다.
/// [onTap] 이 있으면 카드 전체가 눌린다.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, this.trailing, required this.child, this.list = false, this.onTap});
  final String? title;
  final String? trailing;
  final Widget child;
  final bool list;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final inset = list ? AppGap.md : AppGap.lg;
    final head = title == null
        ? null
        : Padding(
            padding: EdgeInsets.symmetric(horizontal: list ? AppGap.xs : 0),
            child: SizedBox(
              height: AppSize.sectionHead,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(title!, style: AppText.title, overflow: TextOverflow.ellipsis),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: AppGap.sm),
                    Flexible(
                      child: Text(
                        trailing!,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption.copyWith(color: p.textSub),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
    return Panel(
      onTap: onTap,
      padding: EdgeInsets.fromLTRB(
        inset,
        head == null ? (list ? AppGap.xs : AppGap.lg) : AppGap.md,
        inset,
        list ? AppGap.xs : AppGap.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?head,
          if (head != null && !list) const SizedBox(height: AppGap.xs),
          child,
        ],
      ),
    );
  }
}

/// 금액 글자(7.13 MoneyText): 숫자는 표 숫자, 끝의 단위(원·만·억)는 한 단계 작게 `textSub` — 숫자가 먼저 읽히게(4.2).
class MoneyText extends StatelessWidget {
  const MoneyText(this.text, {super.key, this.style = AppText.bodyStrong, this.color, this.tabular = true});
  final String text;
  final TextStyle style;
  final Color? color;

  /// 혼자 크게 보이는 KPI 숫자는 false(비례폭).
  final bool tabular;

  static final _unit = RegExp(r'^(.*\d)(원|만|억)$');

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = style.copyWith(color: color ?? p.ink, fontFeatures: tabular ? AppText.tabular : null);
    final m = _unit.firstMatch(text);
    if (m == null) return Text(text, style: base, maxLines: 1);
    final unit = ((style.fontSize ?? 13) >= (AppText.numMd.fontSize ?? 18) ? AppText.body : AppText.caption).copyWith(
      fontWeight: FontWeight.w500,
      color: p.textSub,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: m.group(1)),
          TextSpan(text: m.group(2), style: unit),
        ],
      ),
      style: base,
      maxLines: 1,
    );
  }
}

/// 행 오른쪽 끝에 붙는 금액 묶음. 남는 폭은 왼쪽 글자가 쓰고, 큰 글자에서는 줄여서 넘치지 않게 한다.
class TrailingFit extends StatelessWidget {
  const TrailingFit({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: AppSize.trailingMax),
    child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: child),
  );
}

/// 요약 숫자 하나. 숫자 먼저, 라벨은 작게. 숫자에 색을 줄 때는 [sub] 에 글자로도 판단을 쓴다(색만으로 전하지 않기).
class KpiTile extends StatelessWidget {
  const KpiTile({super.key, required this.label, required this.value, this.sub, this.valueColor});
  final String label, value;
  final String? sub;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppGap.lg, vertical: AppGap.md),
        decoration: BoxDecoration(color: p.surface, borderRadius: BorderRadius.circular(AppRadius.card)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppText.caption.copyWith(color: p.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppGap.xxs),
            MoneyText(value, style: AppText.numMd, color: valueColor, tabular: false),
            if (sub != null)
              Text(
                sub!,
                style: AppText.caption.copyWith(color: valueColor ?? p.textSub).tnum,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
    );
  }
}

/// 계획 대비 실제 한 줄(7.4): 이름 · 쓴 금액 / 계획 · 판단(초과 / 남은 / 계획대로) + 진행 바(계획 눈금, 넘친 부분만 빨강).
class BudgetRow extends StatelessWidget {
  const BudgetRow({super.key, required this.name, required this.actual, required this.plan, this.detail});
  final String name;
  final int actual, plan;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ratio = plan <= 0 ? 1.0 : actual / plan;
    final over = plan > 0 && actual > plan * 1.05;
    final under = plan > 0 && actual < plan * 0.95;
    final diff = actual - plan;
    // 여유는 색을 바꾸지 않는다(7.4) — 달 중간의 "덜 씀"을 초록으로 칭찬하지 않게.
    final judge = plan <= 0
        ? ''
        : over
        ? '${man(diff)} 초과'
        : under
        ? '남은 ${man(-diff)}'
        : '계획대로';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppGap.snug),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(name, style: AppText.body, overflow: TextOverflow.ellipsis),
              ),
              Text('${man(actual)} / ${man(plan)}', style: AppText.label.copyWith(color: p.ink).tnum),
              SizedBox(
                width: AppSize.numCol,
                child: Text(
                  judge,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  style: AppText.caption.copyWith(color: over ? p.over : p.textSub).tnum,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppGap.xs),
          LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              final scale = ratio > 1 ? 1 / ratio : 1.0; // 넘치면 계획 눈금을 안쪽으로
              final planX = (w * scale).clamp(0.0, w);
              final fill = (w * (ratio > 1 ? 1.0 : ratio)).clamp(0.0, w);
              final r = BorderRadius.circular(AppRadius.xs);
              return SizedBox(
                height: AppSize.progress,
                child: Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: r),
                    ),
                    Container(
                      width: over ? planX : fill,
                      decoration: BoxDecoration(color: p.accent, borderRadius: r),
                    ),
                    if (over)
                      Positioned(
                        left: planX,
                        child: Container(
                          width: (w - planX).clamp(0.0, w),
                          height: AppSize.progress,
                          decoration: BoxDecoration(color: p.overMark, borderRadius: r),
                        ),
                      ),
                    if (plan > 0)
                      Positioned(
                        left: (planX - AppSize.planTick / 2).clamp(0.0, w - AppSize.planTick),
                        child: Container(width: AppSize.planTick, height: AppSize.progress, color: p.ink),
                      ),
                  ],
                ),
              );
            },
          ),
          if (detail != null) ...[
            const SizedBox(height: AppGap.xs),
            Text(detail!, style: AppText.caption.copyWith(color: p.textMuted)),
          ],
        ],
      ),
    );
  }
}

/// ‹ 2026년 11월 › — 달 넘기기. 앱 바 자리(높이 44) 한 줄.
class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({super.key, required this.month, required this.months, required this.onChanged, this.note});
  final String month;
  final List<String> months;
  final ValueChanged<String> onChanged;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final i = months.indexOf(month);
    final y = month.substring(0, 4), m = int.parse(month.substring(5));
    return SizedBox(
      height: AppSize.appBar,
      child: Row(
        children: [
          const SizedBox(width: AppGap.xs),
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: AppSize.navIcon,
            color: p.ink,
            onPressed: i > 0 ? () => onChanged(months[i - 1]) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Text('$y년 $m월', style: AppText.title.tnum),
          IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: AppSize.navIcon,
            color: p.ink,
            onPressed: i >= 0 && i < months.length - 1 ? () => onChanged(months[i + 1]) : null,
            icon: const Icon(Icons.chevron_right),
          ),
          const Spacer(),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(right: AppGap.page),
              child: Text(note!, style: AppText.caption.copyWith(color: p.textSub)),
            ),
        ],
      ),
    );
  }
}

/// 금액 한 줄 행(7.5): 이름 · 보조줄 · 금액(표 숫자, 오른쪽 정렬). 줄무늬 없이 아래 1px 선만, 마지막 행은 [divider] false.
/// 좌우 4씩 들여 쓴다 — 선택 표시 바탕이 글자에 붙지 않고, 선택해도 글자 위치가 그대로다.
class AmountRow extends StatelessWidget {
  const AmountRow({
    super.key,
    required this.title,
    this.sub,
    required this.amount,
    this.amountColor,
    this.leading,
    this.onTap,
    this.selected = false,
    this.dimmed = false,
    this.divider = true,
    this.barRatio,
  });
  final String title;
  final String? sub;
  final String amount;
  final Color? amountColor;
  final Widget? leading;

  /// 누르면 이 항목에 포커스(다시 누르면 해제). null 이면 누를 수 없는 줄.
  final VoidCallback? onTap;
  final bool selected;

  /// 다른 항목에 포커스가 있을 때 흐리게.
  final bool dimmed;

  /// 아래 1px 선. 목록의 마지막 행은 끈다.
  final bool divider;

  /// 0~1: 글자 아래 얇은 강조색 막대(가장 큰 항목 대비). null 이면 막대 없음.
  final double? barRatio;

  @override
  Widget build(BuildContext context) {
    final row = _row(context);
    if (onTap == null) return row;
    return InkWell(onTap: onTap, borderRadius: BorderRadius.circular(AppRadius.md), child: row);
  }

  Widget _row(BuildContext context) {
    final p = context.palette;
    return Opacity(
      opacity: dimmed ? AppAlpha.dimmed : 1,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSize.row),
        padding: const EdgeInsets.symmetric(vertical: AppGap.snug, horizontal: AppGap.xs),
        // 선택은 판단이 아니므로 의미색(info) 대신 강조색의 옅은 면.
        decoration: BoxDecoration(
          color: selected ? p.accentSoft : null,
          borderRadius: selected ? BorderRadius.circular(AppRadius.md) : null,
          border: selected || !divider ? null : Border(bottom: BorderSide(color: p.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: AppGap.sm)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: selected ? AppText.bodyStrong : AppText.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (sub != null)
                        Text(
                          sub!,
                          style: AppText.caption.copyWith(color: p.textSub).tnum,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppGap.sm),
                MoneyText(amount, color: amountColor),
                if (onTap != null)
                  Padding(
                    padding: const EdgeInsets.only(left: AppGap.xxs),
                    child: Icon(
                      selected ? Icons.close : Icons.chevron_right,
                      size: AppSize.icon,
                      color: selected ? p.accent : p.textMuted,
                    ),
                  ),
              ],
            ),
            if (barRatio != null) ...[const SizedBox(height: AppGap.xs), ThinBar(ratio: barRatio!)],
          ],
        ),
      ),
    );
  }
}

/// 얇은 가로 막대 한 줄: 채움 [ratio](0~1). 기본은 강조색, 빈 부분은 옅은 면.
class ThinBar extends StatelessWidget {
  const ThinBar({super.key, required this.ratio, this.color, this.height = AppSize.barThin});
  final double ratio;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = BorderRadius.circular(AppRadius.pill);
    final f = ratio.isNaN ? 0.0 : ratio.clamp(0.0, 1.0);
    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: r),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: f,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(color: color ?? p.accent, borderRadius: r),
            ),
          ),
        ),
      ),
    );
  }
}

/// 한 막대를 여러 칸으로 나눈 가로 막대. 칸 길이는 [scale] 대비 값 비율(기본: 칸 합계). 칸 사이는 2px 틈.
class SegmentBar extends StatelessWidget {
  const SegmentBar({super.key, required this.parts, this.scale, this.height = AppSize.barRow});
  final List<({double value, Color color})> parts;
  final double? scale;
  final double height;

  static const _gap = 2.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = BorderRadius.circular(AppRadius.pill);
    final total = scale ?? parts.fold<double>(0, (a, e) => a + e.value);
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          final children = <Widget>[];
          var x = 0.0;
          if (total > 0) {
            for (final e in parts) {
              if (e.value <= 0) continue;
              final len = (w * e.value / total).clamp(0.0, w - x);
              final shown = (len - (children.isEmpty ? 0 : _gap)).clamp(0.0, w);
              children.add(
                Positioned(
                  left: x + (children.isEmpty ? 0 : _gap),
                  width: shown,
                  top: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: e.color, borderRadius: r),
                  ),
                ),
              );
              x += len;
            }
          }
          return DecoratedBox(
            decoration: BoxDecoration(color: p.surfaceMuted, borderRadius: r),
            child: Stack(children: children),
          );
        },
      ),
    );
  }
}

/// 링 게이지(Copilot 식): 둘레의 [ratio] 만큼 [color] 로 채운다. 가운데에 [child].
class RingGauge extends StatelessWidget {
  const RingGauge({super.key, required this.ratio, required this.color, this.size = AppSize.ring, this.child});
  final double ratio;
  final Color color;
  final double size;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(ratio: ratio.isNaN ? 0 : ratio.clamp(0.0, 1.0), color: color, track: p.surfaceMuted),
        child: Padding(
          padding: const EdgeInsets.all(AppSize.ringStroke + AppGap.xxs),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.ratio, required this.color, required this.track});
  final double ratio;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    const w = AppSize.ringStroke;
    final rect = Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = track;
    canvas.drawArc(rect, 0, 6.283185307179586, false, base);
    if (ratio <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -1.5707963267948966, 6.283185307179586 * ratio, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.ratio != ratio || old.color != color || old.track != track;
}

/// 작은 알약 태그. [onTap] 이 있으면 누를 수 있다(예: `금액 입력`).
class PillTag extends StatelessWidget {
  const PillTag(this.text, {super.key, this.onTap, this.filled = true, this.color});
  final String text;
  final VoidCallback? onTap;

  /// true = 옅은 강조 면 + 강조 글자, false = 면 없이 글자만.
  final bool filled;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = color ?? p.accent;
    final tag = Container(
      constraints: const BoxConstraints(minHeight: AppSize.pillTag),
      padding: const EdgeInsets.symmetric(horizontal: AppGap.sm, vertical: AppGap.xxs),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? p.accentSoft : null,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: AppText.micro.copyWith(color: fg, fontWeight: FontWeight.w600),
        maxLines: 1,
      ),
    );
    if (onTap == null) return tag;
    return InkWell(borderRadius: BorderRadius.circular(AppRadius.pill), onTap: onTap, child: tag);
  }
}
