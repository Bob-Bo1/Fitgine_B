import 'package:flutter/foundation.dart';

import '../../data/models/garment.dart';
import '../../data/models/outfit_history_row.dart';
import '../../data/models/outfit_recommendation_result.dart';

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
    this.outfitMeta,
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
  /// 工作流返回的 `outfit_meta`（含 `outfit_styles`）；从生成页跳转时需一并带入，否则结果卡丢失风格识别。
  final OutfitMeta? outfitMeta;
}

/// 进入 [MatchingCreatePage] 时的可选参数（来自生成前选择或空）。
@immutable
class MatchingCreateRouteArgs {
  const MatchingCreateRouteArgs({
    this.fromOutfitInput,
    this.outfitHistoryId,
  });

  final OutfitGenerateSnapshot? fromOutfitInput;
  /// 最近一次插入的 `outfit_history.id`（用于加入穿搭库、虚拟试穿回写）。
  final String? outfitHistoryId;
}

/// 进入 [TryOnPage]：当前推荐套衣物 + 模特性别（`male` / `female`）。
@immutable
class TryOnRouteArgs {
  const TryOnRouteArgs({
    required this.garments,
    this.modelGender = 'female',
    this.outfitHistoryId,
  });

  final List<Garment> garments;
  /// 与 Coze 工作流 `model_gender` 一致。
  final String modelGender;
  /// 非空且试穿成功时回写 [OutfitHistoryRepository.updateVirtualTryonUrl]。
  final String? outfitHistoryId;
}

/// 进入 [OutfitDetailPage]：列表已解析的 [OutfitHistoryRow] 与有序衣物。
@immutable
class OutfitDetailRouteArgs {
  const OutfitDetailRouteArgs({
    required this.row,
    required this.garmentsOrdered,
  });

  final OutfitHistoryRow row;
  final List<Garment> garmentsOrdered;
}

/// 进入编辑穿搭页；保存成功后 [Navigator.pop] 携带更新后的 [OutfitHistoryRow]。
@immutable
class OutfitEditRouteArgs {
  const OutfitEditRouteArgs({required this.row});

  final OutfitHistoryRow row;
}
