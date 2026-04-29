import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/cache/user_managed_cache.dart';
import '../../core/router/app_routes.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/garment.dart';
import '../../data/models/outfit_history_row.dart';
import '../../data/models/outfit_recommendation_result.dart';
import '../../shared/mock/mock_data.dart' show matchingScenes;
import '../../shared/widgets/garment_signed_image.dart';
import '../../shared/widgets/outfit_tryon_signed_image.dart';
import '../../shared/widgets/fitgenie_ui.dart';

String iconForGarmentCategory(String? category) {
  switch (category) {
    case '衣服':
      return '👔';
    case '裤子':
      return '👖';
    case '外套':
      return '🧥';
    case '鞋子':
      return '👞';
    case '包':
      return '👜';
    case '配饰':
      return '💍';
    default:
      return '👔';
  }
}

/// 无虚拟试穿缩略图排序：上区 衣服、外套（同层时左/右）；下区 裤子、鞋、配饰/包（同层时 裤→鞋→包/配饰）。
List<Garment> sortGarmentsForOutfitHero(List<Garment> garments) {
  final Map<String, int> origIndex = <String, int>{
    for (int i = 0; i < garments.length; i++) garments[i].id: i,
  };
  int rank(String category) {
    switch (category) {
      case '衣服':
        return 0;
      case '外套':
        return 1;
      case '裤子':
        return 10;
      case '鞋子':
        return 11;
      case '包':
        return 12;
      case '配饰':
        return 13;
      default:
        return 20;
    }
  }

  final List<Garment> out = List<Garment>.from(garments);
  out.sort((Garment a, Garment b) {
    final int c = rank(a.category).compareTo(rank(b.category));
    if (c != 0) {
      return c;
    }
    return (origIndex[a.id] ?? 0).compareTo(origIndex[b.id] ?? 0);
  });
  return out;
}

/// 虚拟试穿图或衣物横条（穿搭库卡片顶图 / 穿搭详情顶卡）。
class OutfitRecordHero extends StatelessWidget {
  const OutfitRecordHero({
    super.key,
    required this.row,
    required this.garmentsOrdered,
    this.onGarmentTap,
  });

  final OutfitHistoryRow row;
  final List<Garment> garmentsOrdered;
  final void Function(Garment g)? onGarmentTap;

