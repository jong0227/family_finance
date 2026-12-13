/// 자산 스냅샷 요약: 그룹별 합계·총자산·부채·순자산·직전 스냅샷 대비 변화. Flutter·Firebase 를 모른다.
/// 문서 모양은 `households/{hid}/assets/{YYYY-MM-DD}` (ARCHITECTURE 5.3). 부채는 음수 금액.
library;

class AssetItem {
  const AssetItem({required this.id, required this.name, required this.group, required this.amount});
  final String id, name, group;
  final int amount;
}

class AssetSnapshot {
  const AssetSnapshot({required this.id, required this.asOf, required this.items, this.note});

  /// 문서 id (날짜).
  final String id;

  /// 기준일 `YYYY-MM-DD`.
  final String asOf;
  final List<AssetItem> items;
  final String? note;
}

int? _int(Object? v) => v is num ? (v.isFinite ? v.toInt() : null) : (v is String ? int.tryParse(v) : null);

String? _str(Object? v) {
  if (v is! String) return null;
  final t = v.trim();
  return t.isEmpty ? null : t;
}

/// 못 읽는 항목은 건너뛴다.
AssetSnapshot parseAssetSnapshot(String id, Map<String, Object?> data) {
  final items = <AssetItem>[];
  final seen = <String>{};
  final raw = data['items'];
  if (raw is List) {
    for (final e in raw) {
      if (e is! Map) continue;
      final name = _str(e['name']), amount = _int(e['amount']);
      if (name == null || amount == null) continue;
      final iid = _str(e['id']) ?? name;
      if (!seen.add(iid)) continue;
      items.add(AssetItem(id: iid, name: name, group: _str(e['group']) ?? '기타', amount: amount));
    }
  }
  return AssetSnapshot(id: id, asOf: _str(data['asOf']) ?? id, items: items, note: _str(data['note']));
}

class AssetGroupSum {
  const AssetGroupSum({required this.name, required this.amount, required this.items, this.delta});
  final String name;

  /// 그룹 합계(부채 그룹이면 음수).
  final int amount;
  final List<AssetItem> items;

  /// 직전 스냅샷 대비 변화(직전이 없으면 null).
  final int? delta;
}

class AssetSummary {
  const AssetSummary({
    required this.snapshot,
    required this.groups,
    required this.gross,
    required this.debt,
    required this.net,
    this.previousAsOf,
    this.netDelta,
    this.itemDelta = const {},
  });
  final AssetSnapshot snapshot;
  final List<AssetGroupSum> groups;

  /// 양수 금액 합.
  final int gross;

  /// 음수 금액의 크기(양수로).
  final int debt;

  /// gross − debt = 모든 금액 합.
  final int net;
  final String? previousAsOf;
  final int? netDelta;

  /// 항목 id → 직전 대비 변화(직전에도 있던 항목만).
  final Map<String, int> itemDelta;
}

/// 그룹은 처음 나온 순서를 지킨다.
AssetSummary summarizeAssets(AssetSnapshot s, {AssetSnapshot? previous}) {
  final byGroup = <String, List<AssetItem>>{};
  for (final i in s.items) {
    (byGroup[i.group] ??= []).add(i);
  }
  int sumOf(Iterable<AssetItem> xs) => xs.fold(0, (a, i) => a + i.amount);
  final prevByGroup = <String, int>{};
  final prevItems = <String, int>{};
  if (previous != null) {
    for (final i in previous.items) {
      prevByGroup[i.group] = (prevByGroup[i.group] ?? 0) + i.amount;
      prevItems[i.id] = i.amount;
    }
  }
  final groups = [
    for (final e in byGroup.entries)
      AssetGroupSum(
        name: e.key,
        amount: sumOf(e.value),
        items: e.value,
        delta: previous == null ? null : sumOf(e.value) - (prevByGroup[e.key] ?? 0),
      ),
  ];
  var gross = 0, debt = 0;
  for (final i in s.items) {
    i.amount >= 0 ? gross += i.amount : debt -= i.amount;
  }
  return AssetSummary(
    snapshot: s,
    groups: groups,
    gross: gross,
    debt: debt,
    net: gross - debt,
    previousAsOf: previous?.asOf,
    netDelta: previous == null ? null : gross - debt - sumOf(previous.items),
    itemDelta: {
      for (final i in s.items)
        if (prevItems[i.id] case final p?) i.id: i.amount - p,
    },
  );
}
