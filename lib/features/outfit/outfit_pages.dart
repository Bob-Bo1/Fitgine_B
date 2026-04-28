import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/ai/coze_outfit_recommendation_service.dart';
import '../../core/ai/outfit_recommendation_credentials.dart';
import '../../core/ai/outfit_recommendation_payload.dart';
import '../../core/ai/virtual_tryon_credentials.dart';
import '../../core/family/member_options.dart';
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
import 'outfit_meta_detail_panel.dart';
import 'outfit_route_args.dart';
import 'outfit_wardrobe_filter.dart';

class MatchingCreatePage extends StatefulWidget {
  const MatchingCreatePage({super.key, this.routeArgs});

  final MatchingCreateRouteArgs? routeArgs;

  @override
  State<MatchingCreatePage> createState() => _MatchingCreatePageState();
}

class _MatchingCreatePageState extends State<MatchingCreatePage> {
  final Set<String> _scenes = <String>{matchingScenes.first};
  final Set<String> _selectedFilters = <String>{};
  late String _reason = outfitSceneCopy[matchingScenes.first]!.reason;
  OutfitGenerateSnapshot? _outfitInputSnapshot;
  OutfitMeta? _outfitMeta;
  List<String> _memberChips = <String>['我'];
  String? _selectedMember;
  /// 当前展示方案对应的 `outfit_history.id`（重新生成后会更新为新行）。
  String? _outfitHistoryId;
  /// 当前方案是否已在衣帽库（`outfit_history.is_saved`）；用于星标与主按钮文案。
  bool _inWardrobeLibrary = false;

  /// 与工作流 `scene` 一致：多选时取排序后首项。
  String get _primaryScene {
    final List<String> sorted = _scenes.toList()..sort();
    return sorted.isNotEmpty ? sorted.first : matchingScenes.first;
  }

  /// 优先使用衣橱首页最近一次成功的 [WeatherSnapshot]；否则用场景 mock。
  String get _weatherDisplayLine {
    final WeatherSnapshot? w = WeatherSnapshotCache.lastSuccess;
    if (w != null) {
      return w.outfitDisplayLine;
    }
    return outfitSceneCopy[_primaryScene]!.weather;
  }

  final OutfitHistoryRepository _outfitHistoryRepo = OutfitHistoryRepository();
  final OutfitSlotStore _outfitSlotStore = OutfitSlotStore();
  List<OutfitHistoryRow> _historyRows = <OutfitHistoryRow>[];
  bool _historyLoading = false;
  Set<String> _outfitSlots = <String>{'衣服', '裤子', '鞋子'};
  /// 非空时展示本次 Coze 返回的衣物（顺序与 `garment_ids` 一致）；为空时使用占位行。
  List<Garment> _recommendedGarments = <Garment>[];
  /// 虚拟试穿工作流 `model_gender`：`female` 或 `male`。
  String _tryOnModelGender = 'female';

  @override
  void initState() {
    super.initState();
    final OutfitGenerateSnapshot? snap = widget.routeArgs?.fromOutfitInput;
    _outfitHistoryId = widget.routeArgs?.outfitHistoryId;
    if (snap != null) {
      _outfitInputSnapshot = snap;
      _scenes
        ..clear()
        ..addAll(snap.allScenes);
      if (_scenes.isEmpty) {
        _scenes.add(snap.primaryScene);
      }
      _reason = snap.reason;
      _recommendedGarments = List<Garment>.from(snap.recommendedGarments);
      _outfitMeta = snap.outfitMeta;
      _outfitSlots = Set<String>.from(snap.slotCategories);
      _selectedFilters
        ..clear()
        ..addAll(snap.filterLabels);
    } else {
      _reason = outfitSceneCopy[_primaryScene]!.reason;
      unawaited(_loadOutfitSlots());
      unawaited(_loadMemberChips());
    }
    if (SupabaseCredentials.isConfigured) {
      unawaited(_loadOutfitHistory());
      if (_outfitHistoryId != null && _outfitHistoryId!.trim().isNotEmpty) {
        unawaited(_syncInLibraryFromServer());
      }
    }
  }

