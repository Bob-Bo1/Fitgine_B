import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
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
import '../../core/wardrobe/garment_detail_cache.dart';
import '../../core/wardrobe/wardrobe_list_cache.dart';
import '../../data/repositories/family_repository.dart';
import '../../data/repositories/garment_taxonomy_repository.dart';
import '../../data/models/app_family_member.dart';
import '../../data/models/app_profile.dart';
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
import '../../core/family/post_login_prefs.dart';
import '../outfit/outfit_wardrobe_filter.dart';
import 'wardrobe_home_side_panel.dart';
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

class _WardrobeHomePageState extends State<WardrobeHomePage>
    with SingleTickerProviderStateMixin {
  /// 侧栏顶区展示名：与 [profiles] / 本机 / 邮箱前缀一致。
  String? _headerUserName;

  /// 可空 + 懒创建：避免热重载后新增 `late` 字段不跑 [initState] 导致 [LateInitializationError]。
  AnimationController? _sideMenuController;
  Animation<double>? _sideMenuAnim;
  bool _sideMenuInTree = false;
  String? _packageVersionLine;

  final GarmentRepository _garmentRepository = GarmentRepository();
  final ProfileRepository _profileRepository = ProfileRepository();
  final WeatherCityStore _weatherCityStore = WeatherCityStore();
  final CozeWeatherService _cozeWeatherService = CozeWeatherService();
  Map<String, int> _categoryCounts = <String, int>{};
  bool _categoryCountsLoading = true;

  WeatherSnapshot? _weatherSnapshot;
  bool _weatherLoading = true;
  String? _weatherError;
  String _selectedCity = kDefaultWeatherCity;

  void _ensureSideMenuAnimation() {
    _sideMenuController ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _sideMenuAnim ??= CurvedAnimation(
      parent: _sideMenuController!,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _ensureSideMenuAnimation();
    unawaited(_loadPackageInfo());
    _initCityAndData();
    _loadHomeUserHeader();
  }

  @override
  void dispose() {
    _sideMenuController?.dispose();
    super.dispose();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final PackageInfo i = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _packageVersionLine = '${i.version}（${i.buildNumber}）';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _packageVersionLine = '—');
      }
    }
  }

  bool get _sideHasSession =>
      SupabaseCredentials.isConfigured &&
      Supabase.instance.client.auth.currentSession != null;

  String get _sideHeaderLeftText {
    if (_sideHasSession) {
      final String? n = _headerUserName?.trim();
      if (n != null && n.isNotEmpty) {
        return n;
      }
      return '未设置';
    }
    return '未登录';
  }

  String get _sideHeaderRightLabel => _sideHasSession ? '登出' : '登录';

  Future<void> _closeMenuThen(Future<void> Function() after) async {
    _ensureSideMenuAnimation();
    await _sideMenuController!.reverse();
    if (!mounted) {
      return;
    }
    setState(() => _sideMenuInTree = false);
    await after();
  }

  void _openSideMenu() {
    _ensureSideMenuAnimation();
    setState(() => _sideMenuInTree = true);
    unawaited(_sideMenuController!.forward());
  }

  void _closeSideMenu() {
    _ensureSideMenuAnimation();
    unawaited(
      _sideMenuController!.reverse().then((void _) {
        if (mounted) {
          setState(() => _sideMenuInTree = false);
        }
      }),
    );
  }

  Future<void> _onSideHeaderRightTap() async {
    if (_sideHasSession) {
      await _closeMenuThen(() async {
        await PostLoginPrefs.clearAll();
        await Supabase.instance.client.auth.signOut();
      });
    } else {
      await _closeMenuThen(() async {
        await Navigator.of(context).pushNamed(AppRoutes.login);
      });
    }
  }

  Future<void> _onSideMenuFamilyManage() async {
    await _closeMenuThen(() async {
      await Navigator.of(context).pushNamed(AppRoutes.familyManage);
      if (mounted) {
        await _loadHomeUserHeader();
      }
    });
  }

  Future<void> _onSideMenuClearCache() async {
    final bool? ok = await _confirmClearLocalCache();
    if (ok == true && mounted) {
      _closeSideMenu();
      showFitGenieToast(context, '已清除本地缓存', success: true);
      await _reloadWardrobeData();
    }
  }

  void _onSideMenuVersionInfo() {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('版本信息'),
          content: Text(_packageVersionLine ?? '—'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('确定'),
            ),
          ],
        );
      },
    );
  }

  /// 仅拉取侧栏等处用的显示名（成员 chips 已移至侧栏「家庭管理」）。
  Future<void> _loadHomeUserHeader() async {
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
    if (!mounted) {
      return;
    }
    setState(() {
      _headerUserName = headerName;
    });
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
      _loadHomeUserHeader(),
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
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(
            children: <Widget>[
              const Text(
                '天气 · ',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white70,
                ),
              ),
              Text(
                _selectedCity,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              if (WeatherCredentials.isConfigured) ...<Widget>[
                const SizedBox(width: 2),
                const Icon(
                  Icons.arrow_drop_down_rounded,
                  color: Colors.white,
                  size: 26,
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

  Widget _buildWardrobeHomeMoreButton() {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: _openSideMenu,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.gray5),
          ),
          child: const Icon(
            Icons.more_horiz,
            size: 22,
            color: AppTheme.gray10,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _ensureSideMenuAnimation();
    return Stack(
      children: <Widget>[
        FitGeniePageScaffold(
          title: 'FitGenie',
          leading: _buildWardrobeHomeMoreButton(),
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
                _buildWeatherCard(),
                const SizedBox(height: 12),
                _buildInsightBar(),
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
            child: TDButton(
              text: '今日穿搭生成',
              size: TDButtonSize.large,
              isBlock: true,
              theme: TDButtonTheme.primary,
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.outfitGenerateInput);
              },
            ),
          ),
        ),
        if (_sideMenuInTree)
          Positioned.fill(
            child: WardrobeHomeSideMenuLayer(
              slideAnimation: _sideMenuAnim!,
              onMaskTap: _closeSideMenu,
              headerLeftText: _sideHeaderLeftText,
              headerRightLabel: _sideHeaderRightLabel,
              onHeaderRightTap: () {
                unawaited(_onSideHeaderRightTap());
              },
              onFamilyManage: () {
                unawaited(_onSideMenuFamilyManage());
              },
              onClearCache: () {
                unawaited(_onSideMenuClearCache());
              },
              onVersionInfo: _onSideMenuVersionInfo,
            ),
          ),
      ],
    );
  }

  Widget _buildWeatherCard() {
    if (_weatherLoading || _weatherSnapshot == null) {
    return Container(
        padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
          borderRadius: BorderRadius.circular(16),
      ),
        height: 168,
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _buildWeatherCityHeader(),
          if (_weatherError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Text(
                _weatherError!,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
              ),
            ),
          if (apiSub != null) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              apiSub,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
          if (apiSub != null || _weatherError != null)
            const SizedBox(height: 3)
          else
            const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  s.currentTempC != null
                      ? '${s.currentTempC!.round()}°C'
                      : '--°C',
                  style: const TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w300,
                    color: Colors.white,
                  ),
                ),
              ),
              Text(
                s.conditionEmoji ?? '☀️',
                style: const TextStyle(fontSize: 34),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 3,
            children: <Widget>[
              Text(
                '🌤️ ${s.conditionText ?? '—'}',
                style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
              if (s.windText != null && s.windText!.trim().isNotEmpty)
              Text(
                  '💨 ${s.windText!.trim()}',
                  style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
              if (s.humidityPercent != null)
              Text(
                  '💧 湿度 ${s.humidityPercent}%',
                  style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.2)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: rowDays
                .map(
                  (WeatherDailyItem item) => Column(
                    children: <Widget>[
                      Text(
                        item.dayLabel,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.iconEmoji,
                        style: const TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.tempRangeText,
                        style: const TextStyle(
                          fontSize: 11,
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

  Future<bool?> _confirmClearLocalCache() async {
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
    }
    return ok;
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
          text: '添加衣物',
          type: TDButtonType.outline,
          theme: TDButtonTheme.primary,
          size: TDButtonSize.large,
          isBlock: true,
          iconWidget: const Icon(
            Icons.add_photo_alternate_outlined,
            size: 20,
            color: AppTheme.brand,
          ),
          onTap: () => Navigator.of(context)
              .pushNamed(AppRoutes.addClothes)
              .then((_) => _reloadWardrobeData()),
        ),
        const SizedBox(height: 12),
        TDButton(
          text: '穿搭库',
          type: TDButtonType.outline,
          theme: TDButtonTheme.primary,
          size: TDButtonSize.large,
          isBlock: true,
          iconWidget: const Icon(
            Icons.checkroom_outlined,
            size: 20,
            color: AppTheme.brand,
          ),
          onTap: () {
            if (!SupabaseCredentials.isConfigured) {
              showFitGenieToast(
                context,
                '请先配置 Supabase 后再查看穿搭库',
                success: false,
              );
              return;
            }
            if (Supabase.instance.client.auth.currentUser == null) {
              showFitGenieToast(context, '请先登录', success: false);
              return;
            }
            Navigator.of(context).pushNamed(AppRoutes.outfitLibrary);
          },
        ),
      ],
    );
  }

  /// 自家庭管理页迁入：入口在「添加衣物」按钮下方，行为不变。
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

  /// 可多选；保存前将校验非空（见 [_saveClothes]）。
  List<String> _selectedMembers = <String>[];

  /// 购买日期（日粒度）；新添加衣物默认在 [initState] 为当天，编辑时以数据库为准、不再自动改为当天。
  DateTime? _purchaseDate;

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
    final Set<String> initial = _selectedMembers.toSet();
    final Set<String>? out = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext ctx) {
        final Set<String> local = Set<String>.from(initial);
        return StatefulBuilder(
          builder: (BuildContext context, void Function(void Function()) setModal) {
            final MediaQueryData mq = MediaQuery.of(ctx);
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
                              onPressed: () => Navigator.of(ctx).pop(),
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
                                if (local.isEmpty) {
                                  showFitGenieToast(
                                    ctx,
                                    '请至少选一名归属人',
                                  );
                                  return;
                                }
                                Navigator.of(ctx).pop<Set<String>>(
                                  Set<String>.from(local),
                                );
                              },
                              child: const Text('完成'),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                                      child: Text(
                          '可勾选多人；与衣帽库「按成员筛选」一致，任一人命中即会显示该衣物。',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.gray7.withValues(alpha: 0.95),
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: _memberPickerOptions.length,
                          separatorBuilder: (BuildContext context, int index) =>
                              const Divider(height: 1),
                          itemBuilder: (BuildContext context, int index) {
                            final String m = _memberPickerOptions[index];
                            final bool on = local.contains(m);
                            return CheckboxListTile(
                              value: on,
                              title: Text(
                                m,
                                style: const TextStyle(color: AppTheme.gray10),
                              ),
                              activeColor: AppTheme.brand,
                              onChanged: (bool? v) {
                                setModal(() {
                                  if (v == true) {
                                    local.add(m);
                                  } else {
                                    local.remove(m);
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
          },
        );
      },
    );
    if (!mounted) {
      return;
    }
    if (out == null || out.isEmpty) {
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
    if (widget.editingGarment == null &&
        (widget.editingGarmentId == null || widget.editingGarmentId!.isEmpty)) {
      _purchaseDate = _dateOnly(DateTime.now());
    }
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

  static DateTime _dateOnly(DateTime d) {
    final DateTime l = d.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  static String _formatYmd(DateTime d) {
    final DateTime l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }

  /// 本地日期的正午 UTC 存储，减少时区展示偏差。
  DateTime _purchaseAtForDb() {
    final DateTime d = _purchaseDate ?? _dateOnly(DateTime.now());
    return DateTime(d.year, d.month, d.day, 12).toUtc();
  }

  Future<void> _pickPurchaseDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _purchaseDate ?? _dateOnly(now),
      firstDate: DateTime(1990),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _purchaseDate = _dateOnly(picked));
    }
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
        for (final String m in g.memberLabels) {
          final String t = m.trim();
          if (t.isNotEmpty && !_memberPickerOptions.contains(t)) {
            _memberPickerOptions = <String>[..._memberPickerOptions, t];
          }
        }
      });
      return;
    }

    final String? eid = widget.editingGarmentId;
    if (eid == null || eid.isEmpty || !SupabaseCredentials.isConfigured) {
      if (mounted) {
        setState(() {
          _isLoadingEdit = false;
          if (eid == null || eid.isEmpty) {
            if (_selectedMembers.isEmpty && _memberPickerOptions.isNotEmpty) {
              _selectedMembers = <String>[_memberPickerOptions.first];
            }
            _purchaseDate ??= _dateOnly(DateTime.now());
          }
        });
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
    for (final String s in g.seasons) {
      final String? m = _matchOptionLabel(s, addSeasons);
      if (m != null) {
        _selectedSeasons.add(m);
      }
    }
    _selectedStyles.clear();
    for (final String s in g.styles) {
      String? m = _matchOptionLabel(s, addStyles);
      m ??= kLegacyGarmentStyleToNew[s.trim()];
      if (m != null && addStyles.contains(m)) {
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
    _selectedMembers = g.memberLabels
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
    for (final String t in _selectedMembers) {
      if (!_memberPickerOptions.contains(t)) {
        _memberPickerOptions = <String>[..._memberPickerOptions, t];
      }
    }
    if (g.purchasedAt != null) {
      _purchaseDate = _dateOnly(g.purchasedAt!);
    } else if (g.createdAt != null) {
      _purchaseDate = _dateOnly(g.createdAt!);
    } else {
      _purchaseDate = null;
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
      _selectedMembers = _selectedMembers
          .where((String m) => _memberPickerOptions.contains(m))
          .toList();
      if (_selectedMembers.isEmpty && _memberPickerOptions.isNotEmpty) {
        _selectedMembers = <String>[_memberPickerOptions.first];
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
          ..addAll(matched);
      }
    }
    if (r.styles.isNotEmpty) {
      final Set<String> next = <String>{};
      for (final String s in r.styles) {
        String? m = _matchOptionLabel(s, addStyles);
        m ??= kLegacyGarmentStyleToNew[s.trim()];
        if (m != null && addStyles.contains(m)) {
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
                      alignment: Alignment.center,
                    )
                  : (_editDisplayImagePath != null &&
                          _editDisplayImagePath!.isNotEmpty
                      ? GarmentSignedImage(
                          imagePath: _editDisplayImagePath!,
                          fit: BoxFit.cover,
                          alignment: Alignment.center,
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

  /// 识别成功且已生成主图（万相或 Coze）时展示，便于核对透明底/商品图效果。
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
              alignment: Alignment.center,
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
          const _FieldLabel('归属人 *（可多选）'),
          _FakeSelectTile(
            value: _selectedMembers.isEmpty
                ? '请选择'
                : _selectedMembers.join('、'),
            hint: '可勾选多名家庭成员；筛选任一人时均可看到该衣物。',
            onTap: _showMemberPicker,
          ),
          const SizedBox(height: 20),
          const _FieldLabel('购买时间'),
          _FakeSelectTile(
            value: _purchaseDate == null ? '未选择' : _formatYmd(_purchaseDate!),
            hint: '新衣物默认记为今天；可改为实际购买日。仅首次创建会默认带日期，再次编辑以您保存的为准。',
            onTap: _pickPurchaseDate,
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
          const _FieldLabel('季节（可多选）'),
          MultiSelectTagWrap(
            labels: addSeasons,
            selectedLabels: _selectedSeasons,
            onToggle: (String label) => setState(() {
              if (_selectedSeasons.contains(label)) {
                _selectedSeasons.remove(label);
              } else {
                _selectedSeasons.add(label);
              }
            }),
          ),
          const SizedBox(height: 20),
          const _FieldLabel('风格（可多选）'),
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
    if (_selectedMembers.isEmpty) {
      showFitGenieToast(context, '请至少选择一名归属人');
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
            memberLabels: List<String>.from(_selectedMembers),
            purchasedAt: _purchaseAtForDb(),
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
              final Uint8List? asJpg = tryCompressMasterToJpeg(masterBytes);
              final Uint8List toUpload = asJpg ?? masterBytes;
              final String masterCt = asJpg != null
                  ? 'image/jpeg'
                  : (_masterMimeType ?? 'image/jpeg');
              final String masterExt =
                  asJpg != null ? 'jpg' : _extForMasterMime(masterCt);
              masterPath = '$owner/${id}_master.$masterExt';
              await _garmentRepository.uploadGarmentImageBytes(
                storagePath: masterPath,
                bytes: toUpload,
                contentType: masterCt,
              );
              masterForThumb = toUpload;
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
          memberLabels: List<String>.from(_selectedMembers),
          purchasedAt: _purchaseAtForDb(),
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
          final Uint8List? asJpg = tryCompressMasterToJpeg(masterBytes);
          final Uint8List toUpload = asJpg ?? masterBytes;
          final String masterCt = asJpg != null
              ? 'image/jpeg'
              : (_masterMimeType ?? 'image/jpeg');
          final String masterExt =
              asJpg != null ? 'jpg' : _extForMasterMime(masterCt);
          masterPath = '$uid/${g.id}_master.$masterExt';
          await _garmentRepository.uploadGarmentImageBytes(
            storagePath: masterPath,
            bytes: toUpload,
            contentType: masterCt,
          );
          masterForThumb = toUpload;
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
        arguments: ClothesDetailRouteArgs(id: saved.id, listSnapshot: saved),
      );
    } finally {
      if (mounted) {
        setState(() => _saveInProgress = false);
      }
    }
  }
}

/// 衣帽库：展示当前用户衣物。
/// 非 [pickerMode]：顶部 [TabBar] 为六类 [kGarmentCategories]；[initialCategory] 为六类之一时选中对应 Tab，null 时默认「衣服」。
/// [pickerMode] 为 true 时为穿搭选品：无 Tab，仅 [initialCategory] 槽位；按 [memberLabel] 过滤，[initialSelectedIds] 回显。
class WardrobeLibraryPage extends StatefulWidget {
  const WardrobeLibraryPage({
    super.key,
    this.initialCategory,
    this.pickerMode = false,
    this.memberLabel,
    this.initialSelectedIds = const <String>{},
  });

  final String? initialCategory;
  final bool pickerMode;
  final String? memberLabel;
  final Set<String> initialSelectedIds;

  @override
  State<WardrobeLibraryPage> createState() => _WardrobeLibraryPageState();
}

class _WardrobeLibraryPageState extends State<WardrobeLibraryPage>
    with SingleTickerProviderStateMixin {
  final GarmentRepository _repo = GarmentRepository();
  List<Garment> _garments = <Garment>[];
  bool _loading = true;
  Set<String> _pickerSelectedIds = <String>{};

  /// 浏览模式下长按进入多选；[pickerMode] 时不使用。
  bool _multiSelectMode = false;
  final Set<String> _bulkSelectedIds = <String>{};

  /// 非 [pickerMode] 下列表当前分类；[pickerMode] 下未使用，仅占位避免 [late] 未初始化。
  String _browseCategory = kGarmentCategories.first;
  TabController? _categoryTabController;

  static int _indexForInitialCategory(String? c) {
    if (c == null || c.trim().isEmpty) {
      return 0;
    }
    final int i = kGarmentCategories.indexOf(c.trim());
    return i < 0 ? 0 : i;
  }

  static const int _kListFetchLimit = 100;
  static const int _kPickerListFetchLimit = 120;
  /// 预取与详情相同的主图路径（[Garment.listDisplayImagePath]），签 URL + 磁盘缓存，进详情可立刻命中同一条缓存。
  static const int _kPrefetchThumbCap = 24;
  static const int _kPrefetchConcurrency = 4;

  @override
  void initState() {
    super.initState();
    if (widget.pickerMode) {
      _pickerSelectedIds = Set<String>.from(widget.initialSelectedIds);
    } else {
      final int tabI = _indexForInitialCategory(widget.initialCategory);
      _browseCategory = kGarmentCategories[tabI];
      _categoryTabController = TabController(
        length: kGarmentCategories.length,
        vsync: this,
        initialIndex: tabI,
      );
    }
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    _categoryTabController?.dispose();
    super.dispose();
  }

  /// 用 [TabBar.onTap] 切换分类。勿用 [TabController.addListener]：列表/图片加载引起重布局时
  /// `listener` 曾误与 Tab 下标偶发失步，把当前类误改到其它 Tab（如「衣服」变「裤子」）。
  void _onWardrobeCategoryTabTapped(int index) {
    if (widget.pickerMode || _categoryTabController == null) {
      return;
    }
    if (index < 0 || index >= kGarmentCategories.length) {
      return;
    }
    final String next = kGarmentCategories[index];
    if (next == _browseCategory) {
      return;
    }
    setState(() {
      _browseCategory = next;
      _multiSelectMode = false;
      _bulkSelectedIds.clear();
    });
    unawaited(_onBrowseCategorySwitched());
  }

  Future<void> _onBrowseCategorySwitched() async {
    if (!SupabaseCredentials.isConfigured || !mounted) {
      return;
    }
    final List<Garment>? mem = WardrobeListCache.get(_browseCategory, false);
    if (mem != null) {
      if (mounted) {
        setState(() {
          _garments = mem;
          _loading = false;
        });
        unawaited(_prefetchThumbnails(mem));
      }
    } else {
      if (mounted) {
        setState(() {
          _garments = <Garment>[];
          _loading = true;
        });
      }
    }
    await _load();
  }

  Future<void> _bootstrap() async {
    if (widget.pickerMode) {
      // 与衣帽库同页签一致：有内存/磁盘缓存时先出列表 + 预取缩略，避免点「选某槽」时长时间骨架屏
      // （网络仍在 _load 中刷新；限类名与 [onlyWearable:false] 与列表页缓存键一致，再按成员过滤展示）。
      final List<Garment>? mem = WardrobeListCache.get(
        widget.initialCategory,
        false,
      );
      if (mem != null) {
        final List<Garment> filtered =
            filterGarmentsByMemberLabel(mem, widget.memberLabel);
        if (mounted) {
          setState(() {
            _garments = filtered;
            _loading = false;
          });
        }
        unawaited(_prefetchThumbnails(filtered));
        unawaited(_load());
        return;
      }
      if (SupabaseCredentials.isConfigured) {
        final String? uid = Supabase.instance.client.auth.currentUser?.id;
        if (uid != null) {
          final List<Garment>? disk = await WardrobeListCache.loadPersisted(
            uid,
            widget.initialCategory,
            false,
          );
          if (disk != null && disk.isNotEmpty) {
            WardrobeListCache.primeMemory(
              widget.initialCategory,
              false,
              disk,
            );
            final List<Garment> filtered =
                filterGarmentsByMemberLabel(disk, widget.memberLabel);
            if (mounted) {
              setState(() {
                _garments = filtered;
                _loading = false;
              });
              unawaited(_prefetchThumbnails(filtered));
            }
          }
        }
      }
      unawaited(_load());
      return;
    }
    final List<Garment>? mem = WardrobeListCache.get(
      _browseCategory,
      false,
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
          _browseCategory,
          false,
        );
        if (disk != null && disk.isNotEmpty) {
          WardrobeListCache.primeMemory(
            _browseCategory,
            false,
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
    if (widget.pickerMode) {
      if (mounted) {
        setState(() {
          if (_garments.isEmpty) {
            _loading = true;
          }
        });
      }
      try {
        final String? userId = Supabase.instance.client.auth.currentUser?.id;
        final List<Garment> raw = await _repo
            .listForCurrentUser(
              limit: _kPickerListFetchLimit,
              category: widget.initialCategory,
              onlyWearable: false,
              listViewOnly: true,
            )
            .timeout(const Duration(seconds: 22));
        if (!mounted) {
          return;
        }
        WardrobeListCache.put(
          widget.initialCategory,
          false,
          raw,
          userId: userId,
        );
        final List<Garment> list =
            filterGarmentsByMemberLabel(raw, widget.memberLabel);
        setState(() {
          _garments = list;
          _loading = false;
        });
        unawaited(_prefetchThumbnails(list));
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
        if (mounted) {
          showFitGenieToast(
            context,
            '衣物列表加载失败，请检查网络后重试',
            success: false,
          );
        }
      }
      return;
    }
    final String? userId = Supabase.instance.client.auth.currentUser?.id;
    final bool showBlockingLoader = _garments.isEmpty;
    if (showBlockingLoader && mounted) {
      setState(() => _loading = true);
    }
    final String categoryForThisRequest = _browseCategory;
    try {
      final List<Garment> list = await _repo
          .listForCurrentUser(
            limit: _kListFetchLimit,
            category: categoryForThisRequest,
            onlyWearable: false,
          )
          .timeout(const Duration(seconds: 22));
      if (!mounted) {
        return;
      }
      if (categoryForThisRequest != _browseCategory) {
        return;
      }
      WardrobeListCache.put(
        categoryForThisRequest,
        false,
        list,
        userId: userId,
      );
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
      if (categoryForThisRequest != _browseCategory) {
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
      if (categoryForThisRequest != _browseCategory) {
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

  void _exitMultiSelect() {
    if (!_multiSelectMode) {
      return;
    }
    setState(() {
      _multiSelectMode = false;
      _bulkSelectedIds.clear();
    });
  }

  void _onWardrobeBulkDeleteTap() {
    if (widget.pickerMode) {
      return;
    }
    if (_bulkSelectedIds.isEmpty) {
      showFitGenieToast(
        context,
        '请先选择要删除的衣物',
        success: false,
      );
      return;
    }
    final int n = _bulkSelectedIds.length;
    if (!SupabaseCredentials.isConfigured) {
      return;
    }
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'bulk_delete',
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder:
          (
        BuildContext _,
        Animation<double> animation,
        Animation<double> secondaryAnimation,
      ) {
        return TDAlertDialog(
          title: n == 1 ? '确认删除该衣物？' : '确认删除已选 $n 件衣物？',
          content: '删除后衣物会从家庭衣帽库中移除，并可能影响已有穿搭推荐记录。',
          leftBtn: TDDialogButtonOptions(
            title: '取消',
            action: () => Navigator.of(context, rootNavigator: true).pop(),
            theme: TDButtonTheme.light,
          ),
          rightBtn: TDDialogButtonOptions(
            title: '确认删除',
            action: () async {
              Navigator.of(context, rootNavigator: true).pop();
              final List<String> ids = List<String>.from(_bulkSelectedIds);
              try {
                await runWithBlockingLoading(
                  context,
                  '正在删除…',
                  () async {
                    for (final String id in ids) {
                      await _repo.deleteGarment(id);
                    }
                  },
                );
                if (!mounted) {
                  return;
                }
                setState(() {
                  _multiSelectMode = false;
                  _bulkSelectedIds.clear();
                });
                showFitGenieToast(context, '已删除', success: true);
                unawaited(_load());
              } catch (e) {
                if (mounted) {
                  showFitGenieToast(
                    context,
                    '删除失败：$e',
                    success: false,
                  );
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
            await FitgenieImageCache.manager.getSingleFile(
              u,
              key: FitgenieImageCache.cacheKeyGarmentImagePath(p),
            );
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
    final String title = widget.pickerMode
        ? '选${kCategoryShortLabel[cat ?? ''] ?? cat ?? '衣物'}'
        : '衣帽库';

    final Widget listScroll = RefreshIndicator(
      color: AppTheme.brand,
      onRefresh: _load,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: _buildWardrobeSlivers(),
      ),
    );

    return PopScope(
      canPop: widget.pickerMode || !_multiSelectMode,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) {
          return;
        }
        if (!widget.pickerMode && _multiSelectMode) {
          _exitMultiSelect();
        }
      },
      child: FitGeniePageScaffold(
        title: title,
        showBack: true,
        onBack: widget.pickerMode
            ? null
            : () {
                if (_multiSelectMode) {
                  _exitMultiSelect();
                } else {
                  Navigator.of(context).maybePop();
                }
              },
        rightText: widget.pickerMode
            ? '完成'
            : (_multiSelectMode ? '删除' : null),
        onRightTap: widget.pickerMode
            ? () {
                final List<Garment> out = <Garment>[];
                for (final Garment g in _garments) {
                  if (_pickerSelectedIds.contains(g.id)) {
                    out.add(g);
                  }
                }
                Navigator.of(context).pop(out);
              }
            : (_multiSelectMode ? _onWardrobeBulkDeleteTap : null),
        rightAction: !widget.pickerMode && !_multiSelectMode
            ? TextButton(
                onPressed: () => Navigator.of(context)
                    .pushNamed(AppRoutes.addClothes)
                    .then((_) => _load()),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.add, size: 20, color: AppTheme.brand),
                    SizedBox(width: 4),
                    Text(
                      '添加衣物',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.brand,
                      ),
                    ),
                  ],
                ),
              )
            : null,
        body: widget.pickerMode
            ? listScroll
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Material(
                    color: Colors.white,
                    child: TabBar(
                      controller: _categoryTabController!,
                      onTap: _onWardrobeCategoryTabTapped,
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
                      tabs: kGarmentCategories
                          .map((String s) => Tab(text: s))
                          .toList(),
                    ),
                  ),
                  Expanded(child: listScroll),
                ],
              ),
      ),
    );
  }

  /// 与 [kGarmentListThumbMaxLongEdge] 同档；兼顾 2～3x 屏两列网格清晰度与内存。
  static const int _kWardrobeThumbMemCacheWidth = 540;

  static const SliverGridDelegate _kWardrobeGridDelegate =
      SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: 2,
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 0.66,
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
    if (widget.pickerMode) {
      if (_loading && _garments.isEmpty) {
        return _buildWardrobeSkeletonSlivers(outer);
      }
      if (_garments.isEmpty) {
        return <Widget>[
          SliverPadding(
            padding: outer,
            sliver: SliverToBoxAdapter(
              child: SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: const Text(
                  '该品类下暂无可选衣物',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppTheme.gray7,
                  ),
                ),
              ),
            ),
          ),
        ];
      }
      return <Widget>[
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
    if (_loading && _garments.isEmpty) {
      return _buildWardrobeSkeletonSlivers(outer);
    }
    if (_garments.isEmpty) {
      return <Widget>[
        SliverPadding(
          padding: outer,
          sliver: SliverToBoxAdapter(
            child: SurfaceCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                widget.initialCategory == null ||
                        widget.initialCategory!.isEmpty
                    ? '还没有衣物。点击右上角「添加衣物」上传原图并保存。'
                    : '该分类下暂无衣物。',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.gray7,
                ),
              ),
            ),
          ),
        ),
      ];
    }
    return <Widget>[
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
    return <Widget>[
      SliverPadding(
        padding: outer,
        sliver: SliverToBoxAdapter(
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: _kWardrobeGridDelegate,
            itemCount: 6,
            itemBuilder: (BuildContext context, int index) {
              return _wardrobeSkeletonCell();
            },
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
          Row(
            children: <Widget>[
              Container(
                height: 20,
                width: 48,
                decoration: BoxDecoration(
                  color: AppTheme.gray3,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                height: 20,
                width: 40,
                decoration: BoxDecoration(
                  color: AppTheme.gray3,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 列表卡片底部：衣物类型 + 关键属性小标签；无品分类标签。
  static Widget _wardrobeCardTagChips(Garment g) {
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

  Widget _buildWardrobeGridItem(Garment g) {
    if (widget.pickerMode) {
      return _buildPickerGridItem(g);
    }
    if (_multiSelectMode) {
      return _buildBrowseMultiSelectGridItem(g);
    }
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openDetail(g),
      onLongPress: () {
        setState(() {
          _multiSelectMode = true;
          _bulkSelectedIds
            ..clear()
            ..add(g.id);
        });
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
                      memCacheWidth: _kWardrobeThumbMemCacheWidth,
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
            _wardrobeCardTagChips(g),
          ],
        ),
      ),
    );
  }

  /// 浏览模式多选：点击卡片切换选中；右上角为「删除」。
  Widget _buildBrowseMultiSelectGridItem(Garment g) {
    final bool on = _bulkSelectedIds.contains(g.id);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fill(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                setState(() {
                  if (on) {
                    _bulkSelectedIds.remove(g.id);
                  } else {
                    _bulkSelectedIds.add(g.id);
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: on ? AppTheme.brand : AppTheme.gray3,
                    width: on ? 2 : 1,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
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
                              memCacheWidth: _kWardrobeThumbMemCacheWidth,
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
                    _wardrobeCardTagChips(g),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: IgnorePointer(
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: Icon(
                  on ? Icons.check_box : Icons.check_box_outline_blank,
                  color: on ? AppTheme.brand : AppTheme.gray6,
                  size: 26,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPickerGridItem(Garment g) {
    final bool on = _pickerSelectedIds.contains(g.id);
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Positioned.fill(
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _openDetail(g),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: on ? AppTheme.brand : AppTheme.gray3,
                    width: on ? 2 : 1,
                  ),
                  boxShadow: const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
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
                              memCacheWidth: _kWardrobeThumbMemCacheWidth,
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
                    _wardrobeCardTagChips(g),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Material(
            color: Colors.transparent,
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                setState(() {
                  if (on) {
                    _pickerSelectedIds.remove(g.id);
                  } else {
                    _pickerSelectedIds.add(g.id);
                  }
                });
              },
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: Icon(
                    on ? Icons.check_box : Icons.check_box_outline_blank,
                    color: on ? AppTheme.brand : AppTheme.gray6,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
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
      if (id == null) {
        if (mounted) {
          setState(() {
            _garment = null;
            _loading = false;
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
      final String? uid = Supabase.instance.client.auth.currentUser?.id;
      final Garment? mem = GarmentDetailCache.get(uid, id);
      if (mem != null) {
        if (mounted) {
          setState(() {
            _garment = mem;
            _loading = false;
            _loadError = null;
          });
        }
        unawaited(_loadGarment(blocking: false));
        return;
      }
      if (snapshot != null && snapshot.id == id) {
        if (mounted) {
          setState(() {
            _garment = snapshot;
            _loading = false;
            _loadError = null;
          });
        }
        unawaited(_loadDiskThenRefresh(id));
        return;
      }
      unawaited(_primeFromDiskOrNetwork(id));
    }
  }

  /// 已有列表行时：异步读上次的详情 JSON，若存在则覆盖为更全字段，再 [getById]。
  Future<void> _loadDiskThenRefresh(String id) async {
    final String? uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) {
      unawaited(_loadGarment(blocking: false));
      return;
    }
    final Garment? disk = await GarmentDetailCache.loadPersisted(uid, id);
    if (!mounted || _routeGarmentId != id) {
      return;
    }
    if (disk != null) {
      GarmentDetailCache.primeMemory(uid, disk);
      setState(() {
        _garment = disk;
        _loadError = null;
      });
    }
    unawaited(_loadGarment(blocking: false));
  }

  /// 仅 id / 无列表快照：先磁盘详情，再无全屏挡板的网络；都没有才全屏加载。
  Future<void> _primeFromDiskOrNetwork(String id) async {
    final String? uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null) {
      final Garment? disk = await GarmentDetailCache.loadPersisted(uid, id);
      if (disk != null && mounted && _routeGarmentId == id) {
        GarmentDetailCache.primeMemory(uid, disk);
        setState(() {
          _garment = disk;
          _loading = false;
          _loadError = null;
        });
        unawaited(_loadGarment(blocking: false));
        return;
      }
    }
    if (mounted && _routeGarmentId == id) {
      await _loadGarment(blocking: true);
    }
  }

  /// [blocking]==false：已有缓存或 [listSnapshot] 时后台补全，不盖全屏转圈。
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
      if (g != null) {
        final String? u = Supabase.instance.client.auth.currentUser?.id;
        if (u != null) {
          GarmentDetailCache.put(u, g);
        }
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

  static String _purchaseDateLabel(Garment g) {
    final DateTime? d = g.purchasedAt ?? g.createdAt;
    if (d == null) {
      return '—';
    }
    final DateTime l = d.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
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
  /// 展示区约为卡片可用宽度的一半，解码像素同步减半。
  static const int _kOriginalPreviewMemWidth = 240;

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
                    alignment: Alignment.center,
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
          child: path != null && path.isNotEmpty
              ? LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints c) {
                    return GarmentSignedImage(
                      imagePath: path,
                      fit: BoxFit.contain,
                      alignment: Alignment.center,
                      layoutWidth: c.maxWidth,
                    );
                  },
                )
              : SizedBox(
                  width: double.infinity,
                  height: 200,
                  child: ColoredBox(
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
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final double side = c.maxWidth * 0.5;
              return Align(
                alignment: Alignment.center,
                child: Material(
                  color: AppTheme.gray2,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _openOriginalImageFullScreen(orig),
                    child: SizedBox(
                      width: side,
                      height: side,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          GarmentSignedImage(
                            imagePath: orig,
                            fit: BoxFit.cover,
                            alignment: Alignment.center,
                            memCacheWidth: _kOriginalPreviewMemWidth,
                            filterQuality: FilterQuality.low,
                ),
                Positioned(
                            right: 4,
                            bottom: 4,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8,
                        vertical: 4,
                      ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      Icons.fullscreen,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 2),
                                    Text(
                                      '查看原图',
                                      style: TextStyle(
                                        fontSize: 11,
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
              );
            },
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
                    value: g.memberLabels.isEmpty
                        ? '—'
                        : g.memberLabels.join('、'),
                    icon: '👨',
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: LabeledValue(
                    label: '购买时间',
                    value: _purchaseDateLabel(g),
                    icon: '📅',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: LabeledValue(
                    label: '温暖度',
                    value: _warmthLabel(g.warmth),
                    icon: '🌡️',
                  ),
                ),
                const SizedBox(width: 16),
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
        'scene': '通勤穿搭',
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
