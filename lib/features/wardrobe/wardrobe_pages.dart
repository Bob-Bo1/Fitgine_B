import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/ai/coze_weather_service.dart';
import '../../core/ai/dashscope_credentials.dart';
import '../../core/ai/garment_recognition_service.dart';
import '../../core/ai/qwen_master_image_service.dart';
import '../../core/ai/recognition_credentials.dart';
import '../../core/ai/weather_credentials.dart';
import '../../core/router/app_routes.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../core/wardrobe/default_garment_taxonomy.dart';
import '../../core/wardrobe/garment_constants.dart';
import '../../core/wardrobe/garment_image_processing.dart';
import '../../core/wardrobe/wardrobe_list_cache.dart';
import '../../data/repositories/family_repository.dart';
import '../../data/repositories/garment_taxonomy_repository.dart';
import '../../data/models/app_profile.dart';
import '../../data/models/app_family_member.dart';
import '../../data/models/garment.dart';
import '../../data/models/weather_snapshot.dart';
import '../../data/weather_city_options.dart';
import '../../data/models/garment_recognition_result.dart';
import '../../data/repositories/garment_repository.dart';
import '../../data/repositories/profile_repository.dart';
import '../../shared/mock/mock_data.dart';
import '../../shared/widgets/fitgenie_ui.dart';
import '../../shared/widgets/garment_signed_image.dart';
import '../../core/cache/user_managed_cache.dart';
import '../../core/family/member_options.dart';
import '../../core/weather/weather_city_store.dart';
import '../../core/wardrobe/outfit_slot_store.dart';
import '../../core/family/post_login_prefs.dart';
import 'weather_city_picker_sheet.dart';

enum _RecognitionPhase {
  recognizing,
  succeeded,
  failed,
  manualNoEndpoint,
  /// 用户关闭「AI 识别」：不上传万相/Coze，原图即主图，参数手写。
  manualNoAi,
}

enum _AddClothesStepVisual {
  /// 尚未到达：灰底灰字
  upcoming,

  /// 当前步骤：品牌色强调
  current,

  /// 已完成：品牌色（圆点与「当前」同风格，文案略轻）
  done,
}

String? _matchOptionLabel(String raw, List<String> options) {
  final String s = raw.trim();
  if (s.isEmpty) {
    return null;
  }
  for (final String o in options) {
    if (o == s || o.contains(s) || s.contains(o)) {
      return o;
    }
  }
  return null;
}

class WardrobeHomePage extends StatefulWidget {
  const WardrobeHomePage({super.key});

  @override
  State<WardrobeHomePage> createState() => _WardrobeHomePageState();
}

class _WardrobeHomePageState extends State<WardrobeHomePage> {
  List<String> _memberOptions = <String>[];
  String _member = '';
  String _filter = homeFilterOptions.first;
  /// 标题栏左上展示：与 [profiles] / 本机一致。
  String? _headerUserName;

  final GarmentRepository _garmentRepository = GarmentRepository();
  final ProfileRepository _profileRepository = ProfileRepository();
  final WeatherCityStore _weatherCityStore = WeatherCityStore();
  final OutfitSlotStore _outfitSlotStore = OutfitSlotStore();
  final CozeWeatherService _cozeWeatherService = CozeWeatherService();
  Set<String> _outfitSlots = <String>{'衣服', '裤子', '鞋子'};
  Map<String, int> _categoryCounts = <String, int>{};
  bool _categoryCountsLoading = true;

  WeatherSnapshot? _weatherSnapshot;
  bool _weatherLoading = true;
  String? _weatherError;
  String _selectedCity = kDefaultWeatherCity;

  @override
  void initState() {
    super.initState();
    _loadOutfitSlots();
    _initCityAndData();
    _loadMemberOptions();
  }

  Future<void> _loadMemberOptions() async {
    String? headerName;
    if (SupabaseCredentials.isConfigured) {
      final AppProfile? p = await _profileRepository.fetchCurrentProfile();
      headerName = p?.displayName?.trim();
    }
    if (headerName == null || headerName.isEmpty) {
      final String? n = await PostLoginPrefs.getMyDisplayName();
      if (n != null && n.trim().isNotEmpty) {
        headerName = n.trim();
      }
    }
    if ((headerName == null || headerName.isEmpty) &&
        SupabaseCredentials.isConfigured) {
      final String? email = Supabase.instance.client.auth.currentUser?.email;
      if (email != null && email.isNotEmpty) {
        final int at = email.indexOf('@');
        headerName = at > 0 ? email.substring(0, at) : email;
      }
    }
    final List<String> next =
        await MemberOptionsHelper.loadWardrobeHomeMemberChips();
    if (!mounted) {
      return;
    }
    setState(() {
      _headerUserName = headerName;
      _memberOptions = next;
      if (_memberOptions.isEmpty) {
        _member = '';
      } else if (!_memberOptions.contains(_member)) {
        _member = _memberOptions.first;
      }
    });
  }

  Future<void> _loadOutfitSlots() async {
    final Set<String> s = await _outfitSlotStore.getSlots();
    if (mounted) {
      setState(() => _outfitSlots = s);
    }
  }

  Future<void> _initCityAndData() async {
    final String c = await _weatherCityStore.getSelectedCity();
    if (mounted) {
      setState(() => _selectedCity = c);
    }
    await _reloadWardrobeData();
  }

  Future<void> _reloadWardrobeData() async {
    await Future.wait<void>(<Future<void>>[
      _loadCategoryCounts(),
      _loadWeather(),
      _loadMemberOptions(),
    ]);
  }

