import 'package:flutter/foundation.dart';

import '../../data/models/garment.dart';

/// 从「生成前选择」带过来的完整快照，用于 [MatchingCreatePage] 展示与再次请求。
@immutable
class OutfitGenerateSnapshot {
  const OutfitGenerateSnapshot({
    required this.primaryScene,
    required this.allScenes,
    required this.slotCategories,
    required this.filterLabels,
    required this.lockedGarmentIdsByCategory,
    this.outfitDate,
    this.memberLabel,
    this.selectedDayIndex = 0,
    required this.reason,
    required this.recommendedGarments,
  });

  /// 与 [OutfitRecommendationPayload] 的 `scene` 字段一致，取多场景时排序后的首项。
  final String primaryScene;
  final List<String> allScenes;
  final Set<String> slotCategories;
  final Set<String> filterLabels;
  final Map<String, List<String>> lockedGarmentIdsByCategory;
  final DateTime? outfitDate;
  final String? memberLabel;
  final int selectedDayIndex;
  final String reason;
  final List<Garment> recommendedGarments;
}

/// 进入 [MatchingCreatePage] 时的可选参数（来自生成前选择或空）。
@immutable
class MatchingCreateRouteArgs {
  const MatchingCreateRouteArgs({this.fromOutfitInput});

  final OutfitGenerateSnapshot? fromOutfitInput;
}
