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

Color paydayToneColor(Palette p, PaydayTone t) => switch (t) {
  PaydayTone.short => p.over,
  PaydayTone.left => p.under,
  _ => p.ink,
};

/// `D-8` · `D-day` · `D+2`.
String dLabel(int daysLeft) => daysLeft > 0 ? 'D-$daysLeft' : (daysLeft == 0 ? 'D-day' : 'D+${-daysLeft}');

/// `2026-12-13` → `12/13`.
String mdOf(String ymd) {
  final d = parseYmd(ymd);
  return d == null ? '' : '${d.month}/${d.day}';
}

/// 이 줄들에서 가장 큰 글자 — 화면이 좁거나 글자를 키워도 한 줄에 줄여 맞춘다.
class PaydayHeadline extends StatelessWidget {
  const PaydayHeadline(this.forecast, {super.key});
  final PaydayForecast forecast;

  @override
  Widget build(BuildContext context) {
    final h = paydayHeadline(forecast);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(h.text, maxLines: 1, style: AppText.kpi.copyWith(color: paydayToneColor(context.palette, h.tone))),
    );
  }
}

/// 첫 화면 맨 위 카드: 결제일에 얼마 모자라/남는지.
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
    final cap = AppText.caption.copyWith(color: p.textSub).tnum;
    final label = AppText.caption.copyWith(color: p.textMuted);
    return SectionCard(
      title: '${pay.day}일 예상',
      trailing: asOf.isEmpty ? dLabel(daysLeft(pay, today)) : '${dLabel(daysLeft(pay, today))} · $asOf 기준',
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        onTap: onTap ?? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PaydayScreen())),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PaydayHeadline(f),
            const SizedBox(height: AppGap.xs),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '들어올 돈 ', style: label),
                  TextSpan(
                    text: manRange(f.inLow, f.inHigh),
                    style: cap.copyWith(color: p.ink),
                  ),
                  TextSpan(text: '  ·  ', style: label),
                  TextSpan(text: '나갈 돈 ', style: label),
                  TextSpan(
                    text: manRange(f.outLow, f.outHigh),
                    style: cap.copyWith(color: p.ink),
                  ),
                  TextSpan(text: '  ·  ', style: label),
                  TextSpan(text: '지금 잔액 ', style: label),
                  TextSpan(
                    text: manRange(f.cashLow, f.cashHigh),
                    style: cap.copyWith(color: p.ink),
                  ),
                ],
              ),
            ),
            for (final r in doc.reasons.take(2))
              Padding(
                padding: const EdgeInsets.only(top: AppGap.xxs),
                child: Text(
                  '${r.name} ${manShort(r.amount)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: cap,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
