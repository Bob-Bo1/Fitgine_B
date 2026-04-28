import 'package:flutter/material.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/garment.dart';
import '../../data/models/outfit_history_row.dart';
import '../../shared/mock/mock_data.dart' show matchingScenes;
import '../../shared/widgets/fitgenie_ui.dart';
import '../../shared/widgets/garment_signed_image.dart';
import 'outfit_meta_detail_panel.dart';
import 'outfit_record_card.dart';
import 'outfit_route_args.dart';

class OutfitDetailPage extends StatefulWidget {
  const OutfitDetailPage({super.key, this.routeArgs});

  final OutfitDetailRouteArgs? routeArgs;

  @override
  State<OutfitDetailPage> createState() => _OutfitDetailPageState();
}

class _OutfitDetailPageState extends State<OutfitDetailPage> {
  static const int _kCoordThumbMemCacheWidth = 540;

  static const SliverGridDelegate _kCoordGridDelegate =
      SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 0.66,
  );

  OutfitHistoryRow? _row;
  List<Garment> _garments = const <Garment>[];

  @override
  void initState() {
    super.initState();
    final OutfitDetailRouteArgs? args = widget.routeArgs;
    if (args != null) {
      _row = args.row;
      _garments = List<Garment>.from(args.garmentsOrdered);
    }
  }

  static String _memberLine(OutfitHistoryRow row, List<Garment> garments) {
    final String? m = row.outfitMeta?.memberLabel?.trim();
    if (m != null && m.isNotEmpty) {
      return m;
    }
    for (final Garment g in garments) {
      if (g.memberLabels.isNotEmpty) {
        return g.memberLabels.join('、');
      }
    }
    return '—';
  }

  Future<void> _openEdit(BuildContext context) async {
    final OutfitHistoryRow? r = _row;
    if (r == null) {
      return;
    }
    final Object? res = await Navigator.of(context).pushNamed(
      AppRoutes.outfitEdit,
      arguments: OutfitEditRouteArgs(row: r),
    );
    if (res is OutfitHistoryRow && mounted) {
      setState(() => _row = res);
    }
  }

  Widget _coordinationTagChips(Garment g) {
    final List<String> types = g.garmentTypeTags;
    final List<String> keys = g.keyAttributes;
    if (types.isEmpty && keys.isEmpty) {
      return const SizedBox.shrink();
    }
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: <Widget>[
        for (final String t in types)
          TDTag(
            t,
            theme: TDTagTheme.primary,
            isLight: true,
            shape: TDTagShape.round,
          ),
        for (final String t in keys)
          TDTag(
            t,
            theme: TDTagTheme.success,
            isLight: true,
            shape: TDTagShape.round,
          ),
      ],
    );
  }

  Widget _coordinationCell(BuildContext context, Garment g) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          Navigator.of(context).pushNamed(
            AppRoutes.clothesDetail,
            arguments: ClothesDetailRouteArgs(id: g.id, listSnapshot: g),
          );
        },
        child: SurfaceCard(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ColoredBox(
                    color: Colors.white,
                    child: SizedBox.expand(
                      child: GarmentSignedImage(
                        imagePath: g.listDisplayImagePath,
                        fit: BoxFit.contain,
                        alignment: Alignment.center,
                        memCacheWidth: _kCoordThumbMemCacheWidth,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                g.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.gray10,
                ),
              ),
              const SizedBox(height: 4),
              _coordinationTagChips(g),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final OutfitHistoryRow? row = _row;
    if (row == null) {
      return FitGeniePageScaffold(
        title: '穿搭详情',
        showBack: true,
        body: const Center(
          child: Text('暂无数据', style: TextStyle(color: AppTheme.gray7)),
        ),
      );
    }
    final List<Garment> garments = _garments;
    final String sceneFallback =
        row.scene ?? matchingScenes.first;

    return FitGeniePageScaffold(
      title: '穿搭详情',
      showBack: true,
      rightText: '编辑',
      onRightTap: () => _openEdit(context),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SurfaceCard(
              padding: const EdgeInsets.all(20),
              child: OutfitRecordHero(
                row: row,
                garmentsOrdered: garments,
                onGarmentTap: (Garment g) {
                  Navigator.of(context).pushNamed(
                    AppRoutes.clothesDetail,
                    arguments:
                        ClothesDetailRouteArgs(id: g.id, listSnapshot: g),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            OutfitMetaDetailPanel(
              outfitMeta: row.outfitMeta,
              garments: garments,
              sceneFallback: sceneFallback,
              memberLine: _memberLine(row, garments),
              withTopInset: false,
            ),
            if (garments.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              const Text(
                '搭配衣物',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.gray10,
                ),
              ),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: _kCoordGridDelegate,
                itemCount: garments.length,
                itemBuilder: (BuildContext context, int index) {
                  return _coordinationCell(context, garments[index]);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