  Future<void> _syncInLibraryFromServer() async {
    final String? id = _outfitHistoryId?.trim();
    if (id == null || id.isEmpty || !SupabaseCredentials.isConfigured) {
      return;
    }
    try {
      final OutfitHistoryRow? row = await _outfitHistoryRepo.getById(id);
      if (!mounted || row == null) {
        return;
      }
      bool inLib = row.isSaved;
      if (!inLib) {
        final List<String> ids = row.garmentIds.isNotEmpty
            ? row.garmentIds
            : _recommendedGarments.map((Garment g) => g.id).toList();
        inLib = await _outfitHistoryRepo.anySavedOutfitMatchesGarmentIds(ids);
      }
      if (mounted) {
        setState(() => _inWardrobeLibrary = inLib);
      }
    } catch (_) {}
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

  Future<void> _loadMemberChips() async {
    if (_outfitInputSnapshot != null) {
      return;
    }
    final List<String> o = await MemberOptionsHelper.loadWardrobeHomeMemberChips();
    if (!mounted) {
      return;
    }
    setState(() {
      _memberChips = o.isNotEmpty ? o : <String>['我'];
      _selectedMember ??= _memberChips.first;
    });
  }

  String _memberLabelForPayload() {
    final OutfitGenerateSnapshot? snap = _outfitInputSnapshot;
    if (snap != null) {
      final String? m = snap.memberLabel?.trim();
      if (m != null && m.isNotEmpty) {
        return m;
      }
    }
    final String? s = _selectedMember;
    if (s != null && _memberChips.contains(s)) {
      return s;
    }
    return _memberChips.isNotEmpty ? _memberChips.first : '我';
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
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    _weatherDisplayLine,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.gray10,
                      height: 1.35,
                    ),
                  ),
                  if (_outfitInputSnapshot == null) ...<Widget>[
                    const SizedBox(height: 16),
                    const Text(
                      '归属人',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.gray10,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableTagRow(
                      labels: _memberChips,
                      selectedLabel: (_selectedMember != null &&
                              _memberChips.contains(_selectedMember))
                          ? _selectedMember!
                          : _memberChips.first,
                      onSelect: (String m) {
                        setState(() {
                          _selectedMember = m;
                          _recommendedGarments = <Garment>[];
                          _outfitMeta = null;
                          _outfitHistoryId = null;
                          _inWardrobeLibrary = false;
                        });
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _outfitInputSnapshot == null
                    ? (_outfitSlots.isEmpty
                        ? '本次组合包含：未选择'
                        : '本次组合包含：${kGarmentCategories.where(_outfitSlots.contains).join('、')}')
                    : '本套槽位：${_outfitInputSnapshot!.slotCategories.join('、')}',
                style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
              ),
            ),
            if (_outfitInputSnapshot == null) ...<Widget>[
              const SizedBox(height: 12),
              _buildFilterBar(),
              const SizedBox(height: 12),
            ] else
              const SizedBox(height: 12),
            _buildOutfitCard(),
            const SizedBox(height: 16),
            _buildActionButtons(),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '虚拟试穿（模特）',
                style: TextStyle(fontSize: 13, color: AppTheme.gray7),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                ChoiceChip(
                  label: const Text('女模'),
                  selected: _tryOnModelGender == 'female',
                  onSelected: (bool v) {
                    if (v) {
                      setState(() => _tryOnModelGender = 'female');
                    }
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('男模'),
                  selected: _tryOnModelGender == 'male',
                  onSelected: (bool v) {
                    if (v) {
                      setState(() => _tryOnModelGender = 'male');
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            TDButton(
              text: '虚拟试穿',
              size: TDButtonSize.large,
              isBlock: true,
              theme: TDButtonTheme.primary,
              iconWidget: const Text('👤', style: TextStyle(fontSize: 18)),
              onTap: () {
                if (_recommendedGarments.isEmpty) {
                  showFitGenieToast(context, '请先生成一套穿搭', success: false);
                  return;
                }
                if (!VirtualTryonCredentials.isConfigured) {
                  showFitGenieToast(
                    context,
                    '未配置虚拟试穿工作流（VIRTUAL_TRYON）',
                    success: false,
                  );
                  return;
                }
                Navigator.of(context).pushNamed(
                  AppRoutes.tryOn,
                  arguments: TryOnRouteArgs(
                    garments: List<Garment>.from(_recommendedGarments),
                    modelGender: _tryOnModelGender,
                    outfitHistoryId: _outfitHistoryId,
                  ),
                );
              },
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

  void _openGarmentDetail(Garment g) {
    Navigator.of(context).pushNamed(
      AppRoutes.clothesDetail,
      arguments: ClothesDetailRouteArgs(id: g.id, listSnapshot: g),
    );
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
            onTap: () => _openGarmentDetail(g),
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

  /// 类似衣物详情页：场景、归属人、温暖度、衣物类型（与穿搭库详情一致）。
  Widget _buildOutfitMetaDetailBlock() {
    final OutfitMeta? meta = _outfitMeta;
    if (meta == null && _recommendedGarments.isEmpty) {
      return const SizedBox.shrink();
    }
    return OutfitMetaDetailPanel(
      outfitMeta: _outfitMeta,
      garments: _recommendedGarments,
      sceneFallback: _primaryScene,
      memberLine: _memberLabelForPayload(),
      withTopInset: true,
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
          _buildOutfitMetaDetailBlock(),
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
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    const double kGap = 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildWardrobeLibraryMainButton(),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double w = constraints.maxWidth;
            Widget row;
            if (!w.isFinite || w <= 0) {
              row = Row(
                children: <Widget>[
                  Expanded(
                    child: TDButton(
                      text: '换一套',
                      size: TDButtonSize.large,
                      type: TDButtonType.outline,
                      theme: TDButtonTheme.primary,
                      iconWidget: const Text('🔄'),
                      onTap: _regenerateOutfit,
                    ),
                  ),
                  const SizedBox(width: kGap),
                  Expanded(
                    child: TDButton(
                      text: '分享',
                      size: TDButtonSize.large,
                      type: TDButtonType.outline,
                      theme: TDButtonTheme.primary,
                      iconWidget: const Text('📤'),
                      onTap: () => showFitGenieToast(
                        context,
                        '已打开微信分享面板原型',
                      ),
                    ),
                  ),
                ],
              );
            } else {
              final double each = (w - kGap) / 2;
              row = Row(
                children: <Widget>[
                  SizedBox(
                    width: each,
                    child: TDButton(
                      text: '换一套',
                      size: TDButtonSize.large,
                      isBlock: true,
                      type: TDButtonType.outline,
                      theme: TDButtonTheme.primary,
                      iconWidget: const Text('🔄'),
                      onTap: _regenerateOutfit,
                    ),
                  ),
                  SizedBox(width: kGap),
                  SizedBox(
                    width: each,
                    child: TDButton(
                      text: '分享',
                      size: TDButtonSize.large,
                      isBlock: true,
                      type: TDButtonType.outline,
                      theme: TDButtonTheme.primary,
                      iconWidget: const Text('📤'),
                      onTap: () => showFitGenieToast(
                        context,
                        '已打开微信分享面板原型',
                      ),
                    ),
                  ),
                ],
              );
            }
            return row;
          },
        ),
      ],
    );
  }

  static const Color _wardrobeStarColor = Color(0xFFFFCA28);

  Widget _buildWardrobeLibraryMainButton() {
    if (_inWardrobeLibrary) {
      return TDButton(
        text: '已加入衣帽库',
        size: TDButtonSize.large,
        isBlock: true,
        theme: TDButtonTheme.light,
        type: TDButtonType.fill,
        iconWidget: const Icon(
          Icons.star,
          color: _wardrobeStarColor,
          size: 22,
        ),
        onTap: () {},
      );
    }
    return TDButton(
      text: '加入衣帽库',
      size: TDButtonSize.large,
      isBlock: true,
      theme: TDButtonTheme.primary,
      type: TDButtonType.fill,
      iconWidget: const Icon(
        Icons.star_border,
        color: _wardrobeStarColor,
        size: 22,
      ),
      onTap: _saveOutfitToLibrary,
    );
  }

  Future<void> _saveOutfitToLibrary() async {
    if (_inWardrobeLibrary) {
      return;
    }
    if (!SupabaseCredentials.isConfigured) {
      showFitGenieToast(context, '请配置并登录后使用衣帽库', success: false);
      return;
    }
    if (Supabase.instance.client.auth.currentUser == null) {
      showFitGenieToast(context, '请先登录', success: false);
      return;
    }
    final String? id = _outfitHistoryId?.trim();
    if (id == null || id.isEmpty) {
      showFitGenieToast(context, '请先生成一套穿搭', success: false);
      return;
    }
    try {
      await _outfitHistoryRepo.setSaved(id, isSaved: true);
      if (mounted) {
        setState(() => _inWardrobeLibrary = true);
        showFitGenieToast(context, '已加入衣帽库', success: true);
      }
    } catch (_) {
      if (mounted) {
        showFitGenieToast(context, '保存失败，请重试', success: false);
      }
    }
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
          '暂无历史记录。点击「换一套」会保存一条到云端。',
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
          SectionTitleRow(
            title: '历史穿搭',
            trailing: InkWell(
              onTap: () =>
                  Navigator.of(context).pushNamed(AppRoutes.outfitHistory),
              child: const Text(
                '查看全部 >',
                style: TextStyle(fontSize: 13, color: AppTheme.brand),
              ),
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
        _outfitMeta = null;
      });
      if (SupabaseCredentials.isConfigured) {
        try {
          final String? newId = await _outfitHistoryRepo.insertOutfit(
            title: '$_primaryScene 搭配',
            emoji: '👔',
            note: _reason,
            scene: _primaryScene,
            reason: _reason,
          );
          if (mounted && newId != null) {
            setState(() {
              _outfitHistoryId = newId;
              _inWardrobeLibrary = false;
            });
            unawaited(_syncInLibraryFromServer());
          }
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

    if (_scenes.isEmpty) {
      showFitGenieToast(context, '请至少选择一个场景', success: false);
      return;
    }

    final OutfitGenerateSnapshot? snap = _outfitInputSnapshot;
    List<Garment> wardrobeForRun = snap == null
        ? filterGarmentsByMemberLabel(wearable, _memberLabelForPayload())
        : filterGarmentsByMemberLabel(wearable, snap.memberLabel);
    if (wardrobeForRun.isEmpty) {
      showFitGenieToast(
        context,
        '当前成员下没有可穿衣物，或衣橱为空',
        success: false,
      );
      return;
    }
    if (snap != null && snap.lockedGarmentIdsByCategory.isNotEmpty) {
      final Set<String> lockIds = <String>{};
      for (final List<String> ids in snap.lockedGarmentIdsByCategory.values) {
        for (final String id in ids) {
          final String t = id.trim();
          if (t.isNotEmpty) {
            lockIds.add(t);
          }
        }
      }
      if (lockIds.isNotEmpty) {
        final List<Garment> lockedRows =
            await garmentRepo.listByIds(lockIds.toList());
        if (!mounted) {
          return;
        }
        wardrobeForRun = mergeLockedGarmentsIntoWardrobe(
          wardrobeForRun,
          lockedPicks: lockedRows,
        );
      }
    }

    final OutfitRecommendationCancelToken cancelToken =
        OutfitRecommendationCancelToken();

    await runWithBlockingLoading(
      context,
      '正在请求穿搭推荐…',
      () async {
        final String city = await WeatherCityStore().getSelectedCity();
        final profile = await ProfileRepository().fetchCurrentProfile();
        if (!mounted || cancelToken.isCancelled) {
          return;
        }
        final WeatherSnapshot? w = WeatherSnapshotCache.lastSuccess;
        final List<String> sceneList = _scenes.toList()..sort();
        final String primary = sceneList.isNotEmpty
            ? sceneList.first
            : matchingScenes.first;
        final Map<String, Object?> payload = OutfitRecommendationPayload.build(
          userId: uid,
          scene: primary,
          slotCategories: _outfitSlots,
          filterLabels: _selectedFilters,
          wardrobe: wardrobeForRun,
          profile: profile,
          weather: w,
          city: city,
          scenes: sceneList,
          outfitDate: snap?.outfitDate,
          lockedGarmentIdsByCategory: snap == null
              ? null
              : (snap.lockedGarmentIdsByCategory.isEmpty
                  ? null
                  : snap.lockedGarmentIdsByCategory),
          memberLabel: _memberLabelForPayload(),
        );
        final CozeOutfitRecommendationService svc =
            CozeOutfitRecommendationService();
        final result = await svc.run(payload, cancelToken: cancelToken);
        if (!mounted || cancelToken.isCancelled) {
          return;
        }
        if (!result.ok || result.outfit == null) {
          if (cancelToken.isCancelled) {
            return;
          }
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
        if (!mounted || cancelToken.isCancelled) {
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
          _outfitMeta = result.outfitMeta;
        });
        if (SupabaseCredentials.isConfigured) {
          try {
            final String note = _outfitHistoryNoteFromBlock(ob);
            final String t = (ob.title != null && ob.title!.trim().isNotEmpty)
                ? ob.title!.trim()
                : '$_primaryScene 搭配';
            final String? newId = await _outfitHistoryRepo.insertOutfit(
              title: t,
              emoji: '👔',
              note: note,
              scene: _primaryScene,
              garmentIds: ob.garmentIds,
              outfitMeta: result.outfitMeta,
              reason: _reason,
            );
            if (mounted && newId != null) {
              setState(() {
                _outfitHistoryId = newId;
                _inWardrobeLibrary = false;
              });
              unawaited(_syncInLibraryFromServer());
            }
            await _loadOutfitHistory();
          } catch (_) {}
        }
        if (mounted) {
          final String base = '已生成新的穿搭方案';
          final String msg = result.warnings.isEmpty
              ? base
              : '$base\n提示：${result.warnings.join('；')}';
          showFitGenieToast(context, msg, success: true);
        }
      },
      cancelLabel: '取消',
      onCancelRequested: cancelToken.cancel,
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

class _OutfitItem extends StatelessWidget {
  const _OutfitItem({
    required this.icon,
    required this.label,
    this.displayImagePath,
    this.large = false,
    this.small = false,
    this.onTap,
  });

  final String icon;
  /// 与衣帽库一致：主图 [Garment.imagePathMaster] 优先，否则原图 [Garment.imagePath]。
  final String? displayImagePath;
  final String label;
  final bool large;
  final bool small;
  final VoidCallback? onTap;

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

    final Widget column = Column(
      mainAxisSize: MainAxisSize.min,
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

    final VoidCallback? tap = onTap;
    if (tap == null) {
      return column;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: column,
        ),
      ),
    );
  }
}
