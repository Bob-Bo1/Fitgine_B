import 'dart:collection' show LinkedHashSet;

import 'package:flutter/material.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/garment.dart';
import '../../data/models/outfit_recommendation_result.dart';
import '../../shared/mock/mock_data.dart' show matchingScenes;
import '../../shared/widgets/fitgenie_ui.dart';

/// 与「智能穿搭」结果卡一致的属性区：左列场景+温暖度，右列归属人+衣物类型。
class OutfitMetaDetailPanel extends StatelessWidget {
  const OutfitMetaDetailPanel({
    super.key,
    required this.outfitMeta,
    required this.garments,
    required this.sceneFallback,
    required this.memberLine,
    this.withTopInset = true,
  });

  final OutfitMeta? outfitMeta;
  final List<Garment> garments;
  /// 无推断场景时的回退（如 `outfit_history.scene` 或主场景）。
  final String sceneFallback;
  final String memberLine;
  /// 为 false 时不再包一层 [Padding]（例如详情页外层已有 [SurfaceCard] 间距）。
  final bool withTopInset;

  @override
  Widget build(BuildContext context) {
    if (outfitMeta == null && garments.isEmpty) {
      return const SizedBox.shrink();
    }
    final String sceneLine = garments.isNotEmpty
        ? outfitSceneDisplayLine(
            meta: outfitMeta,
            garments: garments,
            sceneFallback: sceneFallback,
          )
        : sceneFallback;
    final String warmthVal = outfitMeta?.warmthLabel?.trim().isNotEmpty == true
        ? outfitMeta!.warmthLabel!.trim()
        : '—';
    final String? warmthExtra = outfitMeta?.warmthSummary?.trim();
    final List<String> typeTags =
        outfitTypeTagsFlatOrdered(outfitMeta, garments);

    final Widget inner = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.gray3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    LabeledValue(
                      label: '场景',
                      value: sceneLine.isEmpty ? '—' : sceneLine,
                      icon: '🎭',
                    ),
                    const SizedBox(height: 16),
                    LabeledValue(
                      label: '温暖度',
                      value: warmthVal,
                      icon: '🌡️',
                    ),
                    if (warmthExtra != null && warmthExtra.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        warmthExtra,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.gray7,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    LabeledValue(
                      label: '归属人',
                      value: memberLine.isEmpty ? '—' : memberLine,
                      icon: '👤',
                    ),
                    if (typeTags.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 16),
                      const Text(
                        '衣物类型',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppTheme.gray7,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: typeTags
                            .map(
                              (String t) => TDTag(
                                t,
                                theme: TDTagTheme.primary,
                                isLight: true,
                                shape: TDTagShape.round,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (!withTopInset) {
      return inner;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: inner,
    );
  }
}

/// 优先 `outfit_meta.outfit_styles`，再衣物 `styles`，再 `meta.scenes`，最后 [sceneFallback]。
String outfitSceneDisplayLine({
  required OutfitMeta? meta,
  required List<Garment> garments,
  required String sceneFallback,
}) {
  if (meta != null && meta.outfitStyles.isNotEmpty) {
    final List<String> fromWorkflow = <String>[];
    for (final String s in meta.outfitStyles) {
      final String t = s.trim();
      if (matchingScenes.contains(t) && !fromWorkflow.contains(t)) {
        fromWorkflow.add(t);
      }
      if (fromWorkflow.length >= 2) {
        break;
      }
    }
    if (fromWorkflow.isNotEmpty) {
      return fromWorkflow.join('、');
    }
  }
  final LinkedHashSet<String> picked = LinkedHashSet<String>();
  for (final Garment g in garments) {
    for (final String s in g.styles) {
      final String t = s.trim();
      if (matchingScenes.contains(t)) {
        picked.add(t);
        if (picked.length >= 2) {
          return picked.join('、');
        }
      }
    }
  }
  if (picked.isNotEmpty) {
    return picked.join('、');
  }
  if (meta != null && meta.scenes.isNotEmpty) {
    final List<String> m = <String>[];
    for (final String s in meta.scenes) {
      final String t = s.trim();
      if (matchingScenes.contains(t) && !m.contains(t)) {
        m.add(t);
      }
      if (m.length >= 2) {
        break;
      }
    }
    if (m.isNotEmpty) {
      return m.join('、');
    }
  }
  return sceneFallback;
}

List<String> outfitTypeTagsFlatOrdered(
  OutfitMeta? meta,
  List<Garment> garments,
) {
  final List<String> out = <String>[];
  for (final Garment g in garments) {
    List<String> tags = <String>[];
    if (meta != null) {
      for (final OutfitMetaItem it in meta.items) {
        if (it.garmentId == g.id) {
          tags = it.garmentTypeTags;
          break;
        }
      }
    }
    if (tags.isEmpty) {
      tags = g.garmentTypeTags;
    }
    for (final String t in tags) {
      final String s = t.trim();
      if (s.isNotEmpty) {
        out.add(s);
      }
    }
  }
  return out;
}
