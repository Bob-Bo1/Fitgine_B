import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/ai/coze_outfit_recommendation_service.dart';
import '../../core/ai/outfit_recommendation_credentials.dart';
import '../../core/ai/outfit_recommendation_payload.dart';
import '../../core/router/app_routes.dart';
import '../../core/wardrobe/garment_constants.dart';
import '../../core/wardrobe/outfit_slot_store.dart';
import '../../core/weather/weather_city_store.dart';
import '../../core/weather/weather_snapshot_cache.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/garment.dart';
import '../../data/models/outfit_history_row.dart';
import '../../data/models/outfit_recommendation_result.dart';
import '../../data/models/weather_snapshot.dart';
import '../../data/repositories/garment_repository.dart';
import '../../data/repositories/outfit_history_repository.dart';
import '../../data/repositories/profile_repository.dart';
import '../../shared/mock/mock_data.dart';
import '../../shared/widgets/fitgenie_ui.dart';
import '../../shared/widgets/garment_signed_image.dart';
import 'outfit_route_args.dart';
import 'outfit_wardrobe_filter.dart';

class MatchingCreatePage extends StatefulWidget {
  const MatchingCreatePage({super.key, this.routeArgs});

  final MatchingCreateRouteArgs? routeArgs;

  @override
  State<MatchingCreatePage> createState() => _MatchingCreatePageState();
}

class _MatchingCreatePageState extends State<MatchingCreatePage> {
  String _scene = matchingScenes.first;
  final Set<String> _selectedFilters = <String>{};
  late String _reason = outfitSceneCopy[_scene]!.reason;
  OutfitGenerateSnapshot? _outfitInputSnapshot;

  /// 优先使用衣橱首页最近一次成功的 [WeatherSnapshot]；否则用场景 mock。
  String get _weatherDisplayLine {
    final WeatherSnapshot? w = WeatherSnapshotCache.lastSuccess;
    if (w != null) {
      return w.outfitDisplayLine;
    }
    return outfitSceneCopy[_scene]!.weather;
  }

  final OutfitHistoryRepository _outfitHistoryRepo = OutfitHistoryRepository();
  final OutfitSlotStore _outfitSlotStore = OutfitSlotStore();
  List<OutfitHistoryRow> _historyRows = <OutfitHistoryRow>[];
  bool _historyLoading = false;
  Set<String> _outfitSlots = <String>{'衣服', '裤子', '鞋子'};
  /// 非空时展示本次 Coze 返回的衣物（顺序与 `garment_ids` 一致）；为空时使用占位行。
  List<Garment> _recommendedGarments = <Garment>[];

  @override
  void initState() {
    super.initState();
    final OutfitGenerateSnapshot? snap = widget.routeArgs?.fromOutfitInput;
    if (snap != null) {
      _outfitInputSnapshot = snap;
      _scene = snap.primaryScene;
      _reason = snap.reason;
      _recommendedGarments = List<Garment>.from(snap.recommendedGarments);
      _outfitSlots = Set<String>.from(snap.slotCategories);
      _selectedFilters
        ..clear()
        ..addAll(snap.filterLabels);
    } else {
      _reason = outfitSceneCopy[_scene]!.reason;
      unawaited(_loadOutfitSlots());
    }
    if (SupabaseCredentials.isConfigured) {
      unawaited(_loadOutfitHistory());
    }
  }

  Future<void> _loadOutfitSlots() async {
    if (_outfitInputSnapshot != null) {
      return;
    }
    final Set<String> s = await _outfitSlotStore.getSlots();
    if (mounted) {
      setState(() => _outfitSlots = s);
    }
  }

  Future<void> _loadOutfitHistory() async {
    if (!SupabaseCredentials.isConfigured) {
      return;
    }
    setState(() => _historyLoading = true);
    try {
      final List<OutfitHistoryRow> rows =
          await _outfitHistoryRepo.listRecent(limit: 20);
      if (mounted) {
        setState(() {
          _historyRows = rows;
          _historyLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _historyRows = <OutfitHistoryRow>[];
          _historyLoading = false;
        });
      }
    }
  }