  Future<void> _loadWeather() async {
    if (!WeatherCredentials.isConfigured) {
      if (mounted) {
        setState(() {
          _weatherSnapshot = WeatherSnapshot.fallbackMock();
          _weatherLoading = false;
          _weatherError = null;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _weatherLoading = true;
        _weatherError = null;
      });
    }
    try {
      final WeatherSnapshot snap =
          await _cozeWeatherService.fetchForCity(_selectedCity);
      if (!mounted) {
        return;
      }
      setState(() {
        _weatherSnapshot = snap;
        _weatherLoading = false;
        _weatherError = null;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _weatherSnapshot = WeatherSnapshot.fallbackMock();
        _weatherLoading = false;
        _weatherError = '天气服务暂不可用，已显示占位数据';
      });
    }
  }

  Future<void> _showCityPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        return WeatherCityPickerSheet(
          selectedCity: _selectedCity,
          onCitySelected: (String city) async {
            Navigator.of(ctx).pop();
            await _weatherCityStore.setSelectedCity(city);
            if (mounted) {
              setState(() => _selectedCity = city);
              await _loadWeather();
            }
          },
        );
      },
    );
  }

  /// API 返回的地区文案与当前所选城市明显不同时，作为副标题展示。
  String? _apiLocationSubtitle(WeatherSnapshot s) {
    final String sel = _selectedCity.trim();
    final String? lab = s.locationLabel?.trim();
    if (lab == null || lab.isEmpty) {
      return null;
    }
    if (lab == sel || lab.contains(sel)) {
      return null;
    }
    return lab;
  }

  Widget _buildWeatherCityHeader() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: WeatherCredentials.isConfigured ? _showCityPicker : null,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: <Widget>[
              const Text(
                '天气 · ',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.white70,
                ),
              ),
              Text(
                _selectedCity,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              if (WeatherCredentials.isConfigured) ...<Widget>[
                const SizedBox(width: 2),
                const Icon(
                  Icons.arrow_drop_down_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _insightBodyText() {
    final WeatherSnapshot? s = _weatherSnapshot;
    if (s == null || _weatherLoading) {
      return '加载中…';
    }
    final String? t = s.insightText?.trim();
    if (t != null && t.isNotEmpty) {
      return t;
    }
    return weatherInsightClientFallback(s.currentTempC ?? s.temperatureForAi);
  }

  Future<void> _loadCategoryCounts() async {
    if (!SupabaseCredentials.isConfigured) {
      if (mounted) {
        setState(() => _categoryCountsLoading = false);
      }
      return;
    }
    try {
      final Map<String, int> next = await _garmentRepository.categoryCounts();
      if (!mounted) {
        return;
      }
      setState(() {
        _categoryCounts = next;
        _categoryCountsLoading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _categoryCountsLoading = false);
    }
  }

  String _categoryCountLabel(WardrobeCategory item) {
    if (!SupabaseCredentials.isConfigured) {
      return item.count;
    }
    if (_categoryCountsLoading) {
      return '…';
    }
    final int n = _categoryCounts[item.name] ?? 0;
    return '$n件';
  }

  @override
  Widget build(BuildContext context) {
    return FitGeniePageScaffold(
      title: SupabaseCredentials.isConfigured ? 'FitGenie' : null,
      leading: SupabaseCredentials.isConfigured &&
              _headerUserName != null &&
              _headerUserName!.isNotEmpty
          ? Text(_headerUserName!)
          : null,
      rightAction: SupabaseCredentials.isConfigured
          ? IconButton(
              icon: const Icon(Icons.logout_rounded, size: 22),
              color: AppTheme.gray10,
              tooltip: '退出登录',
              onPressed: () async {
                await PostLoginPrefs.clearAll();
                await Supabase.instance.client.auth.signOut();
              },
            )
          : null,
      body: Stack(
        children: <Widget>[
          RefreshIndicator(
            color: AppTheme.brand,
            onRefresh: _reloadWardrobeData,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (SupabaseCredentials.isConfigured) _buildSupabaseCacheRow(),
                  if (SupabaseCredentials.isConfigured) const SizedBox(height: 12),
                  _buildWeatherCard(),
                  const SizedBox(height: 12),
                  _buildInsightBar(),
                  const SizedBox(height: 12),
                  _buildFilterPanel(),
                  const SizedBox(height: 12),
                  _buildCategoryGrid(),
                  const SizedBox(height: 12),
                  _buildWardrobeFamilyOutfitStatsEntry(),
                  const SizedBox(height: 12),
                  _buildWardrobeFamilyShareEntry(),
                  if (SupabaseCredentials.isConfigured) const SizedBox(height: 12),
                  if (SupabaseCredentials.isConfigured) _buildTaxonomyEntry(),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomBar: BottomActionContainer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildOutfitSlotRow(),
            const SizedBox(height: 12),
            TDButton(
              text: '一键生成今日穿搭',
              size: TDButtonSize.large,
              isBlock: true,
              theme: TDButtonTheme.primary,
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.matchingCreate);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 穿搭槽位：单行五格，选中仅通过底色与描边区分（无勾选图标）。
  Widget _buildOutfitSlotRow() {
    return Row(
      children: kGarmentCategories.map((String slot) {
        final bool on = _outfitSlots.contains(slot);
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () async {
                  final Set<String> next = Set<String>.from(_outfitSlots);
                  if (on) {
                    next.remove(slot);
                  } else {
                    next.add(slot);
                  }
                  if (next.isEmpty) {
                    showFitGenieToast(context, '请至少保留一类');
                    return;
                  }
                  await _outfitSlotStore.setSlots(next);
                  if (mounted) {
                    setState(() => _outfitSlots = next);
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on
                        ? AppTheme.brandLight
                        : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: on ? AppTheme.brand : AppTheme.gray5,
                      width: on ? 1.5 : 1,
                    ),
                  ),
                  child: Text(
                    slot,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                      color: on ? AppTheme.brand : AppTheme.gray8,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildWeatherCard() {
    if (_weatherLoading || _weatherSnapshot == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(18),
        ),
        height: 200,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _buildWeatherCityHeader(),
            const Expanded(
              child: Center(
                child: TDLoading(
                  size: TDLoadingSize.medium,
                  icon: TDLoadingIcon.circle,
                  iconColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final WeatherSnapshot s = _weatherSnapshot!;
    final String? apiSub = _apiLocationSubtitle(s);
    final List<WeatherDailyItem> days = List<WeatherDailyItem>.from(s.daily);
    while (days.length < 3) {
      days.add(
        const WeatherDailyItem(
          dayLabel: '—',
          iconEmoji: '⛅',
          tempRangeText: '--',
        ),
      );
    }
    final List<WeatherDailyItem> rowDays = days.take(3).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _buildWeatherCityHeader(),
          if (_weatherError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                _weatherError!,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ),
          if (apiSub != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              apiSub,
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
          if (apiSub != null || _weatherError != null)
            const SizedBox(height: 4)
          else
            const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  s.currentTempC != null
                      ? '${s.currentTempC!.round()}°C'
                      : '--°C',
                  style: const TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w300,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                s.conditionEmoji ?? '☀️',
                style: const TextStyle(fontSize: 42),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: <Widget>[
              Text(
                '🌤️ ${s.conditionText ?? '—'}',
                style: const TextStyle(fontSize: 14, color: Colors.white),
              ),
              if (s.windText != null && s.windText!.trim().isNotEmpty)
                Text(
                  '💨 ${s.windText!.trim()}',
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                ),
              if (s.humidityPercent != null)
                Text(
                  '💧 湿度 ${s.humidityPercent}%',
                  style: const TextStyle(fontSize: 14, color: Colors.white),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.2)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: rowDays
                .map(
                  (WeatherDailyItem item) => Column(
                    children: <Widget>[
                      Text(
                        item.dayLabel,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.iconEmoji,
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.tempRangeText,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightBar() {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  '今日搭配提醒',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.gray10,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _insightBodyText(),
                  style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
                ),
              ],
            ),
          ),
          const TDTag(
            'AI 建议',
            theme: TDTagTheme.primary,
            isLight: true,
            shape: TDTagShape.round,
          ),
        ],
      ),
    );
  }

  Widget _buildSupabaseCacheRow() {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: <Widget>[
          const Icon(Icons.storage_outlined, size: 20, color: AppTheme.gray7),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              '云端数据与图片会缓存在本机，下次进入先显示缓存再与服务器同步',
              style: TextStyle(fontSize: 12, color: AppTheme.gray7),
            ),
          ),
          TextButton(
            onPressed: () async {
              final bool? ok = await showDialog<bool>(
                context: context,
                builder: (BuildContext ctx) {
                  return AlertDialog(
                    title: const Text('清除本地缓存'),
                    content: const Text(
                      '将删除已保存的衣帽库、家庭管理与网络图片缓存，不影响云端数据。下次进入会重新下载。',
                    ),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: const Text('取消'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('清除'),
                      ),
                    ],
                  );
                },
              );
              if (ok == true) {
                await UserManagedCache.clearAll();
                if (!mounted) {
                  return;
                }
                showFitGenieToast(context, '已清除本地缓存', success: true);
                await _reloadWardrobeData();
              }
            },
            child: const Text('清除'),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterPanel() {
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '成员',
            style: TextStyle(fontSize: 12, color: AppTheme.gray7),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: SelectableTagRow(
                  labels: _memberOptions,
                  selectedLabel: _member,
                  onSelect: (String value) {
                    setState(() => _member = value);
                  },
                ),
              ),
              const SizedBox(width: 8),
              TDButton(
                text: '成员管理',
                type: TDButtonType.outline,
                theme: TDButtonTheme.primary,
                size: TDButtonSize.small,
                onTap: () async {
                  await Navigator.of(context).pushNamed(AppRoutes.familyManage);
                  if (mounted) {
                    await _loadMemberOptions();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            '季节 / 场景 / 风格',
            style: TextStyle(fontSize: 12, color: AppTheme.gray7),
          ),
          const SizedBox(height: 8),
          SelectableTagRow(
            labels: homeFilterOptions,
            selectedLabel: _filter,
            onSelect: (String value) {
              setState(() => _filter = value);
              showFitGenieToast(context, '已切换到$value');
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryGrid() {
    return Column(
      children: <Widget>[
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 2.07,
          ),
          itemCount: wardrobeCategories.length,
          itemBuilder: (BuildContext context, int index) {
            final WardrobeCategory item = wardrobeCategories[index];
            return InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                if (!SupabaseCredentials.isConfigured) {
                  showFitGenieToast(context, '请先配置 Supabase 后再查看分类衣物');
                  return;
                }
                Navigator.of(context)
                    .pushNamed(
                      AppRoutes.wardrobeLibrary,
                      arguments: item.name,
                    )
                    .then((_) => _reloadWardrobeData());
              },
              child: SurfaceCard(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: item.backgroundColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        item.icon,
                        style: const TextStyle(fontSize: 22),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            item.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.gray10,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _categoryCountLabel(item),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.gray7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        TDButton(
          text: '衣帽库',
          type: TDButtonType.outline,
          theme: TDButtonTheme.primary,
          size: TDButtonSize.large,
          isBlock: true,
          iconWidget: const Text('🧺', style: TextStyle(fontSize: 18)),
          onTap: () => Navigator.of(context)
              .pushNamed(AppRoutes.wardrobeLibrary)
              .then((_) => _reloadWardrobeData()),
        ),
      ],
    );
  }

  /// 自家庭管理页迁入：入口在衣帽库按钮下方，行为不变。
  Widget _buildWardrobeFamilyOutfitStatsEntry() {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.of(context).pushNamed(AppRoutes.memberStat),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Text('📊'),
                      SizedBox(width: 8),
                      Text(
                        '家庭穿搭统计',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: Colors.white70),
              ],
            ),
            SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: _WardrobeStatsKpi(value: '42', label: '本月穿搭'),
                ),
                Expanded(
                  child: _WardrobeStatsKpi(value: '8', label: '常用单品'),
                ),
                Expanded(
                  child: _WardrobeStatsKpi(value: '3', label: '风格偏好'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaxonomyEntry() {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        Navigator.of(context).pushNamed(AppRoutes.garmentTaxonomy);
      },
      child: SurfaceCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            const Icon(Icons.tune_rounded, color: AppTheme.brand, size: 22),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '编辑衣物类型 / 关键属性表',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '按家庭保存，添加衣物时的候选项',
                    style: TextStyle(fontSize: 13, color: AppTheme.gray7),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppTheme.gray6),
          ],
        ),
      ),
    );
  }

  Widget _buildWardrobeFamilyShareEntry() {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showFitGenieToast(context, '已打开家庭穿搭方案分享原型'),
      child: SurfaceCard(
        padding: const EdgeInsets.all(16),
        child: const Row(
          children: <Widget>[
            _WardrobeShareIcon(),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '分享家庭穿搭方案',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '将搭配方案分享给所有成员',
                    style: TextStyle(fontSize: 13, color: AppTheme.gray7),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppTheme.gray6),
          ],
        ),
      ),
    );
  }
}

/// 与家庭管理页原「家庭穿搭统计」KPI 样式一致（私有组件）。
class _WardrobeStatsKpi extends StatelessWidget {
  const _WardrobeStatsKpi({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          value,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Colors.white70),
        ),
      ],
    );
  }
}

class _WardrobeShareIcon extends StatelessWidget {
  const _WardrobeShareIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEE),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: const Text('📤', style: TextStyle(fontSize: 24)),
    );
  }
}

class AddClothesPage extends StatefulWidget {
  const AddClothesPage({
    super.key,
    this.editingGarmentId,
    this.editingGarment,
    this.initialPreviewImageBytes,
  });

  /// 非空时进入编辑；优先 [editingGarment] 快照，仅 id 时从云端拉取并预填。
  final String? editingGarmentId;
  final Garment? editingGarment;
  final Uint8List? initialPreviewImageBytes;

  @override
  State<AddClothesPage> createState() => _AddClothesPageState();
}

class _AddClothesPageState extends State<AddClothesPage> {
  final TextEditingController _sizeController = TextEditingController();

  final Set<String> _selectedSeasons = <String>{};
  final Set<String> _selectedStyles = <String>{};
  final Set<String> _selectedFrequency = <String>{};
  final Set<String> _selectedWashStatus = <String>{};

  double _warmth = 0.6;

  /// 与衣帽首页成员选项一致，不含「全部成员」；初始占位，[initState] 会异步拉真实成员。
  List<String> _memberPickerOptions = <String>['我'];

  String _selectedMember = '我';

  /// 为 null 表示尚未选择（保存前必选）。
  String? _garmentCategory;

  /// 默认开启；关闭后选图不走万相/Coze，原图即主图，参数由用户填写。
  bool _aiRecognitionEnabled = true;

  String? _selectedColor;
  String? _selectedMaterial;
  /// 多选：衣物类型、关键属性（与 [garment_type_tags] / [key_attributes] 对应）。
  final Set<String> _garmentTypeTags = <String>{};
  final Set<String> _keyAttributeTags = <String>{};
  Map<String, dynamic> _taxonomyData =
      Map<String, dynamic>.from(kDefaultGarmentTaxonomyJson);
  /// 识别长句，仅作名称等兜底，不再作为「衣物类型」主展示。
  String? _aiTypeLine;
  /// 识别返回的 `name`；当用户已改动衣物类型多选后不再作为条目标题，见 [_derivedGarmentName]。
  String? _aiSuggestedTitle;
  /// [\_mapRecognitionToForm] 完成瞬间的 `\_garmentTypeTags` 副本，用于与当前多选比较。
  Set<String> _typeTagsAtRecognition = <String>{};

  Future<void> _showMemberPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        final MediaQueryData mq = MediaQuery.of(ctx);
        return Padding(
          padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
          child: Container(
            height: mq.size.height * 0.5,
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
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            '选择归属人',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.gray10,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: AppTheme.gray7),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: _memberPickerOptions.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          const Divider(height: 1),
                      itemBuilder: (BuildContext context, int index) {
                        final String m = _memberPickerOptions[index];
                        final bool selected = m == _selectedMember;
                        return ListTile(
                          title: Text(
                            m,
                            style: TextStyle(
                              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                              color: AppTheme.gray10,
                            ),
                          ),
                          trailing: selected
                              ? const Icon(Icons.check_rounded, color: AppTheme.brand)
                              : null,
                          onTap: () {
                            setState(() => _selectedMember = m);
                            Navigator.of(ctx).pop();
                            showFitGenieToast(context, '已选择 $m');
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

  Future<void> _pickFromSheet({
    required String title,
    required List<String> options,
    required String current,
    required ValueChanged<String> onChanged,
    double heightFraction = 0.45,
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
                        const SizedBox(width: 8),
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
                          icon: const Icon(Icons.close_rounded, color: AppTheme.gray7),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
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
                              ? const Icon(Icons.check_rounded, color: AppTheme.brand)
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

  Future<void> _showCategoryPicker() async {
    await _pickFromSheet(
      title: '选择衣物品类',
      options: kGarmentCategories,
      current: _garmentCategory ?? '',
      onChanged: (String v) => setState(() {
        _garmentCategory = v;
        _garmentTypeTags.clear();
        _keyAttributeTags.clear();
        _aiSuggestedTitle = null;
        _typeTagsAtRecognition = <String>{};
      }),
    );
  }

  Future<void> _showColorPicker() async {
    await _pickFromSheet(
      title: '选择颜色',
      options: garmentColorOptions,
      current: _selectedColor ?? '',
      heightFraction: 0.5,
      onChanged: (String v) => setState(() => _selectedColor = v),
    );
  }

  Future<void> _showMaterialPicker() async {
    await _pickFromSheet(
      title: '选择材质',
      options: garmentMaterialOptions,
      current: _selectedMaterial ?? '',
      heightFraction: 0.5,
      onChanged: (String v) => setState(() => _selectedMaterial = v),
    );
  }

  final GarmentRepository _garmentRepository = GarmentRepository();
  final GarmentTaxonomyRepository _taxonomyRepository = GarmentTaxonomyRepository();
  final FamilyRepository _familyRepository = FamilyRepository();
  final GarmentRecognitionService _recognitionService = GarmentRecognitionService();
  final QwenMasterImageService _qwenMasterImageService = QwenMasterImageService();
  final ImagePicker _imagePicker = ImagePicker();
  static final Uuid _uuid = Uuid();
  XFile? _pickedImage;
  Uint8List? _previewBytes;

  /// Coze 返回的主图（抠图）；无则保存时仅上传原图。
  Uint8List? _masterImageBytes;
  String? _masterMimeType;

  /// 选图时生成，与 Coze 请求体 `garment_id`、入库 `garments.id` 一致。
  String? _recognitionGarmentId;

  /// 与原图、识别接口相关的 UI 状态（不再固定显示「AI 已完成」）。
  _RecognitionPhase _recognitionPhase = _RecognitionPhase.manualNoEndpoint;
  String? _recognitionError;
  double? _lastRecognitionConfidence;

  /// 编辑模式：已加载的衣物（用于更新、图片路径属主等）。
  Garment? _editSourceGarment;

  /// 编辑时用于展示原图（签名失败时仍有路径可显示缩略）。
  String? _editDisplayImagePath;

  bool _isLoadingEdit = false;

  /// 正在提交 Supabase（去除了全屏 [runWithBlockingLoading] 挡板，用底栏/导航局部反馈）。
  bool _saveInProgress = false;

  bool get _isEditMode => _editSourceGarment != null;

  String get _storageUserIdForImages =>
      _editSourceGarment?.userId ??
      (Supabase.instance.client.auth.currentUser?.id ?? '');

  bool get _hasImageForSave {
    if (_previewBytes != null) {
      return true;
    }
    if (_isEditMode &&
        _editDisplayImagePath != null &&
        _editDisplayImagePath!.isNotEmpty) {
      return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    if (widget.editingGarment != null && SupabaseCredentials.isConfigured) {
      _bootstrapEditFromSnapshot(
        widget.editingGarment!,
        widget.initialPreviewImageBytes,
      );
    } else {
      _isLoadingEdit =
          widget.editingGarmentId != null && SupabaseCredentials.isConfigured;
    }
    _loadInitial();
  }

  /// 使用详情/列表当前屏的 [Garment]，不阻塞首帧；原图无 bytes 时用路径由 [GarmentSignedImage] 懒加载。
  void _bootstrapEditFromSnapshot(
    Garment g,
    Uint8List? previewBytes,
  ) {
    _editSourceGarment = g;
    _applyGarmentToForm(g);
    final String? path = g.displayImagePath;
    if (path != null && path.isNotEmpty) {
      _editDisplayImagePath = path;
    }
    if (previewBytes != null && previewBytes.isNotEmpty) {
      _previewBytes = previewBytes;
      _recognitionPhase = _RecognitionPhase.succeeded;
    } else {
      _recognitionPhase = _RecognitionPhase.manualNoEndpoint;
    }
    _isLoadingEdit = false;
  }

  Future<void> _loadInitial() async {
    await Future.wait<void>(<Future<void>>[
      _loadMemberPickerOptions(),
      _loadTaxonomy(),
    ]);
    if (!mounted) {
      return;
    }
    final bool fromSnapshot = widget.editingGarment != null &&
        SupabaseCredentials.isConfigured;
    if (fromSnapshot) {
      final Garment g = widget.editingGarment!;
      setState(() {
        final String? mem = g.memberLabel?.trim();
        if (mem != null && mem.isNotEmpty) {
          if (!_memberPickerOptions.contains(mem)) {
            _memberPickerOptions = <String>[..._memberPickerOptions, mem];
          }
          _selectedMember = mem;
        }
      });
      return;
    }

    final String? eid = widget.editingGarmentId;
    if (eid == null || eid.isEmpty || !SupabaseCredentials.isConfigured) {
      if (mounted) {
        setState(() => _isLoadingEdit = false);
      }
      return;
    }
    try {
      final Garment? g = await _garmentRepository.getById(eid);
      if (!mounted) {
        return;
      }
      if (g == null) {
        if (mounted) {
          setState(() => _isLoadingEdit = false);
        }
        showFitGenieToast(context, '未找到该衣物');
        Navigator.of(context).maybePop();
        return;
      }
      Uint8List? preBytes;
      _RecognitionPhase nextPhase = _RecognitionPhase.manualNoEndpoint;
      final String? path = g.displayImagePath;
      if (path != null && path.isNotEmpty) {
        try {
          final String url = await _garmentRepository.createSignedImageUrl(path);
          final http.Response r = await http.get(Uri.parse(url));
          if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
            preBytes = r.bodyBytes;
            nextPhase = _RecognitionPhase.succeeded;
          }
        } catch (_) {
          // 保留 nextPhase=manual，下方仍可用路径展示原图
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _applyGarmentToForm(g);
        _editSourceGarment = g;
        if (path != null && path.isNotEmpty) {
          _editDisplayImagePath = path;
        }
        if (preBytes != null) {
          _previewBytes = preBytes;
        }
        _recognitionPhase = nextPhase;
        _isLoadingEdit = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingEdit = false);
        showFitGenieToast(context, '加载失败：$e');
        Navigator.of(context).maybePop();
      }
    }
  }

  Future<void> _loadTaxonomy() async {
    final HouseholdContext? ctx =
        await _familyRepository.getMyHouseholdContext();
    if (ctx == null) {
      if (mounted) {
        setState(() {
          _taxonomyData = Map<String, dynamic>.from(kDefaultGarmentTaxonomyJson);
        });
      }
      return;
    }
    try {
      final Map<String, dynamic> data =
          await _taxonomyRepository.ensureRowForHousehold(ctx.householdId);
      if (mounted) {
        setState(() => _taxonomyData = data);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _taxonomyData = Map<String, dynamic>.from(kDefaultGarmentTaxonomyJson);
        });
      }
    }
  }

  void _applyGarmentToForm(Garment g) {
    _aiSuggestedTitle = null;
    _typeTagsAtRecognition = <String>{};
    _recognitionGarmentId = g.id;
    _garmentCategory = normalizeGarmentCategory(g.category);
    _garmentTypeTags
      ..clear()
      ..addAll(g.garmentTypeTags);
    if (_garmentTypeTags.isEmpty &&
        g.typeDetail != null &&
        g.typeDetail!.contains('、')) {
      _garmentTypeTags.addAll(
        g.typeDetail!
            .split('、')
            .map((String s) => s.trim())
            .where((String s) => s.isNotEmpty),
      );
    }
    _keyAttributeTags
      ..clear()
      ..addAll(g.keyAttributes);
    if (g.typeDetail != null && g.typeDetail!.trim().isNotEmpty) {
      _aiTypeLine = g.typeDetail!.trim();
    } else {
      _aiTypeLine = '${g.category} - ${g.name}';
    }
    _sizeController.text = g.sizeLabel ?? '';
    if (g.warmth != null) {
      _warmth = g.warmth!.clamp(0.0, 1.0);
    }
    _selectedSeasons.clear();
    if (g.seasons.isNotEmpty) {
      final String? m = _matchOptionLabel(g.seasons.first, addSeasons);
      if (m != null) {
        _selectedSeasons.add(m);
      }
    }
    _selectedStyles.clear();
    for (final String s in g.styles) {
      final String? m = _matchOptionLabel(s, addStyles);
      if (m != null) {
        _selectedStyles.add(m);
      }
    }
    _selectedFrequency.clear();
    if (g.frequency != null && g.frequency!.trim().isNotEmpty) {
      final String? f =
          _matchOptionLabel(g.frequency!.trim(), frequencyOptions) ??
              (frequencyOptions.contains(g.frequency) ? g.frequency : null);
      if (f != null) {
        _selectedFrequency.add(f);
      }
    }
    _selectedWashStatus.clear();
    if (g.washStatus != null && g.washStatus!.trim().isNotEmpty) {
      final String? w =
          _matchOptionLabel(g.washStatus!.trim(), washStatusOptions) ??
              (washStatusOptions.contains(g.washStatus) ? g.washStatus : null);
      if (w != null) {
        _selectedWashStatus.add(w);
      }
    }
    if (g.color != null && g.color!.trim().isNotEmpty) {
      _selectedColor =
          _matchOptionLabel(g.color!.trim(), garmentColorOptions) ?? g.color;
    } else {
      _selectedColor = null;
    }
    if (g.material != null && g.material!.trim().isNotEmpty) {
      _selectedMaterial = _matchOptionLabel(
            g.material!.trim(),
            garmentMaterialOptions,
          ) ??
          g.material;
    } else {
      _selectedMaterial = null;
    }
    final String? mem = g.memberLabel?.trim();
    if (mem != null && mem.isNotEmpty) {
      if (!_memberPickerOptions.contains(mem)) {
        _memberPickerOptions = <String>[..._memberPickerOptions, mem];
      }
      _selectedMember = mem;
    }
  }

  Future<void> _loadMemberPickerOptions() async {
    final List<String> full = await MemberOptionsHelper.loadPickerOptions();
    final List<String> next =
        full.where((String m) => m != kMemberFilterAll).toList();
    if (!mounted) {
      return;
    }
    setState(() {
      _memberPickerOptions = next;
      if (!_memberPickerOptions.contains(_selectedMember)) {
        _selectedMember = _memberPickerOptions.first;
      }
    });
  }

  @override
  void dispose() {
    _sizeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingEdit) {
      return const Scaffold(
        backgroundColor: AppTheme.bg,
        body: Center(
          child: TDLoading(
            size: TDLoadingSize.large,
            icon: TDLoadingIcon.circle,
            iconColor: AppTheme.brand,
          ),
        ),
      );
    }
    final String pageTitle = _isEditMode ? '编辑衣物' : '添加衣物';
    return PopScope(
      canPop: !_saveInProgress,
      child: FitGeniePageScaffold(
        title: pageTitle,
        showBack: true,
        rightText: _saveInProgress ? '保存中' : '完成',
        onRightTap: _saveInProgress ? null : _saveClothes,
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 128),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _buildSteps(),
              const SizedBox(height: 12),
              _buildUploadPanel(),
              const SizedBox(height: 12),
              _buildPreviewGrid(),
              const SizedBox(height: 12),
              _buildRecognitionState(),
              if ((_recognitionPhase == _RecognitionPhase.succeeded ||
                      _recognitionPhase == _RecognitionPhase.manualNoAi) &&
                  _masterImageBytes != null) ...<Widget>[
                const SizedBox(height: 12),
                _buildMasterImagePreview(),
              ],
              const SizedBox(height: 12),
              _buildAccuracyRow(),
              const SizedBox(height: 12),
              _buildForm(),
            ],
          ),
        ),
        bottomBar: BottomActionContainer(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_saveInProgress) ...<Widget>[
                const SizedBox(
                  height: 2,
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: AppTheme.brand,
                    backgroundColor: AppTheme.gray3,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: <Widget>[
                  Expanded(
                    child: TDButton(
                      text: '取消',
                      type: TDButtonType.fill,
                      theme: TDButtonTheme.light,
                      size: TDButtonSize.large,
                      disabled: _saveInProgress,
                      onTap: _saveInProgress
                          ? null
                          : () => Navigator.of(context).maybePop(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TDButton(
                      text: '保存衣物',
                      size: TDButtonSize.large,
                      theme: TDButtonTheme.primary,
                      disabled: _saveInProgress ||
                          _sizeController.text.trim().isEmpty ||
                          _garmentCategory == null ||
                          _garmentTypeTags.isEmpty ||
                          (SupabaseCredentials.isConfigured && !_hasImageForSave),
                      onTap: _saveInProgress ? null : _saveClothes,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _contentTypeForXFile(XFile f) {
    final String? m = f.mimeType;
    if (m != null && m.isNotEmpty) {
      return m;
    }
    final String ext = p.extension(f.path).replaceAll('.', '').toLowerCase();
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'heic':
      case 'heif':
        return 'image/heic';
      default:
        return 'image/jpeg';
    }
  }

  String _extForXFile(XFile f) {
    final String ext = p.extension(f.path).replaceAll('.', '').toLowerCase();
    if (ext.isEmpty) {
      return 'jpg';
    }
    return ext;
  }

  /// 主图上传扩展名（随 Coze 返回的 MIME）。
  String _extForMasterMime(String? mime) {
    final String c = (mime ?? '').toLowerCase();
    if (c.contains('png')) {
      return 'png';
    }
    if (c.contains('webp')) {
      return 'webp';
    }
    if (c.contains('jpeg') || c.contains('jpg')) {
      return 'jpg';
    }
    return 'png';
  }

  void _mapRecognitionToForm(GarmentRecognitionResult r) {
    _lastRecognitionConfidence = r.confidence;
    _aiTypeLine = r.typeLine;
    if (r.category != null && r.category!.trim().isNotEmpty) {
      _garmentCategory = normalizeGarmentCategory(r.category);
    } else {
      final List<String> tparts = r.typeLine.split(RegExp(r'\s*-\s*'));
      if (tparts.isNotEmpty) {
        _garmentCategory = normalizeGarmentCategory(tparts.first);
      }
    }
    if (r.garmentTypeTags.isNotEmpty) {
      _garmentTypeTags
        ..clear()
        ..addAll(r.garmentTypeTags);
    }
    if (r.keyAttributes.isNotEmpty) {
      _keyAttributeTags
        ..clear()
        ..addAll(r.keyAttributes);
    }
    final String? rc = r.color?.trim();
    if (rc != null && rc.isNotEmpty) {
      _selectedColor = _matchOptionLabel(rc, garmentColorOptions) ?? rc;
    }
    final String? rm = r.material?.trim();
    if (rm != null && rm.isNotEmpty) {
      _selectedMaterial = _matchOptionLabel(rm, garmentMaterialOptions) ?? rm;
    }
    if (r.seasons.isNotEmpty) {
      final List<String> matched = <String>[];
      for (final String s in r.seasons) {
        final String? m = _matchOptionLabel(s, addSeasons);
        if (m != null) {
          matched.add(m);
        }
      }
      if (matched.isNotEmpty) {
        _selectedSeasons
          ..clear()
          ..add(matched.first);
      }
    }
    if (r.styles.isNotEmpty) {
      final Set<String> next = <String>{};
      for (final String s in r.styles) {
        final String? m = _matchOptionLabel(s, addStyles);
        if (m != null) {
          next.add(m);
        }
      }
      if (next.isNotEmpty) {
        _selectedStyles
          ..clear()
          ..addAll(next);
      }
    }
    if (r.warmth != null) {
      _warmth = r.warmth!.clamp(0.0, 1.0);
    }
    final String? sz = r.sizeLabel;
    if (sz != null && sz.isNotEmpty) {
      _sizeController.text = sz;
    }
    final String? fq = _matchOptionLabel(r.frequency ?? '', frequencyOptions);
    if (fq != null) {
      _selectedFrequency
        ..clear()
        ..add(fq);
    }
    final String? ws = _matchOptionLabel(r.washStatus ?? '', washStatusOptions);
    if (ws != null) {
      _selectedWashStatus
        ..clear()
        ..add(ws);
    }
    _typeTagsAtRecognition = Set<String>.from(_garmentTypeTags);
    final String? rawTitle = r.name?.trim();
    _aiSuggestedTitle = (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : null;
  }

  Future<void> _applyPicked(XFile file) async {
    final Uint8List bytes = await file.readAsBytes();
    if (!mounted) {
      return;
    }
    if (_editSourceGarment != null) {
      if (!mounted) {
        return;
      }
      final String originalMime = _contentTypeForXFile(file);
      setState(() {
        _pickedImage = file;
        _previewBytes = bytes;
        _recognitionGarmentId = _editSourceGarment!.id;
        _masterImageBytes = bytes;
        _masterMimeType = originalMime;
        _recognitionPhase = _RecognitionPhase.manualNoAi;
        _recognitionError = null;
        _editDisplayImagePath = null;
      });
      if (mounted) {
        showFitGenieToast(
          context,
          '已更换图片，保存后将同步到云端',
          success: true,
        );
      }
      return;
    }
    final String newGid = _uuid.v4();
    final String originalMime = _contentTypeForXFile(file);

    if (!_aiRecognitionEnabled) {
      setState(() {
        _pickedImage = file;
        _previewBytes = bytes;
        _recognitionGarmentId = newGid;
        _recognitionError = null;
        _lastRecognitionConfidence = null;
        _aiTypeLine = null;
        _aiSuggestedTitle = null;
        _typeTagsAtRecognition = <String>{};
        _garmentCategory = null;
        _garmentTypeTags.clear();
        _keyAttributeTags.clear();
        _selectedColor = null;
        _selectedMaterial = null;
        _selectedSeasons.clear();
        _selectedStyles.clear();
        _selectedFrequency.clear();
        _selectedWashStatus.clear();
        _warmth = 0.5;
        _sizeController.clear();
        _masterImageBytes = bytes;
        _masterMimeType = originalMime;
        _recognitionPhase = _RecognitionPhase.manualNoAi;
      });
      if (mounted) {
        showFitGenieToast(context, '已添加图片，请手动选择衣物品类并填写参数');
      }
      return;
    }

    setState(() {
      _pickedImage = file;
      _previewBytes = bytes;
      _masterImageBytes = null;
      _masterMimeType = null;
      _recognitionGarmentId = newGid;
      _aiTypeLine = null;
      _aiSuggestedTitle = null;
      _typeTagsAtRecognition = <String>{};
      _garmentCategory = null;
      _garmentTypeTags.clear();
      _keyAttributeTags.clear();
      _recognitionError = null;
      _lastRecognitionConfidence = null;
      _recognitionPhase = RecognitionCredentials.isConfigured
          ? _RecognitionPhase.recognizing
          : _RecognitionPhase.manualNoEndpoint;
    });

    if (!RecognitionCredentials.isConfigured) {
      if (mounted) {
        showFitGenieToast(
          context,
          '未配置识别服务：请手动选择类型与标签。可在 recognition_credentials.dart 或 --dart-define=RECOGNITION_ENDPOINT= 填写接口地址。',
        );
      }
      return;
    }
    try {
      await runWithBlockingLoading(
        context,
        DashScopeCredentials.isConfigured
            ? '生成主图并识别衣物…'
            : 'AI 正在识别衣物…',
        () async {
          final String? uid = Supabase.instance.client.auth.currentUser?.id;
          if (uid == null || uid.isEmpty) {
            throw StateError('请先登录后再使用 AI 识别');
          }
          final String? gid = _recognitionGarmentId;
          if (gid == null || gid.isEmpty) {
            throw StateError('缺少 garment_id');
          }
          if (!mounted) {
            return;
          }
          final String recognitionLocale =
              Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? 'zh-CN';

          final String originalMime = _contentTypeForXFile(file);
          Uint8List recognizeBytes = bytes;
          String recognizeMime = originalMime;
          Uint8List? qwenMasterBytes;
          String? qwenMasterMime;

          if (DashScopeCredentials.isConfigured) {
            try {
              final QwenMasterImageResult q =
                  await _qwenMasterImageService.generateMasterImage(
                imageBytes: bytes,
                mimeType: originalMime,
              );
              qwenMasterBytes = q.bytes;
              qwenMasterMime = q.mimeType;
              recognizeBytes = q.bytes;
              recognizeMime = q.mimeType;
            } catch (e, st) {
              debugPrint('万相主图跳过，改用原图识别: $e\n$st');
            }
          }

          final GarmentRecognitionResult r = await _recognitionService.recognize(
            imageBytes: recognizeBytes,
            mimeType: recognizeMime,
            userId: uid,
            garmentId: gid,
            familyMemberLabels: _memberPickerOptions,
            locale: recognitionLocale,
          );
          if (!mounted) {
            return;
          }
          setState(() {
            _mapRecognitionToForm(r);
            _masterImageBytes = qwenMasterBytes ?? r.masterImageBytes;
            _masterMimeType = qwenMasterMime ?? r.masterMimeType;
            _recognitionPhase = _RecognitionPhase.succeeded;
            _recognitionError = null;
          });
        },
      );
      if (!mounted) {
        return;
      }
      showFitGenieToast(context, '识别完成，请核对下方参数', success: true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _recognitionPhase = _RecognitionPhase.failed;
        _recognitionError = '$e';
        _masterImageBytes = null;
        _masterMimeType = null;
      });
      showFitGenieToast(context, '识别失败，请手动填写：$e');
    }
  }

  Future<void> _pickFromCamera() async {
    final XFile? file = await _imagePicker.pickImage(
      source: ImageSource.camera,
      maxWidth: 2048,
      imageQuality: 88,
    );
    if (file != null) {
      await _applyPicked(file);
    }
  }

  Future<void> _pickFromGallery() async {
    final XFile? file = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      imageQuality: 88,
    );
    if (file != null) {
      await _applyPicked(file);
    }
  }

  /// 步骤圆点/文案：0 上传、1 AI、2 确认；与 [\_previewBytes]、[\_recognitionPhase] 对齐。
  _AddClothesStepVisual _addClothesStepVisual(int index) {
    final bool hasImage = _hasStepImage;
    if (!hasImage) {
      return index == 0
          ? _AddClothesStepVisual.current
          : _AddClothesStepVisual.upcoming;
    }
    switch (_recognitionPhase) {
      case _RecognitionPhase.recognizing:
        if (index == 0) {
          return _AddClothesStepVisual.done;
        }
        if (index == 1) {
          return _AddClothesStepVisual.current;
        }
        return _AddClothesStepVisual.upcoming;
      case _RecognitionPhase.succeeded:
        if (index <= 1) {
          return _AddClothesStepVisual.done;
        }
        return _AddClothesStepVisual.current;
      case _RecognitionPhase.failed:
        if (index == 0) {
          return _AddClothesStepVisual.done;
        }
        if (index == 1) {
          return _AddClothesStepVisual.current;
        }
        return _AddClothesStepVisual.upcoming;
      case _RecognitionPhase.manualNoEndpoint:
      case _RecognitionPhase.manualNoAi:
        if (index == 0) {
          return _AddClothesStepVisual.done;
        }
        if (index == 1) {
          return _AddClothesStepVisual.upcoming;
        }
        return _AddClothesStepVisual.current;
    }
  }

  bool get _hasStepImage =>
      _previewBytes != null ||
      (_editDisplayImagePath != null && _editDisplayImagePath!.isNotEmpty);

  /// index 为右侧端点：1 表示 0—1 之间、2 表示 1—2 之间的连线。
  bool _addClothesConnectorAfter(int index) {
    if (index == 1) {
      return _hasStepImage;
    }
    if (index == 2) {
      return _recognitionPhase == _RecognitionPhase.succeeded ||
          _recognitionPhase == _RecognitionPhase.manualNoEndpoint ||
          _recognitionPhase == _RecognitionPhase.manualNoAi;
    }
    return false;
  }

  Widget _buildSteps() {
    final List<String> titles = <String>['上传图片', 'AI识别', '确认参数'];
    return SurfaceCard(
      child: Row(
        children: List<Widget>.generate(titles.length, (int index) {
          final bool isLast = index == titles.length - 1;
          final _AddClothesStepVisual v = _addClothesStepVisual(index);
          final bool upcoming = v == _AddClothesStepVisual.upcoming;
          final Color circleBg = upcoming ? AppTheme.gray3 : AppTheme.brand;
          final Color circleFg = upcoming ? AppTheme.gray7 : Colors.white;
          final Color labelColor = upcoming ? AppTheme.gray7 : AppTheme.brand;
          final FontWeight labelWeight =
              v == _AddClothesStepVisual.current ? FontWeight.w600 : FontWeight.w500;
          final Color lineColor =
              _addClothesConnectorAfter(index + 1) ? AppTheme.brand : AppTheme.gray3;
          return Expanded(
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    children: <Widget>[
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: circleBg,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            color: circleFg,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        titles[index],
                        style: TextStyle(
                          fontSize: 12,
                          color: labelColor,
                          fontWeight: labelWeight,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isLast)
                  Container(
                    width: 24,
                    height: 2,
                    margin: const EdgeInsets.only(bottom: 22),
                    color: lineColor,
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildUploadPanel() {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'AI 识别',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.gray10,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '开启：万相主图与 Coze 识别；关闭：仅上传图片，手动填写参数',
                        style: TextStyle(fontSize: 12, color: AppTheme.gray7, height: 1.35),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: _aiRecognitionEnabled,
                  activeTrackColor: AppTheme.brand,
                  onChanged: (bool v) {
                    setState(() => _aiRecognitionEnabled = v);
                  },
                ),
              ],
            ),
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: _UploadAction(
                  icon: '📷',
                  title: '拍照上传',
                  accent: AppTheme.brandLight,
                  onTap: _pickFromCamera,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _UploadAction(
                  icon: '🖼️',
                  title: '相册导入',
                  accent: const Color(0xFFFEF3E7),
                  onTap: _pickFromGallery,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewGrid() {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '原图预览',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 1,
              child: _previewBytes != null
                  ? Image.memory(
                      _previewBytes!,
                      fit: BoxFit.cover,
                    )
                  : (_editDisplayImagePath != null &&
                          _editDisplayImagePath!.isNotEmpty
                      ? GarmentSignedImage(
                          imagePath: _editDisplayImagePath!,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          color: AppTheme.gray2,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(16),
                          child: const Text(
                            '请使用上方「拍照」或「相册」添加原图\n（连接 Supabase 时保存必填）',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: AppTheme.gray7),
                          ),
                        )),
            ),
          ),
        ],
      ),
    );
  }

  /// 识别成功且已生成主图（万相或 Coze）时展示，便于核对白底/商品图效果。
  Widget _buildMasterImagePreview() {
    final Uint8List? bytes = _masterImageBytes;
    if (bytes == null || bytes.isEmpty) {
      return const SizedBox.shrink();
    }
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '主图预览',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '用于列表与详情展示；未生成主图时将与原图一致。',
            style: TextStyle(fontSize: 12, color: AppTheme.gray7.withValues(alpha: 0.9)),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 1,
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecognitionState() {
    if (_previewBytes == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.gray1,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.photo_outlined, color: AppTheme.gray7, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _aiRecognitionEnabled
                    ? '请先拍照或从相册选择原图；若已配置识别服务将自动调用万相主图与 Coze。'
                    : '请先拍照或从相册选择原图；当前已关闭 AI，将仅上传图片并由您手动填写参数。',
                style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
              ),
            ),
          ],
        ),
      );
    }
    switch (_recognitionPhase) {
      case _RecognitionPhase.recognizing:
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFE8F4FF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: <Widget>[
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.brand,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  '正在请求 AI 识别…',
                  style: TextStyle(fontSize: 14, color: AppTheme.gray10),
                ),
              ),
            ],
          ),
        );
      case _RecognitionPhase.succeeded:
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFE8F8F2),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            children: <Widget>[
              CircleAvatar(
                radius: 20,
                backgroundColor: AppTheme.success,
                child: Text(
                  '✓',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '识别完成',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.gray10,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '已填入下方表单，请核对后保存。',
                      style: TextStyle(fontSize: 13, color: AppTheme.gray7),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case _RecognitionPhase.failed:
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF0F0),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(Icons.error_outline, color: Color(0xFFD54941), size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '识别失败',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.gray10,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _recognitionError ?? '请检查接口地址与返回 JSON 格式，或改用手动填写。',
                      style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case _RecognitionPhase.manualNoAi:
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.touch_app_outlined, color: AppTheme.brand, size: 26),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '未使用 AI 识别',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.gray10,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      '原图与主图相同，请手动选择衣物品类并填写下方参数后保存。',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.gray7,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case _RecognitionPhase.manualNoEndpoint:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7E8),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.info_outline, color: Color(0xFFED7B2F), size: 26),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '未配置识别接口：请手动选择衣物品类与标签；保存后仍会上传真实照片到 Supabase。',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.gray7,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (!kReleaseMode)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '开发诊断：RECOGNITION_API_KEY 有效长度='
                  '${RecognitionCredentials.effectiveApiKey.length}，'
                  'isConfigured=${RecognitionCredentials.isConfigured}。'
                  '${RecognitionCredentials.effectiveApiKey.isEmpty ? " 若为 0：请确认 tool/recognition_secrets.json 存在且 Android 构建已执行 prepareRecognitionRuntimeAsset（见 android/app/build.gradle.kts），或改用 --dart-define-from-file。" : ""}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.gray7,
                    height: 1.35,
                  ),
                ),
              ),
          ],
        );
    }
  }

  Widget _buildAccuracyRow() {
    return Row(
      children: <Widget>[
        Expanded(
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: <Widget>[
                Text(
                  _previewBytes != null ? '已选图' : '—',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.brand,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '原图状态',
                  style: TextStyle(fontSize: 12, color: AppTheme.gray7),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: <Widget>[
                Text(
                  _recognitionPhase == _RecognitionPhase.succeeded &&
                          _lastRecognitionConfidence != null
                      ? '${(_lastRecognitionConfidence!.clamp(0.0, 1.0) * 100).round()}%'
                      : (_previewBytes != null ? '1' : '0'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.brand,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _recognitionPhase == _RecognitionPhase.succeeded &&
                          _lastRecognitionConfidence != null
                      ? '置信度'
                      : '原图张数',
                  style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForm() {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _FieldLabel('归属人 *'),
          _FakeSelectTile(
            value: _selectedMember,
            hint: '点击展开列表选择家庭成员；将保存到该衣物的家庭成员字段。',
            onTap: _showMemberPicker,
          ),
          const SizedBox(height: 20),
          const _FieldLabel('衣物品类 *'),
          _FakeSelectTile(
            value: _garmentCategory ?? '请选择',
            hint: '六类：衣服/裤子/外套/鞋子/包/配饰。',
            onTap: _showCategoryPicker,
          ),
          const SizedBox(height: 20),
          const _FieldLabel('衣物类型 *'),
          if (_garmentCategory == null)
            const Text(
              '请先选择衣物品类',
              style: TextStyle(fontSize: 13, color: AppTheme.gray7),
            )
          else
            MultiSelectTagWrap(
              labels: taxonomyTypesForCategory(_taxonomyData, _garmentCategory!),
              selectedLabels: _garmentTypeTags,
              onToggle: (String label) => setState(() {
                if (_garmentTypeTags.contains(label)) {
                  _garmentTypeTags.remove(label);
                } else {
                  _garmentTypeTags.add(label);
                }
              }),
            ),
          const SizedBox(height: 20),
          const _FieldLabel('关键属性'),
          if (_garmentCategory == null)
            const Text(
              '请先选择衣物品类',
              style: TextStyle(fontSize: 13, color: AppTheme.gray7),
            )
          else if (taxonomyKeyAttributesForCategory(
                _taxonomyData,
                _garmentCategory!,
              ).isEmpty)
            const Text(
              '本类暂无候选项，可在「衣物分类表」中编辑。',
              style: TextStyle(fontSize: 12, color: AppTheme.gray7),
            )
          else
            MultiSelectTagWrap(
              labels: taxonomyKeyAttributesForCategory(
                _taxonomyData,
                _garmentCategory!,
              ),
              selectedLabels: _keyAttributeTags,
              onToggle: (String label) => setState(() {
                if (_keyAttributeTags.contains(label)) {
                  _keyAttributeTags.remove(label);
                } else {
                  _keyAttributeTags.add(label);
                }
              }),
            ),
          const SizedBox(height: 20),
          const _FieldLabel('颜色'),
          _FakeSelectTile(
            value: _selectedColor ?? '未选择',
            hint: '主色或常见色名。',
            onTap: _showColorPicker,
          ),
          const SizedBox(height: 20),
          const _FieldLabel('材质'),
          _FakeSelectTile(
            value: _selectedMaterial ?? '未选择',
            hint: '面料成分或手感。',
            onTap: _showMaterialPicker,
          ),
          const SizedBox(height: 20),
          const _FieldLabel('温暖度'),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: AppTheme.brand,
              inactiveTrackColor: AppTheme.gray3,
              thumbColor: Colors.white,
              overlayShape: SliderComponentShape.noOverlay,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
              trackHeight: 4,
            ),
            child: Slider(
              value: _warmth,
              onChanged: (double value) => setState(() => _warmth = value),
            ),
          ),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text('很薄', style: TextStyle(fontSize: 12, color: AppTheme.gray7)),
              Text('薄', style: TextStyle(fontSize: 12, color: AppTheme.gray7)),
              Text('适中', style: TextStyle(fontSize: 12, color: AppTheme.gray7)),
              Text('厚', style: TextStyle(fontSize: 12, color: AppTheme.gray7)),
              Text('很厚', style: TextStyle(fontSize: 12, color: AppTheme.gray7)),
            ],
          ),
          const SizedBox(height: 20),
          TDInput(
            leftLabel: '尺寸',
            controller: _sizeController,
            hintText: '请输入尺寸，如：XL、175/92A',
            showBottomDivider: false,
            backgroundColor: Colors.white,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          const _FieldLabel('季节'),
          MultiSelectTagWrap(
            labels: addSeasons,
            selectedLabels: _selectedSeasons,
            onToggle: (String label) => setState(() {
              _selectedSeasons
                ..clear()
                ..add(label);
            }),
          ),
          const SizedBox(height: 20),
          const _FieldLabel('风格'),
          MultiSelectTagWrap(
            labels: addStyles,
            selectedLabels: _selectedStyles,
            onToggle: (String label) => setState(() {
              if (_selectedStyles.contains(label)) {
                _selectedStyles.remove(label);
              } else {
                _selectedStyles.add(label);
              }
            }),
          ),
          const SizedBox(height: 20),
          const _FieldLabel('使用频率'),
          MultiSelectTagWrap(
            labels: frequencyOptions,
            selectedLabels: _selectedFrequency,
            onToggle: (String label) => setState(() {
              _selectedFrequency
                ..clear()
                ..add(label);
            }),
          ),
          const SizedBox(height: 20),
          const _FieldLabel('清洗状态'),
          MultiSelectTagWrap(
            labels: washStatusOptions,
            selectedLabels: _selectedWashStatus,
            onToggle: (String label) => setState(() {
              _selectedWashStatus
                ..clear()
                ..add(label);
            }),
          ),
          const SizedBox(height: 6),
          const Text(
            '待清洗、送洗中的衣物默认不参与衣帽库「仅可穿」穿搭候选。',
            style: TextStyle(fontSize: 12, color: AppTheme.gray7),
          ),
        ],
      ),
    );
  }

  bool get _useAiTitleForName {
    final String? t = _aiSuggestedTitle;
    if (t == null || t.isEmpty) {
      return false;
    }
    if (_garmentTypeTags.length != _typeTagsAtRecognition.length) {
      return false;
    }
    return _garmentTypeTags.containsAll(_typeTagsAtRecognition) &&
        _typeTagsAtRecognition.containsAll(_garmentTypeTags);
  }

  String _derivedGarmentName() {
    if (_useAiTitleForName) {
      return _aiSuggestedTitle!.trim();
    }
    if (_garmentTypeTags.isNotEmpty) {
      return _garmentTypeTags.join('、');
    }
    final String line = (_aiTypeLine ?? '').trim();
    if (line.isEmpty) {
      return '未命名衣物';
    }
    final List<String> parts = line.split(RegExp(r'\s*-\s*'));
    if (parts.length > 1) {
      return parts.sublist(1).join('-').trim();
    }
    return parts.isNotEmpty ? parts.first.trim() : '未命名衣物';
  }

  String? _typeDetailForDb() {
    if (_garmentTypeTags.isNotEmpty) {
      return _garmentTypeTags.join('、');
    }
    final String? t = _aiTypeLine?.trim();
    return t != null && t.isNotEmpty ? t : null;
  }

  List<String> _sortedTags(Set<String> s) {
    final List<String> o = s.toList();
    o.sort();
    return o;
  }

  Future<void> _saveClothes() async {
    if (_garmentCategory == null || _garmentCategory!.trim().isEmpty) {
      showFitGenieToast(context, '请先选择衣物品类');
      return;
    }
    if (_garmentTypeTags.isEmpty) {
      showFitGenieToast(context, '请至少选择一种衣物类型');
      return;
    }
    if (_sizeController.text.trim().isEmpty) {
      showFitGenieToast(context, '请先补充必填信息（尺寸等）');
      return;
    }
    if (!SupabaseCredentials.isConfigured) {
      if (_pickedImage == null || _previewBytes == null) {
        showFitGenieToast(context, '请先上传原图（拍照或相册）');
        return;
      }
      showFitGenieToast(context, '衣物已保存到家庭衣帽库', success: true);
      await Future<void>.delayed(const Duration(milliseconds: 360));
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushReplacementNamed(AppRoutes.clothesDetail);
      return;
    }
    if (!_hasImageForSave) {
      showFitGenieToast(context, '请先上传原图（拍照或相册）');
      return;
    }
    if (_saveInProgress) {
      return;
    }
    final String name = _derivedGarmentName();
    setState(() => _saveInProgress = true);
    try {
      if (_isEditMode && _editSourceGarment != null) {
        final String id = _editSourceGarment!.id;
        final String owner = _storageUserIdForImages;
        try {
          await _garmentRepository.updateGarment(
            id: id,
            name: name.isEmpty ? '未命名衣物' : name,
            category: _garmentCategory!,
            typeDetail: _typeDetailForDb(),
            garmentTypeTags: _sortedTags(_garmentTypeTags),
            keyAttributes: _sortedTags(_keyAttributeTags),
            sizeLabel: _sizeController.text.trim(),
            warmth: _warmth,
            seasons: _selectedSeasons.toList(),
            styles: _selectedStyles.toList(),
            frequency:
                _selectedFrequency.isEmpty ? null : _selectedFrequency.first,
            washStatus:
                _selectedWashStatus.isEmpty ? null : _selectedWashStatus.first,
            color: _selectedColor,
            material: _selectedMaterial,
            memberLabel: _selectedMember,
          );
          final bool userPickedNewImage =
              _pickedImage != null && _previewBytes != null;
          if (userPickedNewImage) {
            final String extOrig = _extForXFile(_pickedImage!);
            final String originalPath = '$owner/${id}_original.$extOrig';
            await _garmentRepository.uploadGarmentImageBytes(
              storagePath: originalPath,
              bytes: _previewBytes!,
              contentType: _contentTypeForXFile(_pickedImage!),
            );
            String? masterPath;
            Uint8List? masterForThumb;
            final Uint8List? masterBytes = _masterImageBytes;
            if (masterBytes != null && masterBytes.isNotEmpty) {
              final String masterCt = _masterMimeType ?? 'image/jpeg';
              final String masterExt = _extForMasterMime(masterCt);
              masterPath = '$owner/${id}_master.$masterExt';
              await _garmentRepository.uploadGarmentImageBytes(
                storagePath: masterPath,
                bytes: masterBytes,
                contentType: masterCt,
              );
              masterForThumb = masterBytes;
            }
            final String thumbPath = '$owner/${id}_thumb.jpg';
            final Uint8List thumbBytes = buildListThumbnailJpeg(
              masterForThumb ?? _previewBytes!,
            );
            await _garmentRepository.uploadGarmentImageBytes(
              storagePath: thumbPath,
              bytes: thumbBytes,
              contentType: 'image/jpeg',
            );
            await _garmentRepository.setGarmentImagePaths(
              id,
              originalPath: originalPath,
              masterPath: masterPath,
              thumbPath: thumbPath,
            );
          }
          if (!mounted) {
            return;
          }
          showFitGenieToast(context, '已保存', success: true);
          await Future<void>.delayed(const Duration(milliseconds: 360));
          if (!mounted) {
            return;
          }
          Navigator.of(context).pop(true);
        } catch (e) {
          if (mounted) {
            showFitGenieToast(context, '保存失败：$e');
          }
        }
        return;
      }
      Garment? saved;
      try {
        final String insertId =
            (_recognitionGarmentId != null && _recognitionGarmentId!.isNotEmpty)
                ? _recognitionGarmentId!
                : _uuid.v4();
        final Garment g = await _garmentRepository.insertGarment(
          id: insertId,
          name: name.isEmpty ? '未命名衣物' : name,
          category: _garmentCategory!,
          typeDetail: _typeDetailForDb(),
          garmentTypeTags: _sortedTags(_garmentTypeTags),
          keyAttributes: _sortedTags(_keyAttributeTags),
          sizeLabel: _sizeController.text.trim(),
          warmth: _warmth,
          seasons: _selectedSeasons.toList(),
          styles: _selectedStyles.toList(),
          frequency:
              _selectedFrequency.isEmpty ? null : _selectedFrequency.first,
          washStatus:
              _selectedWashStatus.isEmpty ? null : _selectedWashStatus.first,
          color: _selectedColor,
          material: _selectedMaterial,
          memberLabel: _selectedMember,
        );
        final String uid = Supabase.instance.client.auth.currentUser!.id;
        final String extOrig = _extForXFile(_pickedImage!);
        final String originalPath = '$uid/${g.id}_original.$extOrig';
        await _garmentRepository.uploadGarmentImageBytes(
          storagePath: originalPath,
          bytes: _previewBytes!,
          contentType: _contentTypeForXFile(_pickedImage!),
        );
        String? masterPath;
        Uint8List? masterForThumb;
        final Uint8List? masterBytes = _masterImageBytes;
        if (masterBytes != null && masterBytes.isNotEmpty) {
          final String masterCt = _masterMimeType ?? 'image/jpeg';
          final String masterExt = _extForMasterMime(masterCt);
          masterPath = '$uid/${g.id}_master.$masterExt';
          await _garmentRepository.uploadGarmentImageBytes(
            storagePath: masterPath,
            bytes: masterBytes,
            contentType: masterCt,
          );
          masterForThumb = masterBytes;
        }
        final String thumbPath = '$uid/${g.id}_thumb.jpg';
        final Uint8List thumbBytes = buildListThumbnailJpeg(
          masterForThumb ?? _previewBytes!,
        );
        await _garmentRepository.uploadGarmentImageBytes(
          storagePath: thumbPath,
          bytes: thumbBytes,
          contentType: 'image/jpeg',
        );
        await _garmentRepository.setGarmentImagePaths(
          g.id,
          originalPath: originalPath,
          masterPath: masterPath,
          thumbPath: thumbPath,
        );
        saved = g;
      } catch (e, _) {
        if (!mounted) {
          return;
        }
        showFitGenieToast(context, '保存失败：$e');
        return;
      }
      if (!mounted) {
        return;
      }
      showFitGenieToast(context, '已保存到 Supabase', success: true);
      await Future<void>.delayed(const Duration(milliseconds: 360));
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushReplacementNamed(
        AppRoutes.clothesDetail,
        arguments: saved.id,
      );
    } finally {
      if (mounted) {
        setState(() => _saveInProgress = false);
      }
    }
  }
}

/// 衣帽库：展示当前用户衣物；[initialCategory] 为 `wardrobeCategories` 名称（六类之一），null 表示全部。
class WardrobeLibraryPage extends StatefulWidget {
  const WardrobeLibraryPage({super.key, this.initialCategory});

  final String? initialCategory;

  @override
  State<WardrobeLibraryPage> createState() => _WardrobeLibraryPageState();
}

class _WardrobeLibraryPageState extends State<WardrobeLibraryPage> {
  final GarmentRepository _repo = GarmentRepository();
  List<Garment> _garments = <Garment>[];
  bool _loading = true;
  bool _onlyWearable = false;

  static const int _kListFetchLimit = 100;
  /// 预取列表前若干张的签名 URL + 磁盘缩略，减少网格里 [GarmentSignedImage] 双段转圈时间。
  static const int _kPrefetchThumbCap = 24;
  static const int _kPrefetchConcurrency = 4;

  @override
  void initState() {
    super.initState();
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    final List<Garment>? mem = WardrobeListCache.get(
      widget.initialCategory,
      _onlyWearable,
    );
    if (mem != null) {
      if (mounted) {
        setState(() {
          _garments = mem;
          _loading = false;
        });
      }
      unawaited(_prefetchThumbnails(mem));
      unawaited(_load());
      return;
    }
    if (SupabaseCredentials.isConfigured) {
      final String? uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) {
        final List<Garment>? disk = await WardrobeListCache.loadPersisted(
          uid,
          widget.initialCategory,
          _onlyWearable,
        );
        if (disk != null && disk.isNotEmpty) {
          WardrobeListCache.primeMemory(
            widget.initialCategory,
            _onlyWearable,
            disk,
          );
          if (mounted) {
            setState(() {
              _garments = disk;
              _loading = false;
            });
            unawaited(_prefetchThumbnails(disk));
          }
        }
      }
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!SupabaseCredentials.isConfigured) {
      if (mounted) {
        setState(() {
          _loading = false;
          _garments = <Garment>[];
        });
      }
      return;
    }
    final String? userId = Supabase.instance.client.auth.currentUser?.id;
    final bool showBlockingLoader = _garments.isEmpty;
    if (showBlockingLoader && mounted) {
      setState(() => _loading = true);
    }
    try {
      final List<Garment> list = await _repo
          .listForCurrentUser(
            limit: _kListFetchLimit,
            category: widget.initialCategory,
            onlyWearable: _onlyWearable,
          )
          .timeout(const Duration(seconds: 22));
      WardrobeListCache.put(
        widget.initialCategory,
        _onlyWearable,
        list,
        userId: userId,
      );
      if (!mounted) {
        return;
      }
      final String nextSig = WardrobeListCache.listContentSignature(list);
      final String prevSig = WardrobeListCache.listContentSignature(_garments);
      if (nextSig != prevSig) {
        setState(() {
          _garments = list;
          _loading = false;
        });
        unawaited(_prefetchThumbnails(list));
      } else {
        setState(() => _loading = false);
      }
    } on TimeoutException {
      if (!mounted) {
        return;
      }
      setState(() => _loading = false);
      if (mounted) {
        showFitGenieToast(
          context,
          '加载超时，请检查网络后下拉重试',
        );
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        if (_garments.isEmpty) {
          _garments = <Garment>[];
        }
        _loading = false;
      });
    }
  }

  void _openDetail(Garment g) {
    Navigator.of(context)
        .pushNamed(
          AppRoutes.clothesDetail,
          arguments: ClothesDetailRouteArgs(id: g.id, listSnapshot: g),
        )
        .then((_) => _load());
  }

  Future<void> _prefetchThumbnails(List<Garment> garments) async {
    if (garments.isEmpty) {
      return;
    }
    final List<String> paths = garments
        .take(_kPrefetchThumbCap)
        .map((Garment g) => g.listDisplayImagePath)
        .whereType<String>()
        .map((String p) => p.trim())
        .where((String p) => p.isNotEmpty)
        .toList();
    for (int i = 0; i < paths.length; i += _kPrefetchConcurrency) {
      final int end = i + _kPrefetchConcurrency > paths.length
          ? paths.length
          : i + _kPrefetchConcurrency;
      await Future.wait(
        paths.sublist(i, end).map((String p) async {
          try {
            final String u = await _repo.createSignedImageUrl(p);
            await FitgenieImageCache.manager.getSingleFile(u);
          } catch (_) {
            // 忽略单张失败，避免阻断整批
          }
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? cat = widget.initialCategory;
    final String title =
        cat == null || cat.isEmpty ? '衣帽库' : '衣帽库 · $cat';

    return FitGeniePageScaffold(
      title: title,
      showBack: true,
      rightText: '添加',
      onRightTap: () => Navigator.of(context)
          .pushNamed(AppRoutes.addClothes)
          .then((_) => _load()),
      body: RefreshIndicator(
        color: AppTheme.brand,
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: _buildWardrobeSlivers(),
        ),
      ),
    );
  }

  static const int _kWardrobeThumbMemCacheWidth = 360;

  static const SliverGridDelegate _kWardrobeGridDelegate =
      SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 0.72,
  );

  List<Widget> _buildWardrobeSlivers() {
    const EdgeInsets outer =
        EdgeInsets.fromLTRB(12, 12, 12, 24);
    if (!SupabaseCredentials.isConfigured) {
      return <Widget>[
        SliverPadding(
          padding: outer,
          sliver: SliverToBoxAdapter(
            child: SurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                '配置 Supabase 后将在此展示衣物。',
                style: TextStyle(fontSize: 13, color: AppTheme.gray7),
              ),
            ),
          ),
        ),
      ];
    }
    if (_loading && _garments.isEmpty) {
      return _buildWardrobeSkeletonSlivers(outer);
    }
    final Widget filterBar = SurfaceCard(
      child: SwitchListTile(
        title: const Text('仅展示可穿'),
        subtitle: const Text('隐藏待清洗、送洗中的衣物'),
        value: _onlyWearable,
        activeThumbColor: AppTheme.brand,
        onChanged: (bool v) async {
          List<Garment>? nextCache =
              WardrobeListCache.get(widget.initialCategory, v);
          if (nextCache == null && SupabaseCredentials.isConfigured) {
            final String? uid = Supabase.instance.client.auth.currentUser?.id;
            if (uid != null) {
              final List<Garment>? d = await WardrobeListCache.loadPersisted(
                uid,
                widget.initialCategory,
                v,
              );
              if (d != null && d.isNotEmpty) {
                WardrobeListCache.primeMemory(
                  widget.initialCategory,
                  v,
                  d,
                );
                nextCache = d;
              }
            }
          }
          if (!mounted) {
            return;
          }
          setState(() {
            _onlyWearable = v;
            if (nextCache != null) {
              _garments = nextCache;
              _loading = false;
            } else {
              _garments = <Garment>[];
              _loading = true;
            }
          });
          await _load();
        },
      ),
    );
    if (_garments.isEmpty) {
      return <Widget>[
        SliverPadding(
          padding: outer,
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                filterBar,
                const SizedBox(height: 12),
                SurfaceCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    widget.initialCategory == null ||
                            widget.initialCategory!.isEmpty
                        ? '还没有衣物。点击右上角「添加」上传原图并保存。'
                        : '该分类下暂无衣物。',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.gray7,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ];
    }
    return <Widget>[
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
        sliver: SliverToBoxAdapter(child: filterBar),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        sliver: SliverGrid(
          gridDelegate: _kWardrobeGridDelegate,
          delegate: SliverChildBuilderDelegate(
            (BuildContext context, int index) {
              return _buildWardrobeGridItem(_garments[index]);
            },
            childCount: _garments.length,
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildWardrobeSkeletonSlivers(EdgeInsets outer) {
    final Widget filterBar = SurfaceCard(
      child: SwitchListTile(
        title: const Text('仅展示可穿'),
        subtitle: const Text('隐藏待清洗、送洗中的衣物'),
        value: _onlyWearable,
        activeThumbColor: AppTheme.brand,
        onChanged: null,
      ),
    );
    return <Widget>[
      SliverPadding(
        padding: outer,
        sliver: SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              filterBar,
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: _kWardrobeGridDelegate,
                itemCount: 6,
                itemBuilder: (BuildContext context, int index) {
                  return _wardrobeSkeletonCell();
                },
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _wardrobeSkeletonCell() {
    return SurfaceCard(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: const ColoredBox(color: AppTheme.gray3),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 14,
            decoration: BoxDecoration(
              color: AppTheme.gray3,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 22,
            width: 52,
            decoration: BoxDecoration(
              color: AppTheme.gray3,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWardrobeGridItem(Garment g) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openDetail(g),
      onLongPress: () {
        Navigator.of(context)
            .pushNamed(
              AppRoutes.addClothes,
              arguments: AddClothesRouteArgs(editingGarment: g),
            )
            .then((_) => _load());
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
                  color: AppTheme.gray2,
                  child: GarmentSignedImage(
                    imagePath: g.listDisplayImagePath,
                    fit: BoxFit.cover,
                    memCacheWidth: _kWardrobeThumbMemCacheWidth,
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
            TDTag(
              g.category,
              theme: TDTagTheme.primary,
              isLight: true,
              shape: TDTagShape.round,
            ),
          ],
        ),
      ),
    );
  }
}

class ClothesDetailPage extends StatefulWidget {
  const ClothesDetailPage({super.key});

  @override
  State<ClothesDetailPage> createState() => _ClothesDetailPageState();
}

class _ClothesDetailPageState extends State<ClothesDetailPage> {
  final GarmentRepository _garmentRepository = GarmentRepository();
  String? _routeGarmentId;
  Garment? _garment;
  bool _loading = true;
  String? _loadError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    String? id;
    Garment? snapshot;
    if (args is ClothesDetailRouteArgs) {
      id = args.id;
      snapshot = args.listSnapshot;
    } else if (args is String && args.isNotEmpty) {
      id = args;
    }
    if (id != _routeGarmentId) {
      _routeGarmentId = id;
      if (snapshot != null && snapshot.id == id) {
        if (mounted) {
          setState(() {
            _garment = snapshot;
            _loading = false;
            _loadError = null;
          });
        }
        unawaited(_loadGarment(blocking: false));
      } else {
        unawaited(_loadGarment(blocking: true));
      }
    }
  }

  /// [blocking]==false：已有 [listSnapshot] 时后台补全，不盖全屏转圈。
  Future<void> _loadGarment({bool blocking = true}) async {
    final String? id = _routeGarmentId;
    if (id == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _garment = null;
          _loadError = null;
        });
      }
      return;
    }
    if (!SupabaseCredentials.isConfigured) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadError = '未配置 Supabase';
        });
      }
      return;
    }
    if (blocking && mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    } else if (mounted) {
      setState(() {
        _loadError = null;
      });
    }
    try {
      final Garment? g = await _garmentRepository.getById(id);
      if (!mounted) {
        return;
      }
      setState(() {
        _garment = g;
        _loading = false;
        _loadError = g == null ? '未找到该衣物' : null;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        if (blocking || _garment == null) {
          _loadError = '$e';
        }
        _loading = false;
      });
    }
  }

  static String _warmthLabel(double? w) {
    if (w == null) {
      return '—';
    }
    if (w < 0.25) {
      return '很薄';
    }
    if (w < 0.45) {
      return '薄';
    }
    if (w < 0.65) {
      return '适中';
    }
    if (w < 0.85) {
      return '厚';
    }
    return '很厚';
  }

  /// 详情卡片内「原图」预览：限制解码尺寸，避免与全屏同量；全屏见 [_openOriginalImageFullScreen]。
  static const int _kOriginalPreviewMemWidth = 480;

  void _openOriginalImageFullScreen(String storagePath) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (BuildContext ctx) {
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: const Text('原图'),
            ),
            body: SafeArea(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Center(
                  child: GarmentSignedImage(
                    imagePath: storagePath,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_routeGarmentId != null && _loading) {
      return FitGeniePageScaffold(
        title: '衣物详情',
        showBack: true,
        body: const Center(
          child: TDLoading(
            size: TDLoadingSize.large,
            icon: TDLoadingIcon.circle,
            iconColor: AppTheme.brand,
          ),
        ),
      );
    }
    if (_routeGarmentId != null &&
        !_loading &&
        (_loadError != null || _garment == null)) {
      return FitGeniePageScaffold(
        title: '衣物详情',
        showBack: true,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _loadError ?? '未找到衣物',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.gray7),
            ),
          ),
        ),
      );
    }

    final String? gid = _garment?.id;
    return FitGeniePageScaffold(
      title: '衣物详情',
      showBack: true,
      rightText: '编辑',
      onRightTap: () {
        if (gid == null) {
          return;
        }
        final Garment? g = _garment;
        if (g == null) {
          return;
        }
        Navigator.of(context)
            .pushNamed(
              AppRoutes.addClothes,
              arguments: AddClothesRouteArgs(editingGarment: g),
            )
            .then((Object? refreshed) {
          if (refreshed == true && mounted) {
            _loadGarment();
          }
        });
      },
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _buildImageSection(),
            const SizedBox(height: 12),
            _buildInfoCard(),
            const SizedBox(height: 12),
            _buildOriginalImageSection(),
            const SizedBox(height: 12),
            _buildTagCard(),
            const SizedBox(height: 12),
            _buildStatsCard(),
            const SizedBox(height: 12),
            _buildHistoryCard(),
          ],
        ),
      ),
      bottomBar: BottomActionContainer(
        child: Row(
          children: <Widget>[
            Expanded(
              child: TDButton(
                text: '编辑衣物',
                type: TDButtonType.fill,
                theme: TDButtonTheme.light,
                size: TDButtonSize.large,
                onTap: () {
                  if (gid == null) {
                    return;
                  }
                  final Garment? g = _garment;
                  if (g == null) {
                    return;
                  }
                  Navigator.of(context)
                      .pushNamed(
                        AppRoutes.addClothes,
                        arguments: AddClothesRouteArgs(editingGarment: g),
                      )
                      .then((Object? refreshed) {
                    if (refreshed == true && mounted) {
                      _loadGarment();
                    }
                  });
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TDButton(
                text: '删除衣物',
                theme: TDButtonTheme.danger,
                size: TDButtonSize.large,
                onTap: _confirmDelete,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    final Garment? g = _garment;
    if (g != null) {
      final String? path = g.displayImagePath;
      return SurfaceCard(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            width: double.infinity,
            height: 280,
            child: path != null && path.isNotEmpty
                ? GarmentSignedImage(
                    imagePath: path,
                    fit: BoxFit.cover,
                  )
                : ColoredBox(
                    color: AppTheme.gray2,
                    child: Center(
                      child: Text(
                        g.name,
                        style: const TextStyle(
                          fontSize: 16,
                          color: AppTheme.gray7,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      );
    }

    return SurfaceCard(
      child: Container(
        width: double.infinity,
        height: 280,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: <Color>[Color(0xFFF8F9FA), Color(0xFFE8F0FE)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: const Text(
          '暂无原图\n请从添加页上传一张原图',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, color: AppTheme.gray7, height: 1.4),
        ),
      ),
    );
  }

  /// 原图（用户拍摄/相册）；与顶部主图区分。
  Widget _buildOriginalImageSection() {
    final Garment? g = _garment;
    if (g == null) {
      return const SizedBox.shrink();
    }
    final String? orig = g.imagePath;
    if (orig == null || orig.isEmpty) {
      return const SizedBox.shrink();
    }
    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '原图',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '以下为压缩预览，点击查看高清原图',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.gray7.withValues(alpha: 0.95),
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: AppTheme.gray2,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _openOriginalImageFullScreen(orig),
              child: AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    GarmentSignedImage(
                      imagePath: orig,
                      fit: BoxFit.cover,
                      memCacheWidth: _kOriginalPreviewMemWidth,
                      filterQuality: FilterQuality.low,
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.fullscreen,
                                size: 16,
                                color: Colors.white,
                              ),
                              SizedBox(width: 4),
                              Text(
                                '查看原图',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard() {
    final Garment? g = _garment;
    if (g != null) {
      return SurfaceCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    g.name,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.gray10,
                    ),
                  ),
                ),
                TDTag(
                  g.washStatus ?? '—',
                  theme: g.isWearable ? TDTagTheme.success : TDTagTheme.danger,
                  isLight: true,
                  shape: TDTagShape.round,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                g.isWearable
                    ? '可参与默认穿搭候选'
                    : '待清洗或送洗中：默认不参与穿搭候选',
                style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: _GarmentTagLabeledBlock(
                    label: '衣物类型',
                    icon: '👔',
                    tags: g.garmentTypeTags,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: LabeledValue(
                    label: '分类',
                    value: g.category,
                    icon: '🏷️',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _GarmentTagLabeledBlock(
              label: '关键属性',
              icon: '✨',
              tags: g.keyAttributes,
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: LabeledValue(
                    label: '颜色',
                    value: g.color ?? '—',
                    icon: '🎨',
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: LabeledValue(
                    label: '材质',
                    value: g.material ?? '—',
                    icon: '🧵',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: LabeledValue(
                    label: '归属人',
                    value: g.memberLabel ?? '—',
                    icon: '👨',
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: LabeledValue(
                    label: '温暖度',
                    value: _warmthLabel(g.warmth),
                    icon: '🌡️',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: LabeledValue(
                    label: '尺寸',
                    value: g.sizeLabel ?? '—',
                    icon: '📏',
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '浅蓝色商务衬衫',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.gray10,
                  ),
                ),
              ),
              TDTag(
                '● 可穿着',
                theme: TDTagTheme.success,
                isLight: true,
                shape: TDTagShape.round,
              ),
            ],
          ),
          SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: LabeledValue(label: '归属人', value: '爸爸', icon: '👨'),
              ),
              SizedBox(width: 16),
              Expanded(
                child: LabeledValue(
                  label: '衣物类型',
                  value: '衣服 - 衬衫',
                  icon: '👔',
                ),
              ),
            ],
          ),
          SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: LabeledValue(label: '温暖度', value: '3级（适中）', icon: '🌡️'),
              ),
              SizedBox(width: 16),
              Expanded(
                child: LabeledValue(
                  label: '尺寸',
                  value: 'XL / 175/92A',
                  icon: '📏',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTagCard() {
    final Garment? g = _garment;
    if (g != null) {
      final List<Widget> tags = <Widget>[];
      for (final String s in g.styles) {
        tags.add(
          TDTag(
            s,
            theme: TDTagTheme.primary,
            isLight: true,
            shape: TDTagShape.round,
          ),
        );
      }
      for (final String s in g.seasons) {
        tags.add(
          TDTag(
            s,
            theme: TDTagTheme.success,
            isLight: true,
            shape: TDTagShape.round,
          ),
        );
      }
      if (g.frequency != null) {
        tags.add(
          TDTag(
            g.frequency!,
            theme: TDTagTheme.warning,
            isLight: true,
            shape: TDTagShape.round,
          ),
        );
      }
      if (tags.isEmpty) {
        tags.add(
          const Text(
            '暂无标签',
            style: TextStyle(fontSize: 13, color: AppTheme.gray7),
          ),
        );
      }
      return SurfaceCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              '标签',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppTheme.gray10,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: tags,
            ),
          ],
        ),
      );
    }

    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const <Widget>[
          Text(
            '标签',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              TDTag(
                '简约',
                theme: TDTagTheme.primary,
                isLight: true,
                shape: TDTagShape.round,
              ),
              TDTag(
                '商务',
                theme: TDTagTheme.primary,
                isLight: true,
                shape: TDTagShape.round,
              ),
              TDTag(
                '春季',
                theme: TDTagTheme.success,
                isLight: true,
                shape: TDTagShape.round,
              ),
              TDTag(
                '夏季',
                theme: TDTagTheme.success,
                isLight: true,
                shape: TDTagShape.round,
              ),
              TDTag(
                '高频使用',
                theme: TDTagTheme.warning,
                isLight: true,
                shape: TDTagShape.round,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    if (_garment != null) {
      return const SurfaceCard(
        padding: EdgeInsets.all(20),
        child: Text(
          '使用统计将在关联穿搭记录后展示。',
          style: TextStyle(fontSize: 13, color: AppTheme.gray7),
        ),
      );
    }
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const <Widget>[
          Text(
            '使用统计',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: _DetailStat(value: '12', label: '搭配次数'),
              ),
              Expanded(
                child: _DetailStat(value: '3', label: '本月穿着'),
              ),
              Expanded(
                child: _DetailStat(value: '85%', label: '好评率'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard() {
    if (_garment != null) {
      return const SurfaceCard(
        padding: EdgeInsets.all(20),
        child: Text(
          '最近搭配将在生成穿搭记录后展示。',
          style: TextStyle(fontSize: 13, color: AppTheme.gray7),
        ),
      );
    }
    final List<Map<String, String>> items = <Map<String, String>>[
      <String, String>{
        'day': '15',
        'month': '4月',
        'scene': '通勤职场穿搭',
        'match': '搭配：西裤 + 皮鞋 + 风衣',
      },
      <String, String>{
        'day': '12',
        'month': '4月',
        'scene': '商务会议穿搭',
        'match': '搭配：西裤 + 皮鞋 + 西装',
      },
      <String, String>{
        'day': '08',
        'month': '4月',
        'scene': '日常休闲穿搭',
        'match': '搭配：牛仔裤 + 运动鞋',
      },
    ];

    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '最近搭配',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          const SizedBox(height: 16),
          ...items.map(
            (Map<String, String> item) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.gray1,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          item['day']!,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          item['month']!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.gray7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item['scene']!,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item['match']!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.gray7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmDelete() {
    final String? id = _routeGarmentId;
    final bool supabase = SupabaseCredentials.isConfigured;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'delete',
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder:
          (
            BuildContext _,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return TDAlertDialog(
              title: '确认删除衣物？',
              content: '删除后该衣物会从家庭衣帽库中移除，并影响已有穿搭推荐记录。',
              leftBtn: TDDialogButtonOptions(
                title: '取消',
                action: () => Navigator.of(context, rootNavigator: true).pop(),
                theme: TDButtonTheme.light,
              ),
              rightBtn: TDDialogButtonOptions(
                title: '确认删除',
                action: () async {
                  Navigator.of(context, rootNavigator: true).pop();
                  if (supabase && id != null) {
                    try {
                      await runWithBlockingLoading(
                        context,
                        '正在删除…',
                        () => _garmentRepository.deleteGarment(id),
                      );
                      if (!mounted) {
                        return;
                      }
                      showFitGenieToast(context, '已删除', success: true);
                      Navigator.of(context).pushNamedAndRemoveUntil(
                        AppRoutes.wardrobeHome,
                        (Route<dynamic> route) => false,
                      );
                    } catch (e) {
                      if (mounted) {
                        showFitGenieToast(context, '删除失败：$e');
                      }
                    }
                  } else {
                    Navigator.of(context).pushNamedAndRemoveUntil(
                      AppRoutes.wardrobeHome,
                      (Route<dynamic> route) => false,
                    );
                    if (mounted) {
                      showFitGenieToast(context, '衣物已删除，并返回衣帽库');
                    }
                  }
                },
                theme: TDButtonTheme.danger,
              ),
              buttonStyle: TDDialogButtonStyle.normal,
            );
          },
    );
  }
}

class _UploadAction extends StatelessWidget {
  const _UploadAction({
    required this.icon,
    required this.title,
    required this.accent,
    required this.onTap,
  });

  final String icon;
  final String title;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.gray5, style: BorderStyle.solid),
        ),
        child: Column(
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Text(icon, style: const TextStyle(fontSize: 24)),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 14, color: AppTheme.gray10),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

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

class _FakeSelectTile extends StatelessWidget {
  const _FakeSelectTile({
    required this.value,
    required this.hint,
    required this.onTap,
  });

  final String value;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InkWell(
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
        ),
        const SizedBox(height: 6),
        Text(hint, style: const TextStyle(fontSize: 12, color: AppTheme.gray7)),
      ],
    );
  }
}

class _GarmentTagLabeledBlock extends StatelessWidget {
  const _GarmentTagLabeledBlock({
    required this.label,
    required this.icon,
    required this.tags,
  });

  final String label;
  final String icon;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    final Widget body = tags.isEmpty
        ? const Text(
            '未选择',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppTheme.gray7,
            ),
          )
        : Wrap(
            spacing: 6,
            runSpacing: 6,
            children: tags
                .map(
                  (String t) => TDTag(
                    t,
                    theme: TDTagTheme.primary,
                    isLight: true,
                    shape: TDTagShape.round,
                  ),
                )
                .toList(),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(icon, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(child: body),
          ],
        ),
      ],
    );
  }
}

class _DetailStat extends StatelessWidget {
  const _DetailStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Text(
          value,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: AppTheme.brand,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
        ),
      ],
    );
  }
}
