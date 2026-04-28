import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/router/app_routes.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/garment.dart';
import '../../data/models/outfit_history_row.dart';
import '../../data/repositories/garment_repository.dart';
import '../../data/repositories/outfit_history_repository.dart';
import '../../shared/mock/mock_data.dart' show matchingScenes;
import 'outfit_record_card.dart';
import 'outfit_route_args.dart';

/// Tab + 列表 + 批量衣物：穿搭库（[savedOnly]=true）或历史穿搭（false）。
class OutfitRecordTabbedList extends StatefulWidget {
  const OutfitRecordTabbedList({super.key, required this.savedOnly});

  final bool savedOnly;

  @override
  State<OutfitRecordTabbedList> createState() => _OutfitRecordTabbedListState();
}

class _OutfitRecordTabbedListState extends State<OutfitRecordTabbedList>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final OutfitHistoryRepository _repo = OutfitHistoryRepository();
  final GarmentRepository _garmentRepo = GarmentRepository();

  List<OutfitHistoryRow> _rows = <OutfitHistoryRow>[];
  Map<String, Garment> _garmentById = <String, Garment>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 1 + matchingScenes.length,
      vsync: this,
    );
    unawaited(_load());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!SupabaseCredentials.isConfigured ||
        Supabase.instance.client.auth.currentUser == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _rows = <OutfitHistoryRow>[];
          _garmentById = <String, Garment>{};
        });
      }
      return;
    }
    if (mounted) {
      setState(() => _loading = true);
    }
    final int i = _tabController.index;
    final String? sceneFilter = i == 0 ? null : matchingScenes[i - 1];
    try {
      final List<OutfitHistoryRow> list = widget.savedOnly
          ? await _repo.listForLibrary(scene: sceneFilter)
          : await _repo.listForHistory(scene: sceneFilter);
      final Set<String> idSet = <String>{};
      for (final OutfitHistoryRow r in list) {
        for (final String gid in r.garmentIds) {
          final String t = gid.trim();
          if (t.isNotEmpty) {
            idSet.add(t);
          }
        }
      }
      final List<Garment> garments =
          await _garmentRepo.listByIds(idSet.toList());
      final Map<String, Garment> byId = <String, Garment>{
        for (final Garment g in garments) g.id: g,
      };
      if (!mounted) {
        return;
      }
      setState(() {
        _rows = list;
        _garmentById = byId;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _rows = <OutfitHistoryRow>[];
          _garmentById = <String, Garment>{};
          _loading = false;
        });
      }
    }
  }

  void _onSceneTabTapped(int index) {
    unawaited(_load());
  }

  String get _emptyMessage {
    if (widget.savedOnly) {
      return _tabController.index == 0
          ? '暂无保存的穿搭'
          : '该场景下暂无保存的穿搭';
    }
    return _tabController.index == 0 ? '暂无历史穿搭' : '该场景下暂无历史记录';
  }

  List<Garment> _orderedGarments(OutfitHistoryRow r) {
    final List<Garment> out = <Garment>[];
    for (final String id in r.garmentIds) {
      final Garment? g = _garmentById[id.trim()];
      if (g != null) {
        out.add(g);
      }
    }
    return out;
  }

  static const double _kOutfitGridGap = 10;

  Widget _buildOutfitMasonryGrid() {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double itemW =
              (constraints.maxWidth - _kOutfitGridGap) * 0.5;
          return Wrap(
            spacing: _kOutfitGridGap,
            runSpacing: _kOutfitGridGap,
            children: <Widget>[
              for (final OutfitHistoryRow r in _rows)
                SizedBox(
                  width: itemW,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.of(context).pushNamed(
                          AppRoutes.outfitDetail,
                          arguments: OutfitDetailRouteArgs(
                            row: r,
                            garmentsOrdered: _orderedGarments(r),
                          ),
                        );
                      },
                      child: OutfitRecordCard(
                        row: r,
                        garmentsOrdered: _orderedGarments(r),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Tab> tabs = <Tab>[
      const Tab(text: '全部'),
      ...matchingScenes.map((String s) => Tab(text: s)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Material(
          color: Colors.white,
          child: TabBar(
            controller: _tabController,
            onTap: _onSceneTabTapped,
            isScrollable: true,
            labelColor: AppTheme.brand,
            unselectedLabelColor: AppTheme.gray7,
            indicatorColor: AppTheme.brand,
            dividerColor: Colors.transparent,
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
            unselectedLabelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            tabs: tabs,
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppTheme.brand,
            onRefresh: _load,
            child: _loading
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const <Widget>[
                      SizedBox(height: 120),
                      Center(
                        child:
                            CircularProgressIndicator(color: AppTheme.brand),
                      ),
                    ],
                  )
                : _rows.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: <Widget>[
                          const SizedBox(height: 80),
                          Center(
                            child: Text(
                              _emptyMessage,
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppTheme.gray7,
                              ),
                            ),
                          ),
                        ],
                      )
                    : _buildOutfitMasonryGrid(),
          ),
        ),
      ],
    );
  }
}