  @override
  Widget build(BuildContext context) {
    final String? storagePath = row.virtualTryonStoragePath?.trim();
    if (storagePath != null &&
        storagePath.isNotEmpty &&
        SupabaseCredentials.isConfigured) {
      return OutfitTryonSignedImage(
        storagePath: storagePath,
        fit: BoxFit.contain,
        borderRadius: BorderRadius.circular(12),
        aspectRatio: 1,
      );
    }
    final String? vUrl = row.virtualTryonImageUrl?.trim();
    if (vUrl != null && vUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: 1,
          child: ColoredBox(
            color: AppTheme.gray2,
            child: SizedBox.expand(
              child: CachedNetworkImage(
                imageUrl: vUrl,
                cacheKey: 'outfit-vtry-url:${row.id}',
                cacheManager: FitgenieImageCache.manager,
                fit: BoxFit.contain,
                placeholder: (_, _) => Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.brand,
                    ),
                  ),
                ),
                errorWidget: (_, _, _) => Center(
                  child: Text(row.emoji, style: const TextStyle(fontSize: 36)),
                ),
              ),
            ),
          ),
        ),
      );
    }
    if (garmentsOrdered.isNotEmpty) {
      final List<Garment> sorted =
          sortGarmentsForOutfitHero(garmentsOrdered);
      final List<Garment> shown =
          sorted.length > 4 ? sorted.sublist(0, 4) : sorted;
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: 1,
          child: ColoredBox(
            color: AppTheme.gray2,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: _GarmentOnlyHeroLayout(
                garments: shown,
                onGarmentTap: onGarmentTap,
              ),
            ),
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        color: AppTheme.gray2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(row.emoji, style: const TextStyle(fontSize: 40)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              row.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppTheme.gray10,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 无虚拟试穿时：与试穿卡片同高（外层 1:1），1～4 件衣物按规则排布，无文字标签。
class _GarmentOnlyHeroLayout extends StatelessWidget {
  const _GarmentOnlyHeroLayout({
    required this.garments,
    this.onGarmentTap,
  });

  final List<Garment> garments;
  final void Function(Garment g)? onGarmentTap;

  static const double _kGap = 6;

  VoidCallback? _tapFor(int i) {
    if (onGarmentTap == null || i < 0 || i >= garments.length) {
      return null;
    }
    final Garment g = garments[i];
    return () => onGarmentTap!(g);
  }

  @override
  Widget build(BuildContext context) {
    switch (garments.length) {
      case 1:
        return Center(
          child: _HeroGarmentThumb(
            garment: garments[0],
            edgeRatio: 0.68,
            onTap: _tapFor(0),
          ),
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Center(
                child: _HeroGarmentThumb(
                  garment: garments[0],
                  edgeRatio: 0.88,
                  onTap: _tapFor(0),
                ),
              ),
            ),
            const SizedBox(height: _kGap),
            Expanded(
              child: Center(
                child: _HeroGarmentThumb(
                  garment: garments[1],
                  edgeRatio: 0.88,
                  onTap: _tapFor(1),
                ),
              ),
            ),
          ],
        );
      case 3:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: Center(
                      child: _HeroGarmentThumb(
                        garment: garments[0],
                        edgeRatio: 0.9,
                        onTap: _tapFor(0),
                      ),
                    ),
                  ),
                  const SizedBox(height: _kGap),
                  Expanded(
                    child: Center(
                      child: _HeroGarmentThumb(
                        garment: garments[1],
                        edgeRatio: 0.9,
                        onTap: _tapFor(1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: _kGap),
            Expanded(
              child: Center(
                child: _HeroGarmentThumb(
                  garment: garments[2],
                  edgeRatio: 0.9,
                  onTap: _tapFor(2),
                ),
              ),
            ),
          ],
        );
      case 4:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: Center(
                      child: _HeroGarmentThumb(
                        garment: garments[0],
                        edgeRatio: 0.9,
                        onTap: _tapFor(0),
                      ),
                    ),
                  ),
                  const SizedBox(width: _kGap),
                  Expanded(
                    child: Center(
                      child: _HeroGarmentThumb(
                        garment: garments[1],
                        edgeRatio: 0.9,
                        onTap: _tapFor(1),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: _kGap),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: Center(
                      child: _HeroGarmentThumb(
                        garment: garments[2],
                        edgeRatio: 0.9,
                        onTap: _tapFor(2),
                      ),
                    ),
                  ),
                  const SizedBox(width: _kGap),
                  Expanded(
                    child: Center(
                      child: _HeroGarmentThumb(
                        garment: garments[3],
                        edgeRatio: 0.9,
                        onTap: _tapFor(3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _HeroGarmentThumb extends StatelessWidget {
  const _HeroGarmentThumb({
    required this.garment,
    this.onTap,
    this.edgeRatio = 0.88,
  });

  final Garment garment;
  final VoidCallback? onTap;
  final double edgeRatio;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final double side = (math.min(c.maxWidth, c.maxHeight) * edgeRatio)
            .clamp(20.0, 400.0);
        return _HeroGarmentThumbSized(
          garment: garment,
          size: side,
          onTap: onTap,
        );
      },
    );
  }
}

class _HeroGarmentThumbSized extends StatelessWidget {
  const _HeroGarmentThumbSized({
    required this.garment,
    required this.size,
    this.onTap,
  });

  final Garment garment;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String? path = garment.listDisplayImagePath?.trim();
    final bool usePhoto = path != null &&
        path.isNotEmpty &&
        SupabaseCredentials.isConfigured;
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    final int memW = (size * dpr * 1.5).round().clamp(120, 800);

    final Widget square = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: usePhoto
          ? GarmentSignedImage(
              imagePath: path,
              fit: BoxFit.contain,
              alignment: Alignment.center,
              memCacheWidth: memW,
              filterQuality: FilterQuality.high,
            )
          : Center(
              child: Text(
                iconForGarmentCategory(garment.category),
                style: const TextStyle(fontSize: 30),
              ),
            ),
    );

    if (onTap == null) {
      return square;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: square,
      ),
    );
  }
}

class _OutfitTagSpec {
  const _OutfitTagSpec({required this.label, this.useSuccess = false});
  final String label;
  final bool useSuccess;
}

double _estimateTagChipWidth(String text) {
  final TextPainter tp = TextPainter(
    text: TextSpan(
      text: text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout();
  return tp.width + 22;
}

class _TwoRowTagPack {
  _TwoRowTagPack({
    required this.row1,
    required this.row2,
    required this.hidden,
  });

  final List<_OutfitTagSpec> row1;
  final List<_OutfitTagSpec> row2;
  final List<_OutfitTagSpec> hidden;

  static const double kSpacing = 6;
  static const double kArrowSlot = 30;

  static _TwoRowTagPack compute(List<_OutfitTagSpec> specs, double maxWidth) {
    if (specs.isEmpty) {
      return _TwoRowTagPack(
        row1: <_OutfitTagSpec>[],
        row2: <_OutfitTagSpec>[],
        hidden: <_OutfitTagSpec>[],
      );
    }
    double w(_OutfitTagSpec s) => _estimateTagChipWidth(s.label);

    final List<_OutfitTagSpec> row1 = <_OutfitTagSpec>[];
    double x = 0;
    int i = 0;
    while (i < specs.length) {
      final _OutfitTagSpec s = specs[i];
      final double ww = w(s);
      final double add = row1.isEmpty ? ww : kSpacing + ww;
      if (x + add <= maxWidth) {
        row1.add(s);
        x += add;
        i++;
      } else {
        break;
      }
    }
    if (i >= specs.length) {
      return _TwoRowTagPack(
        row1: row1,
        row2: <_OutfitTagSpec>[],
        hidden: <_OutfitTagSpec>[],
      );
    }

    final List<_OutfitTagSpec> rest = specs.sublist(i);

    List<_OutfitTagSpec> tryRow2(double limit) {
      final List<_OutfitTagSpec> r2 = <_OutfitTagSpec>[];
      x = 0;
      int j = 0;
      while (j < rest.length) {
        final _OutfitTagSpec s = rest[j];
        final double ww = w(s);
        final double add = r2.isEmpty ? ww : kSpacing + ww;
        if (x + add <= limit) {
          r2.add(s);
          x += add;
          j++;
        } else {
          break;
        }
      }
      return r2;
    }

    List<_OutfitTagSpec> row2 = tryRow2(maxWidth);
    List<_OutfitTagSpec> hidden = rest.sublist(row2.length);
    if (hidden.isEmpty) {
      return _TwoRowTagPack(row1: row1, row2: row2, hidden: hidden);
    }
    row2 = tryRow2(maxWidth - kArrowSlot);
    hidden = rest.sublist(row2.length);
    return _TwoRowTagPack(row1: row1, row2: row2, hidden: hidden);
  }
}

Widget _tdTagFromSpec(_OutfitTagSpec s) {
  return TDTag(
    s.label,
    theme: s.useSuccess ? TDTagTheme.success : TDTagTheme.primary,
    isLight: true,
    shape: TDTagShape.round,
  );
}

/// 标签默认两行；溢出时第二行右侧向下箭头，点击后在卡片内展开为与普通行一致的 [Wrap]（无浮层、无独立白底）。
class _ExpandableOutfitTagBar extends StatefulWidget {
  const _ExpandableOutfitTagBar({required this.specs});

  final List<_OutfitTagSpec> specs;

  @override
  State<_ExpandableOutfitTagBar> createState() =>
      _ExpandableOutfitTagBarState();
}

class _ExpandableOutfitTagBarState extends State<_ExpandableOutfitTagBar> {
  double _lastMaxWidth = 0;
  bool _expanded = false;

  void _toggleExpanded() {
    final _TwoRowTagPack pack =
        _TwoRowTagPack.compute(widget.specs, _lastMaxWidth);
    if (pack.hidden.isEmpty) {
      return;
    }
    setState(() => _expanded = !_expanded);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.specs.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        _lastMaxWidth = c.maxWidth;
        final _TwoRowTagPack pack =
            _TwoRowTagPack.compute(widget.specs, c.maxWidth);
        final bool hasHidden = pack.hidden.isNotEmpty;

        final Widget arrow = Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _toggleExpanded,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                _expanded
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: AppTheme.brand,
              ),
            ),
          ),
        );

        Widget row1Widget = Wrap(
          spacing: _TwoRowTagPack.kSpacing,
          runSpacing: 4,
          children: pack.row1.map(_tdTagFromSpec).toList(),
        );

        if (pack.row2.isEmpty && hasHidden) {
          row1Widget = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: row1Widget),
              arrow,
            ],
          );
        }

        Widget? row2Widget;
        if (pack.row2.isNotEmpty) {
          row2Widget = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: _TwoRowTagPack.kSpacing,
                  runSpacing: 4,
                  children: pack.row2.map(_tdTagFromSpec).toList(),
                ),
              ),
              if (hasHidden) arrow,
            ],
          );
        }

        final Widget col = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            row1Widget,
            if (row2Widget != null) ...<Widget>[
              const SizedBox(height: 4),
              row2Widget,
            ],
            if (_expanded && hasHidden) ...<Widget>[
              const SizedBox(height: 4),
              Wrap(
                spacing: _TwoRowTagPack.kSpacing,
                runSpacing: 4,
                children: pack.hidden.map(_tdTagFromSpec).toList(),
              ),
            ],
          ],
        );

        return col;
      },
    );
  }
}

