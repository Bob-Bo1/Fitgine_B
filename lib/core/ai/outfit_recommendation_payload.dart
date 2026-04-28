import '../../data/models/app_profile.dart';
import '../../data/models/garment.dart';
import '../../data/models/weather_snapshot.dart';

const int kOutfitPayloadSchemaVersion = 1;
const int kOutfitWardrobeMaxItems = 80;

/// 组装可扩展的单一 `payload` 对象，供 [CozeOutfitRecommendationService] 以 `{ "payload": ... }` 发出。
class OutfitRecommendationPayload {
  const OutfitRecommendationPayload._();

  /// [city] 为 `WeatherCityStore.getSelectedCity()` 结果；[weather] 可为空，仍发出其余字段。
  ///
  /// [scenes] 为多选场景时全部候选项；[scene] 仍为工作流主键（通常取 [scenes] 排序后首项）。
  /// [outfitDate]、[lockedGarmentIdsByCategory]、[memberLabel]（`member_label`）供工作流扩展消费；旧工作流可忽略。
  /// [memberLabel] 写入 `member_label`，供工作流区分归属人（与衣橱成员展示名一致）。
  static Map<String, Object?> build({
    required String userId,
    required String scene,
    required Set<String> slotCategories,
    required Set<String> filterLabels,
    required List<Garment> wardrobe,
    AppProfile? profile,
    WeatherSnapshot? weather,
    String? city,
    List<String>? scenes,
    DateTime? outfitDate,
    Map<String, List<String>>? lockedGarmentIdsByCategory,
    String? memberLabel,
  }) {
    final List<Map<String, Object?>> items = <Map<String, Object?>>[];
    final int n = wardrobe.length > kOutfitWardrobeMaxItems
        ? kOutfitWardrobeMaxItems
        : wardrobe.length;
    for (int i = 0; i < n; i++) {
      items.add(_wardrobeItem(wardrobe[i]));
    }
    final Map<String, Object?> out = <String, Object?>{
      'schema_version': kOutfitPayloadSchemaVersion,
      'user_id': userId,
      'scene': scene,
      'slot_categories': slotCategories.toList()..sort(),
      'filters': filterLabels.toList()..sort(),
      'wardrobe': items,
    };
    if (city != null && city.trim().isNotEmpty) {
      out['city'] = city.trim();
    }
    if (scenes != null && scenes.isNotEmpty) {
      final List<String> sorted = <String>[...scenes]..sort();
      out['scenes'] = sorted;
    }
    if (outfitDate != null) {
      out['outfit_date'] = outfitDate.toIso8601String().split('T').first;
    }
    if (lockedGarmentIdsByCategory != null && lockedGarmentIdsByCategory.isNotEmpty) {
      final Map<String, Object?> m = <String, Object?>{};
      for (final MapEntry<String, List<String>> e
          in lockedGarmentIdsByCategory.entries) {
        if (e.value.isNotEmpty) {
          m[e.key] = e.value;
        }
      }
      if (m.isNotEmpty) {
        out['locked_garment_ids_by_category'] = m;
      }
    }
    final String? ml = memberLabel?.trim();
    if (ml != null && ml.isNotEmpty) {
      out['member_label'] = ml;
    }
    if (profile != null) {
      out['user_profile'] = <String, Object?>{
        'id': profile.id,
        if (profile.displayName != null && profile.displayName!.trim().isNotEmpty)
          'display_name': profile.displayName,
        if (profile.heightCm != null && profile.heightCm!.trim().isNotEmpty)
          'height_cm': profile.heightCm,
        if (profile.weightKg != null && profile.weightKg!.trim().isNotEmpty)
          'weight_kg': profile.weightKg,
        if (profile.editPermission != null && profile.editPermission!.trim().isNotEmpty)
          'edit_permission': profile.editPermission,
      };
    }
    if (weather != null) {
      final Map<String, Object?> w = <String, Object?>{
        'location_label': weather.locationLabel,
        'current_temp_c': weather.currentTempC,
        'condition_text': weather.conditionText,
        'condition_emoji': weather.conditionEmoji,
        'humidity_percent': weather.humidityPercent,
        'wind_text': weather.windText,
        'temperature_for_ai': weather.temperatureForAi ?? weather.currentTempC,
        'weather_summary_for_ai': weather.weatherSummaryForAi,
        'insight_text': weather.insightText,
        'daily': weather.daily
            .map(
              (WeatherDailyItem e) => <String, Object?>{
                'day_label': e.dayLabel,
                'icon_emoji': e.iconEmoji,
                'temp_range_text': e.tempRangeText,
              },
            )
            .toList(),
      };
      w.removeWhere((String k, Object? v) => v == null);
      out['weather_detail'] = w;
      final Map<String, Object?> rw =
          Map<String, Object?>.from(weather.recommendationWorkflowInputs(scene));
      rw.removeWhere((String k, Object? v) => v == null);
      out['recommendation_inputs'] = rw;
    }
    return out;
  }

  static Map<String, Object?> _wardrobeItem(Garment g) {
    final Map<String, Object?> m = Map<String, Object?>.from(g.toJson());
    m.remove('image_path');
    m.remove('image_path_master');
    m.remove('image_path_thumb');
    return m;
  }
}
