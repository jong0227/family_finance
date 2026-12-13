/// 진행 중인 달의 월말 예상 (지금까지 쓴 돈 ÷ 지난 날 × 그 달 일수). Flutter·Firebase 를 모른다.
library;

/// 기준일(`YYYY-MM-DD`)의 '일'. 못 읽으면 null.
int? coveredDayOf(String? ymd) => ymd != null && ymd.length >= 10 ? int.tryParse(ymd.substring(8, 10)) : null;

/// `YYYY-MM` 의 일수.
int daysInMonthOf(String month) =>
    DateTime(int.parse(month.substring(0, 4)), int.parse(month.substring(5, 7)) + 1, 0).day;

/// 월말 예상. 지난 날이 [minDays] 미만이거나 이미 월말까지 다 지났으면 null.
int? monthEndPace({required int spent, required int coveredDay, required int daysInMonth, int minDays = 7}) {
  if (coveredDay < minDays || coveredDay >= daysInMonth || spent <= 0) {
    return null;
  }
  return (spent * daysInMonth / coveredDay).round();
}
