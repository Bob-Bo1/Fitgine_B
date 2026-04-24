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
