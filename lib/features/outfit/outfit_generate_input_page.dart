import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/ai/coze_outfit_recommendation_service.dart';
import '../../core/ai/outfit_recommendation_credentials.dart';
import '../../core/ai/outfit_recommendation_payload.dart';
import '../../core/family/member_options.dart';
import '../../core/router/app_routes.dart';
import '../wardrobe/wardrobe_library_route_args.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../core/wardrobe/garment_constants.dart';
import '../../core/weather/weather_city_store.dart';
import '../../core/weather/weather_snapshot_cache.dart';
import '../../data/models/garment.dart';
import '../../data/models/outfit_recommendation_result.dart';
import '../../data/models/weather_snapshot.dart';
import '../../data/repositories/garment_repository.dart';
import '../../data/repositories/outfit_history_repository.dart';
import '../../data/repositories/profile_repository.dart';
import '../../shared/mock/mock_data.dart' show WardrobeCategory, matchingScenes, wardrobeCategories;
import '../../shared/widgets/fitgenie_ui.dart';
import '../../shared/widgets/garment_signed_image.dart';
import '../wardrobe/weather_city_picker_sheet.dart';
import 'outfit_route_args.dart';
import 'outfit_wardrobe_filter.dart';

String _outfitHistoryNoteForBlock(OutfitBlock ob) {
  final String r = ob.reason.trim();
  final String ids = ob.garmentIds.join(',');
  if (r.isEmpty) {
    return 'garment_ids=$ids';
  }
  return '$r\ngarment_ids=$ids';
}

/// 与 prototype/outfit-generate-input.html 及 PRD v0.3 对齐。
class OutfitGenerateInputPage extends StatefulWidget {
  const OutfitGenerateInputPage({super.key});

  @override
  State<OutfitGenerateInputPage> createState() => _OutfitGenerateInputPageState();
}

class _OutfitGenDay {
  const _OutfitGenDay({
    required this.labelMoDay,
    required this.labelWeek,
    required this.icon,
    required this.tempLine,
  });

  final String labelMoDay;
  final String labelWeek;
  final String icon;
  final String tempLine;
}

class _OutfitGenerateInputPageState extends State<OutfitGenerateInputPage> {
  final WeatherCityStore _cityStore = WeatherCityStore();
  int _dayIndex = 0;
  String _city = '杭州';
  List<String> _memberChips = <String>['我'];
  String? _selectedMember;
  final Set<String> _scenes = <String>{matchingScenes.first};
  final Set<String> _slotOn = <String>{'衣服', '裤子', '鞋子'};
  final Map<String, List<Garment>> _locks = <String, List<Garment>>{};
  @override
  void initState() {
    super.initState();
    unawaited(_loadMembers());
    unawaited(_loadCity());
  }

  Future<void> _loadCity() async {
    final String c = await _cityStore.getSelectedCity();
    if (mounted) {
      setState(() => _city = c);
    }
  }

  Future<void> _loadMembers() async {
    final List<String> o = await MemberOptionsHelper.loadWardrobeHomeMemberChips();
    if (!mounted) {
      return;
    }
    setState(() {
      _memberChips = o.isNotEmpty ? o : <String>['我'];
      _selectedMember = _memberChips.isNotEmpty ? _memberChips.first : '我';
    });
  }

  String _selectedMemberName() {
    final String? s = _selectedMember;
    if (s != null && _memberChips.contains(s)) {
      return s;
    }
    return _memberChips.isNotEmpty ? _memberChips.first : '我';
  }

  WardrobeCategory? _wardrobeStyleForCategory(String name) {
    for (final WardrobeCategory c in wardrobeCategories) {
      if (c.name == name) {
        return c;
      }
    }
    return null;
  }

  List<_OutfitGenDay> _buildThreeDays() {
    final DateTime t0 = DateTime.now();
    final WeatherSnapshot? w = WeatherSnapshotCache.lastSuccess;
    final List<WeatherDailyItem> daily = w?.daily ?? <WeatherDailyItem>[];
    final List<_OutfitGenDay> out = <_OutfitGenDay>[];
    const List<String> wkNames = <String>['一', '二', '三', '四', '五', '六', '日'];
    for (int i = 0; i < 3; i++) {
      final DateTime d = DateTime(t0.year, t0.month, t0.day).add(Duration(days: i));
      final String moDay = '${d.month}/${d.day}';
      final String wk = '周${wkNames[d.weekday - 1]}';
      String icon = '⛅';
      String temp = '— / —';
      if (i < daily.length) {
        final WeatherDailyItem it = daily[i];
        icon = it.iconEmoji.isNotEmpty ? it.iconEmoji : icon;
        temp = it.tempRangeText;
      } else if (i == 0 && w != null) {
        icon = w.conditionEmoji ?? icon;
        final double? low = w.temperatureForAi ?? w.currentTempC;
        if (low != null) {
          temp = '${low.round()}°';
        }
      }
      out.add(
        _OutfitGenDay(
          labelMoDay: moDay,
          labelWeek: wk,
          icon: icon,
          tempLine: temp,
        ),
      );
    }
    return out;
  }