/// 筛选用：优先 [OutfitMeta.memberLabel]；否则仅当所有相关衣物共用同一成员标签时返回该标签。
String? outfitRecordPrimaryOwnerLabel(
  OutfitHistoryRow row,
  List<Garment> garmentsOrdered,
) {
  final String? meta = row.outfitMeta?.memberLabel?.trim();
  if (meta != null && meta.isNotEmpty) {
    return meta;
  }
  final Set<String> uniq = <String>{};
  for (final Garment g in garmentsOrdered) {
    for (final String raw in g.memberLabels) {
      final String t = raw.trim();
      if (t.isNotEmpty) {
        uniq.add(t);
      }
    }
  }
  if (uniq.length == 1) {
    return uniq.first;
  }
  return null;
}

/// 卡片底部「归属人」一行：与 [outfitRecordPrimaryOwnerLabel] 一致时即该字符串；
/// 多种成员标签时并列展示；无则「未标注」。
String outfitRecordOwnerDisplayLine(
  OutfitHistoryRow row,
  List<Garment> garmentsOrdered,
) {
  final String? meta = row.outfitMeta?.memberLabel?.trim();
  if (meta != null && meta.isNotEmpty) {
    return meta;
  }
  final Set<String> uniq = <String>{};
  for (final Garment g in garmentsOrdered) {
    for (final String raw in g.memberLabels) {
      final String t = raw.trim();
      if (t.isNotEmpty) {
        uniq.add(t);
      }
    }
  }
  if (uniq.isEmpty) {
    return '未标注';
  }
  final List<String> sorted = uniq.toList()..sort();
  if (sorted.length == 1) {
    return sorted.first;
  }
  if (sorted.length <= 3) {
    return sorted.join('、');
  }
  return '${sorted.take(2).join('、')} 等${sorted.length}人';
}

