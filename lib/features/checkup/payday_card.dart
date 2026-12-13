import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/widgets.dart';
import '../../core/format/won.dart';
import '../../domain/payday_forecast.dart';
import 'payday_screen.dart';

enum PaydayTone { short, left, even, mixed }

/// 결과 한 줄 문구와 판단. 모자라면 over, 남으면 under, 부호가 섞이면 판단 없음.
({String text, PaydayTone tone}) paydayHeadline(PaydayForecast f) {
  final w = f.worst, b = f.best;
  final approx = f.allConfirmed ? '' : '약 ';
  if (w < 0 && b < 0) {
    return (text: '$approx${manRange(-b, -w)} 모자라요', tone: PaydayTone.short);
  }
  if (w == 0 && b == 0) return (text: '딱 맞아요', tone: PaydayTone.even);
  if (w >= 0 && b >= 0) {
    return (text: '$approx${manRange(w, b)} 남아요', tone: PaydayTone.left);
  }
  return (text: '${manSigned(w)}~${manSigned(b)}', tone: PaydayTone.mixed);
}

/// 큰 숫자를 두 줄로: `230만~300만 원` / `모자라요`. 범위가 한 숫자로 모이는데 아직 추정이면 숫자 앞에 `약`.
({String amount, String verb, PaydayTone tone}) paydayHero(PaydayForecast f) {
  final w = f.worst, b = f.best;
  final approx = f.allConfirmed ? '' : '약 ';
  String fmt(int low, int high) {
    final r = manRange(low, high);
    return '${r.contains('~') ? '' : approx}$r 원';
  }

  if (w < 0 && b < 0) return (amount: fmt(-b, -w), verb: '모자라요', tone: PaydayTone.short);
  if (w == 0 && b == 0) return (amount: '', verb: '딱 맞아요', tone: PaydayTone.even);
  if (w >= 0 && b >= 0) return (amount: fmt(w, b), verb: '남아요', tone: PaydayTone.left);
  return (amount: '${manSigned(w)}~${manSigned(b)} 원', verb: '모자랄 수도, 남을 수도 있어요', tone: PaydayTone.mixed);
}

/// 모자랄 때만 빨강, 그 밖에는 보통 글자색(남는 것을 초록으로 칭찬하지 않는다).
Color paydayToneColor(Palette p, PaydayTone t) => t == PaydayTone.short ? p.over : p.ink;

/// `D-8` · `D-day` · `D+2`.
String dLabel(int daysLeft) => daysLeft > 0 ? 'D-$daysLeft' : (daysLeft == 0 ? 'D-day' : 'D+${-daysLeft}');

/// `21일 결제일까지 8일` · `21일이 결제일이에요` · `21일 결제일이 2일 지났어요`.
String paydayCaption(DateTime pay, DateTime today) {
  final d = daysLeft(pay, today);
  if (d > 0) return '${pay.day}일 결제일까지 $d일';
  if (d == 0) return '${pay.day}일이 결제일이에요';
  return '${pay.day}일 결제일이 ${-d}일 지났어요';
}

/// `2026-12-13` → `12/13`.
String mdOf(String ymd) {
  final d = parseYmd(ymd);
  return d == null ? '' : '${d.month}/${d.day}';
}

/// 이 줄들에서 가장 큰 글자 — 화면이 좁거나 글자를 키워도 한 줄에 줄여 맞춘다.
class PaydayHeroText extends StatelessWidget {
  const PaydayHeroText(this.forecast, {super.key});
  final PaydayForecast forecast;

  @override
  Widget build(BuildContext context) {
    final h = paydayHero(forecast);
    final style = AppText.hero.copyWith(color: paydayToneColor(context.palette, h.tone));
    Widget line(String t) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(t, maxLines: 1, style: style),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [if (h.amount.isNotEmpty) line(h.amount), line(h.verb)],
    );
  }
}

/// 범위면 `약 230만~300만`, 한 숫자면 `230만`.
String approxRange(int low, int high) {
  final a = manShort(low), b = manShort(high);
  return a == b ? a : '약 $a~$b';
}

/// 첫 화면 맨 위 카드: 결제일에 얼마 모자라/남는지 한 문장 + 들어올 돈·나갈 돈 막대. 카드 전체가 상세로 열린다.
class PaydayCard extends StatelessWidget {
  const PaydayCard({super.key, required this.doc, required this.today, this.onTap});
  final PaydayDoc doc;
  final DateTime today;

  /// 기본은 상세 화면.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = forecastPayday(doc);
    final pay = doc.payDateTime!;
    final asOf = mdOf(doc.asOf);
    final inLow = f.cashLow + f.inLow, inHigh = f.cashHigh + f.inHigh;
    final inMid = (inLow + inHigh) / 2, outMid = (f.outLow + f.outHigh) / 2;
    final scale = inMid > outMid ? inMid : outMid;
    return Panel(
      onTap: onTap ?? () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PaydayScreen())),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  paydayCaption(pay, today),
                  style: AppText.caption.copyWith(color: p.textSub).tnum,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (asOf.isNotEmpty) Text('$asOf 기준', style: AppText.caption.copyWith(color: p.textMuted).tnum),
            ],
          ),
          const SizedBox(height: AppGap.xs),
          PaydayHeroText(f),
          const SizedBox(height: AppGap.lg),
          _FlowBar(
            label: '들어올 돈',
            amount: approxRange(inLow, inHigh),
            scale: scale,
            parts: [(value: inMid, color: p.accent)],
          ),
          const SizedBox(height: AppGap.md),
          _FlowBar(
            label: '나갈 돈',
            amount: approxRange(f.outLow, f.outHigh),
            scale: scale,
            // 들어올 돈만큼은 무채색, 넘치는 만큼만 빨강.
            parts: [
              (value: outMid < inMid ? outMid : inMid, color: p.textMuted.withValues(alpha: AppAlpha.barFill)),
              if (outMid > inMid) (value: outMid - inMid, color: p.overMark),
            ],
          ),
        ],
      ),
    );
  }
}

class _FlowBar extends StatelessWidget {
  const _FlowBar({required this.label, required this.amount, required this.scale, required this.parts});
  final String label, amount;
  final double scale;
  final List<({double value, Color color})> parts;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(label, style: AppText.caption.copyWith(color: p.textSub)),
            const SizedBox(width: AppGap.sm),
            Expanded(
              child: Text(
                amount,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.label.copyWith(color: p.ink).tnum,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppGap.xs),
        SegmentBar(parts: parts, scale: scale),
      ],
    );
  }
}
