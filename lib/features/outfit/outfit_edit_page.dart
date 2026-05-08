import 'package:flutter/material.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/family/member_options.dart';
import '../../data/repositories/family_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/outfit_history_row.dart';
import '../../data/models/outfit_recommendation_result.dart';
import '../../data/repositories/outfit_history_repository.dart';
import '../../shared/mock/mock_data.dart' show matchingScenes;
import '../../shared/widgets/fitgenie_ui.dart';
import 'outfit_route_args.dart';

/// 与添加/编辑衣物表单中「归属人」等字段一致的选项。
const List<String> _kOutfitWarmthPickOptions = <String>[
  '很薄',
  '薄',
  '适中',
  '厚',
  '很厚',
];

class OutfitEditPage extends StatefulWidget {
  const OutfitEditPage({super.key, this.routeArgs});

  final OutfitEditRouteArgs? routeArgs;

  @override
  State<OutfitEditPage> createState() => _OutfitEditPageState();
}

class _OutfitEditPageState extends State<OutfitEditPage> {
  late final TextEditingController _title;
  late String _scene;
  late String _warmthLabel;
  List<String> _memberPickerOptions = <String>['我'];
  List<String> _selectedMembers = <String>[];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final OutfitHistoryRow? row = widget.routeArgs?.row;
    _title = TextEditingController(text: row?.title ?? '');
    _scene = row != null
        ? _initialScene(row)
        : matchingScenes.first;
    if (!matchingScenes.contains(_scene)) {
      _scene = matchingScenes.first;
    }
    final String? wl = row?.outfitMeta?.warmthLabel?.trim();
    _warmthLabel = (wl != null &&
            wl.isNotEmpty &&
            _kOutfitWarmthPickOptions.contains(wl))
        ? wl
        : (wl != null && wl.isNotEmpty ? wl : '适中');
    _selectedMembers = _initialMembers(row);
    // 先合并已选择的成员到选项中，避免第一次打开选择器时只显示"我"
    _memberPickerOptions = _selectedMembers.isNotEmpty 
        ? List<String>.from(_selectedMembers) 
        : <String>['我'];
    _loadMemberOptions();
  }

  List<String> _initialMembers(OutfitHistoryRow? row) {
    final String? raw = row?.outfitMeta?.memberLabel?.trim();
    if (raw == null || raw.isEmpty) {
      return <String>[];
    }
    return raw
        .split(RegExp(r'[、,，]'))
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
  }

  String _initialScene(OutfitHistoryRow row) {
    final String? s = row.scene?.trim();
    if (s != null && s.isNotEmpty && matchingScenes.contains(s)) {
      return s;
    }
    for (final String x in row.outfitMeta?.outfitStyles ?? const <String>[]) {
      final String t = x.trim();
      if (matchingScenes.contains(t)) {
        return t;
      }
    }
    return matchingScenes.first;
  }

  /// 拉取成员选项。进入本页时 [syncHousehold] 为 true；弹窗内刷新为 false，避免重复跑家庭同步拖慢列表。
  Future<List<String>> _fetchMemberPickerOptions({
    bool syncHousehold = true,
  }) async {
    final FamilyRepository repo = FamilyRepository();
    if (syncHousehold) {
      await repo.trySyncFromLocalPrefs();
    }
    List<String> next = await MemberOptionsHelper.loadWardrobeHomeMemberChips();
    final OutfitHistoryRow? row = widget.routeArgs?.row;
    if (row != null) {
      for (final String m in _initialMembers(row)) {
        final String t = m.trim();
        if (t.isNotEmpty && !next.contains(t)) {
          next = <String>[...next, t];
        }
      }
    }
    for (final String m in List<String>.from(_selectedMembers)) {
      final String t = m.trim();
      if (t.isNotEmpty && !next.contains(t)) {
        next = <String>[...next, t];
      }
    }
    if (next.isEmpty) {
      next = <String>['我'];
    }
    return next;
  }

  /// 与衣帽首页成员筛选一致（含去重与重名区分），并在合并后再过滤已选项。
  Future<void> _loadMemberOptions() async {
    final List<String> next = await _fetchMemberPickerOptions();
    if (!mounted) {
      return;
    }
    setState(() {
      _memberPickerOptions = next;
      _selectedMembers = _selectedMembers
          .where((String m) => _memberPickerOptions.contains(m))
          .toList();
    });
  }

  OutfitMeta _composeMeta(OutfitHistoryRow row) {
    final OutfitMeta? b = row.outfitMeta;
    final List<String> styles = <String>[_scene];
    final String mem =
        _selectedMembers.isEmpty ? '' : _selectedMembers.join('、');
    final String wl = _warmthLabel.trim();
    if (b == null) {
      return OutfitMeta(
        outfitStyles: styles,
        memberLabel: mem.isEmpty ? null : mem,
        warmthLabel: wl.isEmpty ? null : wl,
      );
    }
    return OutfitMeta(
      scene: b.scene,
      scenes: b.scenes,
      sceneDisplay: b.sceneDisplay,
      outfitStyles: styles,
      memberLabel: mem.isEmpty ? null : mem,
      warmthLabel: wl.isEmpty ? null : wl,
      warmthSummary: b.warmthSummary,
      items: b.items,
    );
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickFromSheet({
    required String title,
    required List<String> options,
    required String current,
    required ValueChanged<String> onChanged,
    double heightFraction = 0.45,
    String? hint,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        final MediaQueryData mq = MediaQuery.of(ctx);
        return Padding(
          padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
          child: Container(
            height: mq.size.height * heightFraction,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: Row(
                      children: <Widget>[
                        const SizedBox(width: 8, height: 48),
                        Expanded(
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.gray10,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppTheme.gray7,
                          ),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  if (hint != null && hint.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Text(
                        hint,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.gray7.withValues(alpha: 0.95),
                          height: 1.3,
                        ),
                      ),
                    ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: options.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const Divider(height: 1),
                      itemBuilder: (BuildContext context, int index) {
                        final String opt = options[index];
                        final bool selected =
                            current.isNotEmpty && opt == current;
                        return ListTile(
                          title: Text(
                            opt,
                            style: TextStyle(
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                              color: AppTheme.gray10,
                            ),
                          ),
                          trailing: selected
                              ? const Icon(
                                  Icons.check_rounded,
                                  color: AppTheme.brand,
                                )
                              : null,
                          onTap: () {
                            onChanged(opt);
                            Navigator.of(ctx).pop();
                            showFitGenieToast(context, '已选择 $opt');
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showScenePicker() async {
    await _pickFromSheet(
      title: '选择场景',
      options: matchingScenes,
      current: _scene,
      hint: '与穿搭库顶部分类一致；保存后会写入穿搭记录与风格标签。',
      onChanged: (String v) => setState(() => _scene = v),
    );
  }

  Future<void> _showWarmthPicker() async {
    await _pickFromSheet(
      title: '选择温暖度',
      options: _kOutfitWarmthPickOptions,
      current: _kOutfitWarmthPickOptions.contains(_warmthLabel)
          ? _warmthLabel
          : '',
      heightFraction: 0.5,
      hint: '与衣物编辑中的「很薄—很厚」档位一致；仅保存标签文案。',
      onChanged: (String v) => setState(() => _warmthLabel = v),
    );
  }

  Future<void> _showMemberPicker() async {
    final Set<String> initial = _selectedMembers.toSet();
    final Set<String>? out = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return _OutfitMemberMultiPickSheet(
          initialSelection: initial,
          initialOptions: List<String>.from(_memberPickerOptions),
          fetchOptions: () => _fetchMemberPickerOptions(syncHousehold: false),
          onOptionsRefreshed: (List<String> fresh) {
            if (mounted) {
              setState(() => _memberPickerOptions = fresh);
            }
          },
        );
      },
    );
    if (!mounted || out == null || out.isEmpty) {
      return;
    }
    final List<String> ordered = <String>[];
    for (final String o in _memberPickerOptions) {
      if (out.contains(o)) {
        ordered.add(o);
      }
    }
    for (final String p in out) {
      if (!ordered.contains(p)) {
        ordered.add(p);
      }
    }
    setState(() => _selectedMembers = ordered);
    showFitGenieToast(
      context,
      '已选 ${ordered.length} 人：${ordered.join('、')}',
    );
  }

  Future<void> _onSave() async {
    if (_title.text.trim().isEmpty) {
      showFitGenieToast(context, '请输入标题');
      return;
    }
    final OutfitEditRouteArgs? args = widget.routeArgs;
    if (args == null) {
      return;
    }
    if (_selectedMembers.isEmpty) {
      showFitGenieToast(context, '请至少选择一名归属人');
      return;
    }
    setState(() => _saving = true);
    final OutfitHistoryRow? updated =
        await OutfitHistoryRepository().updateOutfitDetails(
      id: args.row.id,
      title: _title.text,
      scene: _scene,
      outfitMeta: _composeMeta(args.row),
    );
    if (!mounted) {
      return;
    }
    setState(() => _saving = false);
    if (updated != null) {
      Navigator.of(context).pop(updated);
    } else {
      showFitGenieToast(context, '保存失败，请检查网络后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final OutfitEditRouteArgs? args = widget.routeArgs;
    if (args == null) {
      return FitGeniePageScaffold(
        title: '编辑穿搭',
        showBack: true,
        body: const Center(
          child: Text('暂无数据', style: TextStyle(color: AppTheme.gray7)),
        ),
      );
    }

    return PopScope(
      canPop: !_saving,
      child: FitGeniePageScaffold(
        title: '编辑穿搭',
        showBack: true,
        rightText: _saving ? '保存中' : '完成',
        onRightTap: _saving ? null : _onSave,
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
          child: SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const _OutfitEditFieldLabel('标题 *'),
                TDInput(
                  controller: _title,
                  hintText: '请输入穿搭标题',
                  showBottomDivider: false,
                  backgroundColor: Colors.white,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 20),
                const _OutfitEditFieldLabel('场景 *'),
                _OutfitEditFakeSelectTile(
                  value: _scene,
                  onTap: _saving ? () {} : _showScenePicker,
                ),
                const SizedBox(height: 20),
                const _OutfitEditFieldLabel('归属人 *（可多选）'),
                _OutfitEditFakeSelectTile(
                  value: _selectedMembers.isEmpty
                      ? '请选择'
                      : _selectedMembers.join('、'),
                  onTap: _saving ? () {} : _showMemberPicker,
                ),
                const SizedBox(height: 20),
                const _OutfitEditFieldLabel('温暖度 *'),
                _OutfitEditFakeSelectTile(
                  value: _warmthLabel.isEmpty ? '请选择' : _warmthLabel,
                  onTap: _saving ? () {} : _showWarmthPicker,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OutfitMemberMultiPickSheet extends StatefulWidget {
  const _OutfitMemberMultiPickSheet({
    required this.initialSelection,
    required this.initialOptions,
    required this.fetchOptions,
    required this.onOptionsRefreshed,
  });

  final Set<String> initialSelection;
  final List<String> initialOptions;
  final Future<List<String>> Function() fetchOptions;
  final ValueChanged<List<String>> onOptionsRefreshed;

  @override
  State<_OutfitMemberMultiPickSheet> createState() =>
      _OutfitMemberMultiPickSheetState();
}

class _OutfitMemberMultiPickSheetState extends State<_OutfitMemberMultiPickSheet> {
  late List<String> _options;
  late Set<String> _local;

  @override
  void initState() {
    super.initState();
    _options = List<String>.from(widget.initialOptions);
    _local = Set<String>.from(widget.initialSelection);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    final List<String> fresh = await widget.fetchOptions();
    if (!mounted) {
      return;
    }
    widget.onOptionsRefreshed(fresh);
    setState(() => _options = fresh);
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData mq = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: Container(
        height: mq.size.height * 0.55,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 4, 0),
                child: Row(
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppTheme.gray7,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Expanded(
                      child: Text(
                        '选择归属人（可多选）',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.gray10,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        if (_local.isEmpty) {
                          showFitGenieToast(
                            context,
                            '请至少选一名归属人',
                          );
                          return;
                        }
                        Navigator.of(context).pop<Set<String>>(
                          Set<String>.from(_local),
                        );
                      },
                      child: const Text('完成'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: _options.length,
                  separatorBuilder: (BuildContext context, int index) =>
                      const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final String m = _options[index];
                    final bool on = _local.contains(m);
                    return CheckboxListTile(
                      value: on,
                      title: Text(
                        m,
                        style: const TextStyle(color: AppTheme.gray10),
                      ),
                      activeColor: AppTheme.brand,
                      onChanged: (bool? v) {
                        setState(() {
                          if (v == true) {
                            _local.add(m);
                          } else {
                            _local.remove(m);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutfitEditFieldLabel extends StatelessWidget {
  const _OutfitEditFieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: AppTheme.gray10,
        ),
      ),
    );
  }
}

class _OutfitEditFakeSelectTile extends StatelessWidget {
  const _OutfitEditFakeSelectTile({
    required this.value,
    required this.onTap,
  });

  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppTheme.gray1,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  color: AppTheme.gray10,
                ),
              ),
            ),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              color: AppTheme.gray7,
            ),
          ],
        ),
      ),
    );
  }
}