List<_OutfitTagSpec> _collectOutfitTagSpecs({
  required OutfitHistoryRow row,
  required List<Garment> garmentsOrdered,
  int maxTotal = 48,
}) {
  final List<_OutfitTagSpec> specs = <_OutfitTagSpec>[];
  void addLabel(String raw, {bool success = false}) {
    final String t = raw.trim();
    if (t.isEmpty || specs.length >= maxTotal) {
      return;
    }
    specs.add(_OutfitTagSpec(label: t, useSuccess: success));
  }

  final OutfitMeta? meta = row.outfitMeta;
  if (meta != null) {
    int styleCount = 0;
    for (final String s in meta.outfitStyles) {
      final String t = s.trim();
      if (t.isEmpty || !matchingScenes.contains(t)) {
        continue;
      }
      addLabel(t);
      styleCount++;
      if (styleCount >= 2) {
        break;
      }
    }
    for (final Garment g in garmentsOrdered) {
      List<String> mt = <String>[];
      for (final OutfitMetaItem it in meta.items) {
        if (it.garmentId == g.id) {
          mt = it.garmentTypeTags;
          break;
        }
      }
      if (mt.isEmpty) {
        mt = g.garmentTypeTags;
      }
      for (final String t in mt) {
        addLabel(t);
      }
      for (final String t in g.keyAttributes) {
        addLabel(t, success: true);
      }
    }
  } else {
    for (final Garment g in garmentsOrdered) {
      for (final String t in g.garmentTypeTags) {
        addLabel(t);
      }
      for (final String t in g.keyAttributes) {
        addLabel(t, success: true);
      }
    }
  }
  return specs;
}

class OutfitRecordCard extends StatelessWidget {
  const OutfitRecordCard({
    super.key,
    required this.row,
    required this.garmentsOrdered,
  });

  final OutfitHistoryRow row;
  /// 与 [row.garmentIds] 顺序一致；缺件跳过，仅展示能拉到的衣物。
  final List<Garment> garmentsOrdered;

  @override
  Widget build(BuildContext context) {
    final List<_OutfitTagSpec> tagSpecs = _collectOutfitTagSpecs(
      row: row,
      garmentsOrdered: garmentsOrdered,
    );
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          OutfitRecordHero(
            row: row,
            garmentsOrdered: garmentsOrdered,
            onGarmentTap: (Garment g) {
              Navigator.of(context).pushNamed(
                AppRoutes.clothesDetail,
                arguments:
                    ClothesDetailRouteArgs(id: g.id, listSnapshot: g),
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            row.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          if (tagSpecs.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            _ExpandableOutfitTagBar(specs: tagSpecs),
          ],
          const SizedBox(height: 6),
          Text(
            outfitRecordOwnerDisplayLine(row, garmentsOrdered),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTheme.gray7,
            ),
          ),
        ],
      ),
    );
  }
}