  static String _historyDateLabel(DateTime? t) {
    if (t == null) {
      return '';
    }
    final DateTime local = t.toLocal();
    return '${local.year}.${local.month.toString().padLeft(2, '0')}.${local.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return FitGeniePageScaffold(
      title: '智能穿搭',
      showBack: true,
      rightText: '模板',
      onRightTap: () => showFitGenieToast(context, '已打开穿搭模板库原型'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (_outfitInputSnapshot == null) ...<Widget>[
              SelectableTagRow(
                labels: matchingScenes,
                selectedLabel: _scene,
                onSelect: (String value) {
                  setState(() {
                    _scene = value;
                    _reason = outfitSceneCopy[value]!.reason;
                    _recommendedGarments = <Garment>[];
                  });
                  showFitGenieToast(context, '已切换到$value');
                },
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _outfitSlots.isEmpty
                      ? '本次组合包含：未选择'
                      : '本次组合包含：${kGarmentCategories.where(_outfitSlots.contains).join('、')}',
                  style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
                ),
              ),
              const SizedBox(height: 12),
              _buildFilterBar(),
              const SizedBox(height: 12),
            ] else ...<Widget>[
              Text(
                '本次场景候选项：${_outfitInputSnapshot!.allScenes.join('、')}\n'
                '本套槽位：${_outfitInputSnapshot!.slotCategories.join('、')}',
                style: const TextStyle(fontSize: 13, color: AppTheme.gray7, height: 1.4),
              ),
              const SizedBox(height: 12),
            ],
            _buildOutfitCard(),
            const SizedBox(height: 16),
            _buildActionButtons(),
            const SizedBox(height: 12),
            TDButton(
              text: '3D虚拟试穿',
              size: TDButtonSize.large,
              isBlock: true,
              theme: TDButtonTheme.primary,
              iconWidget: const Text('👤', style: TextStyle(fontSize: 18)),
              onTap: () => Navigator.of(context).pushNamed(AppRoutes.tryOn),
            ),
            const SizedBox(height: 12),
            _buildHistorySection(),
          ],
        ),
      ),
      bottomBar: const FitGenieBottomNav(currentIndex: 1),
    );
  }

  static String _outfitIconForCategory(String? category) {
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

  /// 有推荐结果时展示真实衣物；否则为原型四件套占位。
  Widget _buildOutfitItemRow() {
    if (_recommendedGarments.isNotEmpty) {
      final List<Widget> children = <Widget>[];
      for (int i = 0; i < _recommendedGarments.length; i++) {
        if (i > 0) {
          children.add(const SizedBox(width: 12));
        }
        final Garment g = _recommendedGarments[i];
        final bool large = _recommendedGarments.length >= 2 && i == 1;
        final bool small = _recommendedGarments.length > 4 && !large;
        final String name =
            g.name.length > 6 ? '${g.name.substring(0, 6)}…' : g.name;
        children.add(
          _OutfitItem(
            icon: _outfitIconForCategory(g.category),
            displayImagePath: g.listDisplayImagePath,
            label: name,
            large: large,
            small: small,
          ),
        );
      }
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: const <Widget>[
          _OutfitItem(icon: '🧥', label: '风衣'),
          SizedBox(width: 12),
          _OutfitItem(icon: '👔', label: '衬衫', large: true),
          SizedBox(width: 12),
          _OutfitItem(icon: '👖', label: '西裤'),
          SizedBox(width: 12),
          _OutfitItem(icon: '👞', label: '皮鞋', small: true),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: matchingFilterOptions
              .map(
                (String label) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TDSelectTag(
                    key: ValueKey<String>(
                      'filter-$label-${_selectedFilters.contains(label)}',
                    ),
                    label,
                    theme: TDTagTheme.primary,
                    isLight: true,
                    shape: TDTagShape.round,
                    isSelected: _selectedFilters.contains(label),
                    onSelectChanged: (_) {
                      setState(() {
                        if (_selectedFilters.contains(label)) {
                          _selectedFilters.remove(label);
                        } else {
                          _selectedFilters.add(label);
                        }
                      });
                    },
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  Widget _buildOutfitCard() {
    return SurfaceCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFFF8F9FA), Colors.white],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: _buildOutfitItemRow(),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.brandLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Text('💡', style: TextStyle(fontSize: 16)),
                    SizedBox(width: 6),
                    Text(
                      '搭配理由',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.brand,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _reason,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppTheme.gray8,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.gray1,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: <Widget>[
                const Text('🌤️', style: TextStyle(fontSize: 24)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _weatherDisplayLine,
                    style: const TextStyle(fontSize: 13, color: AppTheme.gray8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: <Widget>[
        Expanded(
          child: TDButton(
            text: '重新生成',
            type: TDButtonType.outline,
            theme: TDButtonTheme.primary,
            iconWidget: const Text('🔄'),
            onTap: _regenerateOutfit,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TDButton(
            text: '保存图片',
            type: TDButtonType.outline,
            theme: TDButtonTheme.primary,
            iconWidget: const Text('💾'),
            onTap: () => showFitGenieToast(context, '已保存穿搭图片到相册原型流程'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TDButton(
            text: '分享',
            type: TDButtonType.outline,
            theme: TDButtonTheme.primary,
            iconWidget: const Text('📤'),
            onTap: () => showFitGenieToast(context, '已打开微信分享面板原型'),
          ),
        ),
      ],
    );
  }

  Widget _buildHistorySection() {
    final bool useRemote = SupabaseCredentials.isConfigured;

    Widget body;
    if (useRemote && _historyLoading) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    } else if (useRemote && _historyRows.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          '暂无历史记录。点击「重新生成」会保存一条到云端。',
          style: TextStyle(fontSize: 13, color: AppTheme.gray7),
        ),
      );
    } else {
      final List<Widget> rowChildren = useRemote
          ? _historyRows
              .map(
                (OutfitHistoryRow row) => Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () =>
                        showFitGenieToast(context, '已载入：${row.title}'),
                    child: Container(
                      width: 100,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.gray1,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              row.emoji,
                              style: const TextStyle(fontSize: 32),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _historyDateLabel(row.createdAt),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.gray7,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            row.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.gray7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
              .toList()
          : outfitHistory
              .map(
                (OutfitHistoryItem item) => Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => showFitGenieToast(
                      context,
                      '已载入历史穿搭方案，可继续收藏或分享',
                    ),
                    child: Container(
                      width: 100,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.gray1,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 76,
                            height: 76,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              item.image,
                              style: const TextStyle(fontSize: 32),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.date,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.gray7,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              Text(
                                item.leftAction,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.gray7,
                                ),
                              ),
                              Text(
                                item.rightAction,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.gray7,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
              .toList();
      body = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: rowChildren),
      );
    }

    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SectionTitleRow(
            title: '历史穿搭',
            trailing: Text(
              '查看全部 >',
              style: TextStyle(fontSize: 13, color: AppTheme.brand),
            ),
          ),
          const SizedBox(height: 16),
          body,
        ],
      ),
    );
  }

  Future<void> _regenerateOutfit() async {
    if (!OutfitRecommendationCredentials.isConfigured) {
      await showMockLoading(
        context,
        message: '正在根据天气、库存和场景重新生成穿搭...',
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _reason = '已重新生成一套更轻盈的搭配方案，系统优先规避本周重复外套，并保留商务感。';
        _recommendedGarments = <Garment>[];
      });
      if (SupabaseCredentials.isConfigured) {
        try {
          await _outfitHistoryRepo.addSample(
            title: '$_scene 搭配',
            emoji: '👔',
            note: _reason,
          );
          await _loadOutfitHistory();
        } catch (_) {}
      }
      if (!mounted) {
        return;
      }
      showFitGenieToast(
        context,
        '未配置 OUTFIT_RECOMMENDATION 工作流，已使用示例方案（可在 recognition_runtime 或 dart-define 中设置）。',
        success: false,
      );
      return;
    }

    if (!SupabaseCredentials.isConfigured) {
      showFitGenieToast(context, '请配置并登录以拉取衣橱', success: false);
      return;
    }
    final String? uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) {
      showFitGenieToast(context, '请先登录', success: false);
      return;
    }

    final GarmentRepository garmentRepo = GarmentRepository();
    final List<Garment> wearable = await garmentRepo.listForCurrentUser(
      onlyWearable: true,
      listViewOnly: false,
      limit: kOutfitWardrobeMaxItems,
    );
    if (!mounted) {
      return;
    }
    if (wearable.isEmpty) {
      showFitGenieToast(
        context,
        '衣橱中暂无可直接穿着的衣物，请添加或设为「可直接穿着」',
        success: false,
      );
      return;
    }

    final OutfitGenerateSnapshot? snap = _outfitInputSnapshot;
    final List<Garment> wardrobeForRun = snap == null
        ? wearable
        : filterGarmentsByMemberLabel(wearable, snap.memberLabel);
    if (wardrobeForRun.isEmpty) {
      showFitGenieToast(
        context,
        '当前成员下没有可穿衣物，或衣橱为空',
        success: false,
      );
      return;
    }

    await runWithBlockingLoading(
      context,
      '正在请求穿搭推荐…',
      () async {
        final String city = await WeatherCityStore().getSelectedCity();
        final profile = await ProfileRepository().fetchCurrentProfile();
        final WeatherSnapshot? w = WeatherSnapshotCache.lastSuccess;
        final Map<String, Object?> payload = OutfitRecommendationPayload.build(
          userId: uid,
          scene: _scene,
          slotCategories: _outfitSlots,
          filterLabels: _selectedFilters,
          wardrobe: wardrobeForRun,
          profile: profile,
          weather: w,
          city: city,
          scenes: snap == null
              ? null
              : (snap.allScenes.isNotEmpty
                  ? snap.allScenes
                  : <String>[_scene]),
          outfitDate: snap?.outfitDate,
          lockedGarmentIdsByCategory: snap == null
              ? null
              : (snap.lockedGarmentIdsByCategory.isEmpty
                  ? null
                  : snap.lockedGarmentIdsByCategory),
        );
        final CozeOutfitRecommendationService svc =
            CozeOutfitRecommendationService();
        final result = await svc.run(payload);
        if (!mounted) {
          return;
        }
        if (!result.ok || result.outfit == null) {
          showFitGenieToast(
            context,
            result.error ?? '推荐未返回有效结果',
            success: false,
          );
          return;
        }
        final OutfitBlock ob = result.outfit!;
        final List<Garment> found =
            await garmentRepo.listByIds(ob.garmentIds);
        if (!mounted) {
          return;
        }
        final Map<String, Garment> byId = <String, Garment>{
          for (final Garment g in found) g.id: g,
        };
        final List<Garment> ordered = <Garment>[];
        for (final String id in ob.garmentIds) {
          final Garment? g = byId[id];
          if (g != null) {
            ordered.add(g);
          }
        }
        if (ordered.isEmpty) {
          if (!mounted) {
            return;
          }
          showFitGenieToast(
            context,
            '未匹配到推荐中的衣物，请重试',
            success: false,
          );
          return;
        }
        setState(() {
          _reason = ob.reason.trim().isNotEmpty
              ? ob.reason
              : '已根据天气与场景更新搭配。';
          _recommendedGarments = ordered;
        });
        if (SupabaseCredentials.isConfigured) {
          try {
            final String note = _outfitHistoryNoteFromBlock(ob);
            final String t = (ob.title != null && ob.title!.trim().isNotEmpty)
                ? ob.title!.trim()
                : '$_scene 搭配';
            await _outfitHistoryRepo.addSample(
              title: t,
              emoji: '👔',
              note: note,
            );
            await _loadOutfitHistory();
          } catch (_) {}
        }
        if (mounted) {
          showFitGenieToast(context, '已生成新的穿搭方案', success: true);
        }
      },
    );
  }
}

String _outfitHistoryNoteFromBlock(OutfitBlock ob) {
  final String r = ob.reason.trim();
  final String ids = ob.garmentIds.join(',');
  if (r.isEmpty) {
    return 'garment_ids=$ids';
  }
  return '$r\ngarment_ids=$ids';
}

class TryOnPage extends StatefulWidget {
  const TryOnPage({super.key});

  @override
  State<TryOnPage> createState() => _TryOnPageState();
}

class _TryOnPageState extends State<TryOnPage> {
  int _currentIndex = 0;
  bool _loading = false;
  String _hint = '双指缩放 · 单指旋转';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.52),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildHeader(),
                    _buildControls(),
                    _buildTryOnView(),
                    _buildTips(),
                    _buildActions(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      child: Row(
        children: <Widget>[
          const Expanded(
            child: Text(
              '3D虚拟试穿',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppTheme.gray10,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: <Widget>[
          _TryOnControl(
            icon: '🔍+',
            label: '放大',
            onTap: () => _updateHint('已放大 10%'),
          ),
          _TryOnControl(
            icon: '🔍-',
            label: '缩小',
            onTap: () => _updateHint('已缩小 10%'),
          ),
          _TryOnControl(
            icon: '🔄',
            label: '旋转',
            onTap: () => _updateHint('已旋转到侧身视角'),
          ),
          _TryOnControl(
            icon: '📷',
            label: '截图',
            onTap: () => _updateHint('已截图并保存到原型流程'),
          ),
        ],
      ),
    );
  }

  Widget _buildTryOnView() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: <Widget>[
          Container(
            height: 320,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[
                  Color(0xFFE8F0FE),
                  Color(0xFFF0F7FF),
                  Color(0xFFE8F0FE),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Stack(
              children: <Widget>[
                const Center(
                  child: Text('👤', style: TextStyle(fontSize: 120)),
                ),
                Center(
                  child: Text(
                    tryOnOutfits[_currentIndex],
                    style: const TextStyle(fontSize: 82),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 16,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        _hint,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.gray7,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_loading)
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: const TDLoading(
                      size: TDLoadingSize.large,
                      icon: TDLoadingIcon.circle,
                      text: '正在生成3D效果...',
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List<Widget>.generate(tryOnOutfits.length, (int index) {
                final bool active = index == _currentIndex;
                return Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _loadOutfit(index),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: active ? AppTheme.brand : Colors.transparent,
                          width: 2,
                        ),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x0A000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        tryOnOutfits[index],
                        style: const TextStyle(fontSize: 28),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTips() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.brandLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('💡'),
              SizedBox(width: 6),
              Text(
                '试穿提示',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.brand,
                ),
              ),
            ],
          ),
          SizedBox(height: 6),
          Text(
            '当前展示的是基于您的身材数据生成的虚拟试穿效果。实际穿着效果可能因体型差异略有不同。',
            style: TextStyle(fontSize: 12, color: AppTheme.gray8, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TDButton(
              text: '切换穿搭',
              type: TDButtonType.fill,
              theme: TDButtonTheme.light,
              size: TDButtonSize.large,
              iconWidget: const Text('🔄'),
              onTap: () =>
                  _loadOutfit((_currentIndex + 1) % tryOnOutfits.length),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TDButton(
              text: '保存效果',
              theme: TDButtonTheme.primary,
              size: TDButtonSize.large,
              iconWidget: const Text('💾'),
              onTap: () =>
                  showFitGenieToast(context, '已保存 3D 试穿效果', success: true),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _loadOutfit(int nextIndex) async {
    setState(() => _loading = true);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) {
      return;
    }
    setState(() {
      _currentIndex = nextIndex;
      _loading = false;
      _hint = '已切换试穿方案 ${tryOnOutfits[nextIndex]}';
    });
    showFitGenieToast(context, _hint);
  }

  void _updateHint(String value) {
    setState(() => _hint = value);
    showFitGenieToast(context, value);
  }
}

class _OutfitItem extends StatelessWidget {
  const _OutfitItem({
    required this.icon,
    required this.label,
    this.displayImagePath,
    this.large = false,
    this.small = false,
  });

  final String icon;
  /// 与衣帽库一致：主图 [Garment.imagePathMaster] 优先，否则原图 [Garment.imagePath]。
  final String? displayImagePath;
  final String label;
  final bool large;
  final bool small;

  @override
  Widget build(BuildContext context) {
    double boxSize = 80;
    double fontSize = 40;
    if (large) {
      boxSize = 100;
      fontSize = 50;
    } else if (small) {
      boxSize = 56;
      fontSize = 28;
    }
    final String? path = displayImagePath?.trim();
    final bool usePhoto = path != null &&
        path.isNotEmpty &&
        SupabaseCredentials.isConfigured;
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    final int memW =
        (boxSize * dpr * 1.5).round().clamp(200, 800);

    return Column(
      children: <Widget>[
        Container(
          width: boxSize,
          height: boxSize,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x0F000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: usePhoto
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: ColoredBox(
                    color: AppTheme.gray2,
                    child: SizedBox.expand(
                      child: GarmentSignedImage(
                        imagePath: path,
                        fit: BoxFit.cover,
                        memCacheWidth: memW,
                      ),
                    ),
                  ),
                )
              : Center(child: Text(icon, style: TextStyle(fontSize: fontSize))),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
        ),
      ],
    );
  }
}

class _TryOnControl extends StatelessWidget {
  const _TryOnControl({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Column(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.gray1,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(icon, style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
          ),
        ],
      ),
    );
  }
}
