import '../../core/ai/outfit_recommendation_payload.dart' show kOutfitWardrobeMaxItems;
import '../../data/models/garment.dart';

/// 与衣帽库按成员筛选项一致：保留 [Garment.memberLabels] 中含 [memberLabel] 的行。
///
/// 若 [includeUnassignedGarments] 为 true（默认），[memberLabel] 非空时仍**包含**
/// 无归属人（`memberLabels` 为空）的行，避免列表被误杀为空。
List<Garment> filterGarmentsByMemberLabel(
  List<Garment> all,
  String? memberLabel, {
  bool includeUnassignedGarments = true,
}) {
  if (memberLabel == null || memberLabel.trim().isEmpty) {
    return all;
  }
  final String t = memberLabel.trim();
  return all
      .where(
        (Garment g) {
          if (g.memberLabels.isEmpty) {
            return includeUnassignedGarments;
          }
          for (final String s in g.memberLabels) {
            if (s.trim() == t) {
              return true;
            }
          }
          return false;
        },
      )
      .toList();
}

/// 将用户本套「锁定」的衣物并入 Coze [wardrobe] 候选，**保证**每个锁定 id 都在列表中。
///
/// 仅按成员过滤时，锁定件若不属于当前成员会被滤掉，但 UI 仍保留上次选择，导致
/// `locked_garment_ids_by_category` 与 `wardrobe` 不一致、工作流校验失败。
/// [lockedPicks] 为完整 [Garment]（去重按 id）；与 [base] 合并后按 [cap] 截断，**锁定件优先**。
List<Garment> mergeLockedGarmentsIntoWardrobe(
  List<Garment> base, {
  required Iterable<Garment> lockedPicks,
  int cap = kOutfitWardrobeMaxItems,
}) {
  final List<Garment> locked = <Garment>[];
  final Set<String> seen = <String>{};
  for (final Garment g in lockedPicks) {
    final String id = g.id.trim();
    if (id.isEmpty || seen.contains(id)) {
      continue;
    }
    seen.add(id);
    locked.add(g);
  }
  if (locked.isEmpty) {
    return base.length <= cap ? List<Garment>.from(base) : base.sublist(0, cap);
  }
  final Set<String> lockedIds = <String>{for (final Garment g in locked) g.id};
  final List<Garment> tail = <Garment>[];
  for (final Garment g in base) {
    if (lockedIds.contains(g.id)) {
      continue;
    }
    tail.add(g);
  }
  final int room = cap - locked.length;
  if (room <= 0) {
    return locked.take(cap).toList();
  }
  return <Garment>[...locked, ...tail.take(room)];
}
