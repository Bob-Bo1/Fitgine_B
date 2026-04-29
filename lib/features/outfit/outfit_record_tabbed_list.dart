import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/router/app_routes.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/app_family_member.dart';
import '../../data/models/garment.dart';
import '../../data/models/outfit_history_row.dart';
import '../../data/repositories/family_repository.dart';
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
  final FamilyRepository _familyRepo = FamilyRepository();
  final GlobalKey _filterButtonKey = GlobalKey();

  List<OutfitHistoryRow> _rows = <OutfitHistoryRow>[];
  Map<String, Garment> _garmentById = <String, Garment>{};
  bool _loading = true;
  /// 仅穿搭库：[null] 表示全部成员；非 null 为与 [outfitRecordPrimaryOwnerLabel] 一致的展示名。
  String? _memberFilter;
  List<AppFamilyMember> _familyMembers = <AppFamilyMember>[];
  OverlayEntry? _filterPanelEntry;
  bool _showMemberSubmenu = false;
  static final Map<String, _OutfitListSnapshot> _memorySnapshots =
      <String, _OutfitListSnapshot>{};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 1 + matchingScenes.length,
      vsync: this,
    );
    final _OutfitListSnapshot? snap = _memorySnapshots[_currentCacheKey];
    if (snap != null) {
      _rows = List<OutfitHistoryRow>.from(snap.rows);
      _garmentById = Map<String, Garment>.from(snap.garmentById);
      _loading = false;
    }
    unawaited(_load());
    if (widget.savedOnly) {
      unawaited(_loadFamilyMembers());
    }
  }

  @override
  void dispose() {
    _hideMemberFilterPanel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load({bool isPullRefresh = false}) async {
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
    if (mounted && !isPullRefresh && _rows.isEmpty) {
      setState(() => _loading = true);
    }
    final int i = _tabController.index;
    final String? sceneFilter = i == 0 ? null : matchingScenes[i - 1];
    try {
      final List<OutfitHistoryRow> list = widget.savedOnly
          ? await _repo.listForLibrary(scene: sceneFilter)
          : await _repo.listForHistory(scene: sceneFilter);
      if (!mounted) {
        return;
      }
      setState(() {
        _rows = list;
        _loading = false;
      });

      final Set<String> idSet = <String>{};
      for (final OutfitHistoryRow r in list) {
        for (final String gid in r.garmentIds) {
          final String t = gid.trim();
          if (t.isNotEmpty) {
            idSet.add(t);
          }
        }
      }
      if (idSet.isEmpty) {
        return;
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
        _garmentById = byId;
      });
      _memorySnapshots[_cacheKeyFor(sceneFilter)] = _OutfitListSnapshot(
        rows: list,
        garmentById: byId,
      );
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
    final String? sceneFilter = index == 0 ? null : matchingScenes[index - 1];
    final _OutfitListSnapshot? snap = _memorySnapshots[_cacheKeyFor(sceneFilter)];
    if (snap != null) {
      setState(() {
        _rows = List<OutfitHistoryRow>.from(snap.rows);
        _garmentById = Map<String, Garment>.from(snap.garmentById);
        _loading = false;
      });
    }
    unawaited(_load());
  }

  String get _currentCacheKey {
    final int i = _tabController.index;
    final String? sceneFilter = i == 0 ? null : matchingScenes[i - 1];
    return _cacheKeyFor(sceneFilter);
  }

  String _cacheKeyFor(String? sceneFilter) {
    return '${widget.savedOnly ? 1 : 0}|${sceneFilter ?? 'all'}';
  }

  Future<void> _loadFamilyMembers() async {
    if (!SupabaseCredentials.isConfigured) {
      return;
    }
    try {
      final List<AppFamilyMember> list =
          await _familyRepo.listMembersForDisplayWithFallback();
      if (mounted) {
        setState(() => _familyMembers = list);
      }
    } catch (_) {
      // 非致命
    }
  }

  List<String> get _memberFilterNames {
    final Set<String> seen = <String>{};
    final List<String> out = <String>[];
    for (final AppFamilyMember m in _familyMembers) {
      final String t = (m.displayName ?? '').trim();
      final String label = t.isNotEmpty ? t : '未命名成员';
      if (seen.add(label)) {
        out.add(label);
      }
    }
    out.sort();
    return out;
  }

  bool _rowMatchesMemberFilter(OutfitHistoryRow r) {
    if (_memberFilter == null) {
      return true;
    }
    final String? owner =
        outfitRecordPrimaryOwnerLabel(r, _orderedGarments(r));
    return owner != null && owner == _memberFilter;
  }

  List<OutfitHistoryRow> get _visibleRows {
    if (_memberFilter == null) {
      return _rows;
    }
    return _rows.where(_rowMatchesMemberFilter).toList();
  }

  void _setMemberFilter(String? next) {
    setState(() => _memberFilter = next);
    _filterPanelEntry?.markNeedsBuild();
  }

  void _hideMemberFilterPanel() {
    _filterPanelEntry?.remove();
    _filterPanelEntry = null;
    _showMemberSubmenu = false;
  }

  void _toggleMemberFilterPanel() {
    if (_filterPanelEntry != null) {
      _hideMemberFilterPanel();
      return;
    }
    final BuildContext? btnCtx = _filterButtonKey.currentContext;
    final OverlayState overlay = Overlay.of(context);
    if (btnCtx == null) {
      return;
    }
    final RenderBox box = btnCtx.findRenderObject()! as RenderBox;
    final Offset origin = box.localToGlobal(Offset.zero);
    final Size btnSize = box.size;
    final Size screen = MediaQuery.sizeOf(context);
    final TextStyle nameStyle = const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: AppTheme.gray10,
    );
    final double baseColWidth = screen.width * 0.2;
    final double minColWidth = 72;
    final double panel1Width = baseColWidth < minColWidth ? minColWidth : baseColWidth;
    double textW = 0;
    for (final String name in _memberFilterNames) {
      final TextPainter tp = TextPainter(
        text: TextSpan(text: name, style: nameStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (tp.width > textW) {
        textW = tp.width;
      }
    }
    final double autoPanel2 = textW + 40;
    final double panel2Width = autoPanel2 < baseColWidth
        ? baseColWidth
        : (autoPanel2 > screen.width * 0.42 ? screen.width * 0.42 : autoPanel2);
    final double top = origin.dy + btnSize.height + 4;
    double left = origin.dx;
    if (left + panel1Width > screen.width - 8) {
      left = screen.width - 8 - panel1Width;
    }
    if (left < 8) {
      left = 8;
    }
    _showMemberSubmenu = false;
    _filterPanelEntry = OverlayEntry(
      builder: (BuildContext overlayContext) {
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _hideMemberFilterPanel,
              ),
            ),
            Positioned(
              top: top,
              left: left,
              child: Material(
                color: Colors.transparent,
                child: _OutfitFilterPanelCard(
                  width: panel1Width,
                  child: _OutfitFilterMenuTile(
                    label: '归属人',
                    onTap: () {
                      _showMemberSubmenu = true;
                      _filterPanelEntry?.markNeedsBuild();
                    },
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: AppTheme.gray7,
                      size: 18,
                    ),
                  ),
                ),
              ),
            ),
            if (_showMemberSubmenu)
              Positioned(
                top: top,
                left: (() {
                  double l = left + panel1Width + 6;
                  if (l + panel2Width > screen.width - 8) {
                    l = screen.width - 8 - panel2Width;
                  }
                  return l < 8 ? 8.0 : l;
                })(),
                child: Material(
                  color: Colors.transparent,
                  child: _OutfitFilterPanelCard(
                    width: panel2Width,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: screen.height * 0.5),
                      child: ListView(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        children: <Widget>[
                          _OutfitFilterMenuTile(
                            label: '全部',
                            selected: _memberFilter == null,
                            onTap: () {
                              _setMemberFilter(null);
                              _hideMemberFilterPanel();
                            },
                          ),
                          for (final String name in _memberFilterNames)
                            _OutfitFilterMenuTile(
                              label: name,
                              selected: _memberFilter == name,
                              onTap: () {
                                _setMemberFilter(name);
                                _hideMemberFilterPanel();
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    overlay.insert(_filterPanelEntry!);
  }

  String get _emptyMessage {
    if (widget.savedOnly) {
      if (_memberFilter != null && _rows.isNotEmpty) {
        return '该成员下暂无保存的穿搭';
      }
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
              for (final OutfitHistoryRow r in _visibleRows)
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
    final Widget tabBar = TabBar(
      controller: _tabController,
      onTap: _onSceneTabTapped,
      isScrollable: true,
      padding: EdgeInsets.zero,
      tabAlignment: TabAlignment.start,
      labelColor: AppTheme.brand,
      unselectedLabelColor: AppTheme.gray7,
      indicatorColor: AppTheme.brand,
      dividerColor: Colors.transparent,
      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      labelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      tabs: tabs,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Material(
          color: Colors.white,
          child: Row(
            children: <Widget>[
              if (widget.savedOnly) ...<Widget>[
                Semantics(
                  button: true,
                  label: '筛选',
                  child: Padding(
                    padding: const EdgeInsets.only(left: 0, right: 4),
                    child: _OutfitLibraryFilterIconButton(
                      key: _filterButtonKey,
                      active: _memberFilter != null,
                      onTap: _toggleMemberFilterPanel,
                    ),
                  ),
                ),
              ],
              Expanded(child: tabBar),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppTheme.brand,
            onRefresh: () => _load(isPullRefresh: true),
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
                : _visibleRows.isEmpty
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

/// 外圈圆形 + 内三条横线，无文字（穿搭库筛选入口）。
class _OutfitLibraryFilterIconButton extends StatelessWidget {
  const _OutfitLibraryFilterIconButton({
    super.key,
    required this.onTap,
    this.active = false,
  });

  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final Color c = active ? AppTheme.brand : AppTheme.gray8;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: CustomPaint(
              size: const Size(24, 24),
              painter: _HamburgerInCirclePainter(color: c),
            ),
          ),
        ),
      ),
    );
  }
}

class _HamburgerInCirclePainter extends CustomPainter {
  _HamburgerInCirclePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double radius = size.width / 2 - 1;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final Paint line = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final double halfW = size.width * 0.2;
    final double cx = size.width / 2;
    for (int i = 0; i < 3; i++) {
      final double dy = size.height / 2 + (i - 1.0) * 4.0;
      canvas.drawLine(Offset(cx - halfW, dy), Offset(cx + halfW, dy), line);
    }
  }

  @override
  bool shouldRepaint(covariant _HamburgerInCirclePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _OutfitFilterPanelCard extends StatelessWidget {
  const _OutfitFilterPanelCard({
    required this.width,
    required this.child,
  });

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.gray3),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _OutfitFilterMenuTile extends StatelessWidget {
  const _OutfitFilterMenuTile({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.trailing,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0x142E6CF6) : Colors.white,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 42,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? AppTheme.brand : AppTheme.gray10,
                    ),
                  ),
                ),
                if (trailing case final Widget t) t,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OutfitListSnapshot {
  const _OutfitListSnapshot({
    required this.rows,
    required this.garmentById,
  });

  final List<OutfitHistoryRow> rows;
  final Map<String, Garment> garmentById;
}