  DateTime? _outfitDateForIndex(int i) {
    final DateTime t0 = DateTime.now();
    return DateTime(t0.year, t0.month, t0.day).add(Duration(days: i));
  }

  void _openCityPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return WeatherCityPickerSheet(
          selectedCity: _city,
          onCitySelected: (String city) async {
            Navigator.of(ctx).pop();
            await _cityStore.setSelectedCity(city);
            if (mounted) {
              setState(() => _city = city);
            }
          },
        );
      },
    );
  }

  Future<void> _openPicker(String category) async {
    if (!_slotOn.contains(category)) {
      return;
    }
    final List<Garment> initial = _locks[category] ?? <Garment>[];
    final Set<String> initialIds = <String>{
      for (final Garment g in initial)
        if (g.id.isNotEmpty) g.id,
    };
    final List<Garment>? r = await Navigator.of(context).pushNamed<List<Garment>>(
      AppRoutes.wardrobeLibrary,
      arguments: WardrobeLibraryRouteArgs(
        initialCategory: category,
        pickerMode: true,
        memberLabel: _selectedMember,
        initialSelectedIds: initialIds,
      ),
    );
    if (r == null || !mounted) {
      return;
    }
    setState(() {
      if (r.isEmpty) {
        _locks.remove(category);
      } else {
        if (!_slotOn.contains(category)) {
          _slotOn.add(category);
        }
        _locks[category] = r;
      }
    });
  }

  Future<void> _generate() async {
    if (!SupabaseCredentials.isConfigured) {
      showFitGenieToast(context, '请配置并登录以生成穿搭', success: false);
      return;
    }
    final String? uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) {
      showFitGenieToast(context, '请先登录', success: false);
      return;
    }
    if (_scenes.isEmpty) {
      showFitGenieToast(context, '请至少选择一个场景', success: false);
      return;
    }
    if (_slotOn.isEmpty) {
      showFitGenieToast(context, '请至少选择一类本套包含的品类', success: false);
      return;
    }
    if (!OutfitRecommendationCredentials.isConfigured) {
      showFitGenieToast(
        context,
        '未配置 OUTFIT 推荐工作流，无法从本页真实生成。请在识别配置中设置 ENDPOINT/KEY',
        success: false,
      );
      return;
    }

    final OutfitRecommendationCancelToken cancelToken =
        OutfitRecommendationCancelToken();
    final GarmentRepository garmentRepo = GarmentRepository();
    await runWithBlockingLoading(
      context,
      '正在请求穿搭推荐…',
      () async {
        final List<Garment> raw = await garmentRepo.listForCurrentUser(
          onlyWearable: true,
          listViewOnly: true,
          limit: kOutfitWardrobeMaxItems,
        );
        if (!mounted || cancelToken.isCancelled) {
          return;
        }
        final List<Garment> wearable =
            filterGarmentsByMemberLabel(raw, _selectedMember);
        if (wearable.isEmpty) {
          showFitGenieToast(
            context,
            '当前成员下没有可穿衣物，或衣橱为空',
            success: false,
          );
          return;
        }
        final List<Garment> lockedRows = <Garment>[];
        for (final List<Garment> batch in _locks.values) {
          lockedRows.addAll(batch);
        }
        final List<Garment> wardrobeForPayload = lockedRows.isEmpty
            ? wearable
            : mergeLockedGarmentsIntoWardrobe(
                wearable,
                lockedPicks: lockedRows,
              );
        final String city = await _cityStore.getSelectedCity();
        final profile = await ProfileRepository().fetchCurrentProfile();
        if (!mounted || cancelToken.isCancelled) {
          return;
        }
        final WeatherSnapshot? w = WeatherSnapshotCache.lastSuccess;
        final List<String> sceneList = _scenes.toList()..sort();
        final String primary = sceneList.first;
        final Map<String, List<String>> locked = <String, List<String>>{};
        for (final MapEntry<String, List<Garment>> e in _locks.entries) {
          if (e.value.isNotEmpty) {
            locked[e.key] = e.value.map((Garment g) => g.id).toList();
          }
        }
        final DateTime? od = _outfitDateForIndex(_dayIndex);
        final Map<String, Object?> payload = OutfitRecommendationPayload.build(
          userId: uid,
          scene: primary,
          slotCategories: _slotOn,
          filterLabels: <String>{},
          wardrobe: wardrobeForPayload,
          profile: profile,
          weather: w,
          city: city,
          scenes: sceneList,
          outfitDate: od,
          lockedGarmentIdsByCategory: locked.isEmpty ? null : locked,
          memberLabel: _selectedMemberName(),
        );
        final CozeOutfitRecommendationService svc = CozeOutfitRecommendationService();
        final recResult = await svc.run(payload, cancelToken: cancelToken);
        if (!mounted || cancelToken.isCancelled) {
          return;
        }
        if (!recResult.ok || recResult.outfit == null) {
          if (cancelToken.isCancelled) {
            return;
          }
          showFitGenieToast(
            context,
            recResult.error ?? '推荐未返回有效结果',
            success: false,
          );
          return;
        }
        final OutfitBlock ob = recResult.outfit!;
        final List<Garment> found = await garmentRepo.listByIds(ob.garmentIds);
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
          showFitGenieToast(context, '未匹配到推荐中的衣物，请重试', success: false);
          return;
        }
        final String reason0 = ob.reason.trim().isNotEmpty
            ? ob.reason
            : '已根据你的选择更新搭配。';
        final OutfitGenerateSnapshot snap = OutfitGenerateSnapshot(
          primaryScene: primary,
          allScenes: sceneList,
          slotCategories: Set<String>.from(_slotOn),
          filterLabels: <String>{},
          lockedGarmentIdsByCategory: locked,
          outfitDate: od,
          memberLabel: _selectedMember,
          selectedDayIndex: _dayIndex,
          reason: reason0,
          recommendedGarments: ordered,
          outfitMeta: recResult.outfitMeta,
        );
        String? outfitHistoryId;
        if (SupabaseCredentials.isConfigured) {
          try {
            final OutfitHistoryRepository historyRepo =
                OutfitHistoryRepository();
            final String note = _outfitHistoryNoteForBlock(ob);
            final String t = (ob.title != null && ob.title!.trim().isNotEmpty)
                ? ob.title!.trim()
                : '$primary 搭配';
            outfitHistoryId = await historyRepo.insertOutfit(
              title: t,
              emoji: '👔',
              note: note,
              scene: primary,
              garmentIds: ob.garmentIds,
              outfitMeta: recResult.outfitMeta,
              reason: reason0,
            );
          } catch (_) {}
        }
        if (!mounted) {
          return;
        }
        // 使用 push 保留「生成前选择」页在栈中，结果页返回时可继续改条件再生成。
        await Navigator.of(context).pushNamed(
          AppRoutes.matchingCreate,
          arguments: MatchingCreateRouteArgs(
            fromOutfitInput: snap,
            outfitHistoryId: outfitHistoryId,
          ),
        );
      },
      cancelLabel: '取消',
      onCancelRequested: cancelToken.cancel,
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<_OutfitGenDay> days = _buildThreeDays();
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return FitGeniePageScaffold(
      title: '智能穿搭',
      showBack: true,
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(12, 12, 12, 16 + bottomInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _cityRow(),
                  const SizedBox(height: 12),
                  _dayRow(days),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SelectableTagRow(
                    labels: _memberChips,
                    selectedLabel: _selectedMemberName(),
                    onSelect: (String m) {
                      setState(() => _selectedMember = m);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    '场景（可多选 · 择一生成单套）',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.gray10,
                    ),
                  ),
                  const SizedBox(height: 8),
                  MultiSelectTagWrap(
                    labels: matchingScenes,
                    selectedLabels: _scenes,
                    onToggle: (String s) {
                      setState(() {
                        if (_scenes.contains(s)) {
                          _scenes.remove(s);
                        } else {
                          _scenes.add(s);
                        }
                      });
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    '本套品类',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.gray10,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Column(
                      children: <Widget>[
                        for (int i = 0; i < kGarmentCategories.length; i++)
                          _categoryRow(
                            kGarmentCategories[i],
                            isLast: i == kGarmentCategories.length - 1,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
      bottomBar: BottomActionContainer(
        child: TDButton(
          text: '生成穿搭',
          size: TDButtonSize.large,
          isBlock: true,
          theme: TDButtonTheme.primary,
          onTap: _generate,
        ),
      ),
    );
  }

  Widget _cityRow() {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 12, height: 1.3, color: AppTheme.gray7),
              children: <InlineSpan>[
                const TextSpan(text: '与首页天气同源'),
                const TextSpan(text: ' · '),
                TextSpan(
                  text: _city,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.gray10,
                  ),
                ),
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: _openCityPicker,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: AppTheme.brand,
          ),
          child: const Text(
            '换城',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppTheme.brand,
            ),
          ),
        ),
      ],
    );
  }

  Widget _dayRow(List<_OutfitGenDay> days) {
    return Row(
      children: List<Widget>.generate(3, (int i) {
        final _OutfitGenDay d = days[i];
        final bool on = _dayIndex == i;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: i == 0 ? 0 : 6,
              right: i == 2 ? 0 : 6,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => setState(() => _dayIndex = i),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  decoration: BoxDecoration(
                    color: on ? AppTheme.brandLight : AppTheme.gray1,
                    border: Border.all(
                      color: on ? AppTheme.brand : AppTheme.gray3,
                      width: on ? 1.5 : 1,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        d.labelMoDay,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: on ? AppTheme.brand : AppTheme.gray10,
                        ),
                      ),
                      Text(
                        d.labelWeek,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.gray7,
                        ),
                      ),
                      Text(
                        d.icon,
                        style: const TextStyle(fontSize: 20, height: 1.1),
                      ),
                      Text(
                        d.tempLine,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.gray8,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _categoryIconBlock(String category, bool on) {
    final WardrobeCategory? w = _wardrobeStyleForCategory(category);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: w?.backgroundColor ?? AppTheme.gray2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: on
              ? AppTheme.brand.withValues(alpha: 0.25)
              : AppTheme.gray3,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        w?.icon ?? '📦',
        style: const TextStyle(fontSize: 18, height: 1),
      ),
    );
  }

  Widget _categoryRow(String category, {required bool isLast}) {
    final String show = kCategoryShortLabel[category] ?? category;
    final bool on = _slotOn.contains(category);
    final List<Garment> locks = _locks[category] ?? <Garment>[];
    final WardrobeCategory? w = _wardrobeStyleForCategory(category);
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Container(
        decoration: BoxDecoration(
          color: on
              ? (w?.backgroundColor ?? AppTheme.brandLight)
              : AppTheme.gray1,
          border: Border.all(
            color: on
                ? AppTheme.brand.withValues(alpha: 0.3)
                : AppTheme.gray3,
            width: 1,
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: on
              ? <BoxShadow>[
                  BoxShadow(
                    color: AppTheme.brand.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                width: 3,
                color: on ? AppTheme.brand : AppTheme.gray5,
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: _categoryIconBlock(category, on),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        if (_slotOn.contains(category)) {
                          _slotOn.remove(category);
                          _locks.remove(category);
                        } else {
                          _slotOn.add(category);
                        }
                      });
                    },
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          show,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: on ? AppTheme.gray10 : AppTheme.gray6,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (on)
                Padding(
                  padding: const EdgeInsets.only(right: 10, top: 4, bottom: 4),
                  child: _rightSlot(locks, category),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rightSlot(List<Garment> locks, String category) {
    if (locks.isEmpty) {
      return InkWell(
        onTap: () => _openPicker(category),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text(
                '未指定',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.brand,
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppTheme.brand,
              ),
            ],
          ),
        ),
      );
    }
    if (locks.length > 1) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ...locks.map(
            (Garment g) => Padding(
              padding: const EdgeInsets.only(left: 4),
              child: _thumb(g, size: 28),
            ),
          ),
        ],
      );
    }
    final Garment g = locks.first;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _thumb(g, size: 28),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 100),
          child: Text(
            g.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
          ),
        ),
        GestureDetector(
          onTap: () {
            setState(() => _locks.remove(category));
          },
          child: const Padding(
            padding: EdgeInsets.only(left: 4),
            child: Text(
              '×',
              style: TextStyle(
                fontSize: 16,
                color: AppTheme.gray6,
                height: 1,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _thumb(Garment g, {double size = 28}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: size,
        height: size,
        child: g.listDisplayImagePath == null
            ? const ColoredBox(color: AppTheme.gray2)
            : GarmentSignedImage(
                imagePath: g.listDisplayImagePath,
                memCacheWidth: 300,
                filterQuality: FilterQuality.high,
              ),
      ),
    );
  }
}
