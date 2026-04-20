import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/router/app_routes.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/garment_repository.dart';
import '../../data/repositories/profile_repository.dart';
import '../../shared/mock/mock_data.dart';
import '../../shared/widgets/fitgenie_ui.dart';

class FamilyManagePage extends StatefulWidget {
  const FamilyManagePage({super.key});

  @override
  State<FamilyManagePage> createState() => _FamilyManagePageState();
}

class _FamilyManagePageState extends State<FamilyManagePage> {
  final ProfileRepository _profileRepository = ProfileRepository();
  final GarmentRepository _garmentRepository = GarmentRepository();

  String? _subtitleLine;
  bool _headerLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHeader();
  }

  Future<void> _loadHeader() async {
    if (!SupabaseCredentials.isConfigured) {
      if (mounted) {
        setState(() {
          _subtitleLine = null;
          _headerLoading = false;
        });
      }
      return;
    }
    try {
      final profile = await _profileRepository.fetchCurrentProfile();
      final garments = await _garmentRepository.listForCurrentUser(limit: 500);
      final String? email =
          Supabase.instance.client.auth.currentUser?.email;
      if (!mounted) {
        return;
      }
      final String? display = profile?.displayName?.trim();
      final String name = (display != null && display.isNotEmpty)
          ? display
          : (email ?? '已登录');
      setState(() {
        _subtitleLine = '$name · ${email ?? ''} · ${garments.length}件衣物';
        _headerLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _subtitleLine = Supabase.instance.client.auth.currentUser?.email ??
              '已连接 Supabase';
          _headerLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FitGeniePageScaffold(
      title: '家庭管理',
      showBack: true,
      rightText: '+',
      onRightTap: () => Navigator.of(context).pushNamed(AppRoutes.familyDetail),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 116),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _buildFamilyHeader(context),
            const SizedBox(height: 12),
            _buildPermissionLegend(),
            const SizedBox(height: 12),
            _buildMemberList(context),
            const SizedBox(height: 12),
            _buildAddMember(context),
            const SizedBox(height: 12),
            _buildStatsEntry(context),
            const SizedBox(height: 12),
            _buildShareEntry(context),
          ],
        ),
      ),
      bottomBar: BottomActionContainer(
        child: Row(
          children: <Widget>[
            Expanded(
              child: TDButton(
                text: '权限设置',
                size: TDButtonSize.large,
                type: TDButtonType.fill,
                theme: TDButtonTheme.light,
                iconWidget: const Text('⚙️'),
                onTap: () => showFitGenieToast(context, '已展开权限说明和查看范围原型'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TDButton(
                text: '查看统计',
                size: TDButtonSize.large,
                theme: TDButtonTheme.primary,
                iconWidget: const Text('📊'),
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.memberStat),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFamilyHeader(BuildContext context) {
    final String subtitle = _headerLoading
        ? '加载中…'
        : (_subtitleLine ??
            '4位成员 · 28件衣物（演示数据，未配置云端时显示）');
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppTheme.brandLight,
              borderRadius: BorderRadius.circular(16),
            ),
            alignment: Alignment.center,
            child: const Text('🏠', style: TextStyle(fontSize: 32)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  '我的家庭',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 14, color: AppTheme.gray7),
                ),
              ],
            ),
          ),
          TDButton(
            text: '编辑',
            type: TDButtonType.fill,
            theme: TDButtonTheme.light,
            size: TDButtonSize.small,
            onTap: null,
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionLegend() {
    Widget item(Color color, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.gray1,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: <Widget>[
          item(AppTheme.brand, '管理员'),
          item(AppTheme.success, '成员'),
          item(AppTheme.warning, '访客'),
        ],
      ),
    );
  }

  Widget _buildMemberList(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            '家庭成员',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
        ),
        const SizedBox(height: 12),
        ...familyMembers.map(
          (MemberItem member) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: member.name == '奶奶'
                  ? () => showFitGenieToast(context, '左滑删除成员原型可在后续 App 中实现')
                  : () =>
                        Navigator.of(context).pushNamed(AppRoutes.familyDetail),
              child: SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: member.roleBackground,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        member.avatar,
                        style: const TextStyle(fontSize: 28),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Text(
                                member.name,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  color: AppTheme.gray10,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: member.roleBackground,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  member.role,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: member.roleColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            member.permission,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.gray7,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppTheme.gray6,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAddMember(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.of(context).pushNamed(AppRoutes.familyDetail),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.gray5),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            CircleAvatar(
              radius: 16,
              backgroundColor: AppTheme.brandLight,
              child: Text('+', style: TextStyle(color: AppTheme.brand)),
            ),
            SizedBox(width: 8),
            Text(
              '添加新成员',
              style: TextStyle(fontSize: 15, color: AppTheme.gray10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsEntry(BuildContext context) {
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
                  child: _HeaderKpi(value: '42', label: '本月穿搭'),
                ),
                Expanded(
                  child: _HeaderKpi(value: '8', label: '常用单品'),
                ),
                Expanded(
                  child: _HeaderKpi(value: '3', label: '风格偏好'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShareEntry(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showFitGenieToast(context, '已打开家庭穿搭方案分享原型'),
      child: SurfaceCard(
        padding: const EdgeInsets.all(16),
        child: const Row(
          children: <Widget>[
            _ShareIcon(),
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

class FamilyDetailPage extends StatefulWidget {
  const FamilyDetailPage({super.key});

  @override
  State<FamilyDetailPage> createState() => _FamilyDetailPageState();
}

class _FamilyDetailPageState extends State<FamilyDetailPage> {
  final TextEditingController _nameController = TextEditingController(
    text: '爸爸',
  );
  final Set<String> _styles = <String>{'简约', '商务'};
  String _permission = '可编辑所有衣物';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FitGeniePageScaffold(
      title: '成员信息',
      showBack: true,
      rightText: '保存',
      onRightTap: _saveMember,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _buildAvatarSection(),
            const SizedBox(height: 12),
            _buildFormCard(),
            const SizedBox(height: 12),
            _buildPermissionCard(),
            const SizedBox(height: 12),
            _buildDeleteCard(),
          ],
        ),
      ),
      bottomBar: BottomActionContainer(
        child: TDButton(
          text: '保存修改',
          size: TDButtonSize.large,
          isBlock: true,
          theme: TDButtonTheme.primary,
          disabled: _nameController.text.trim().isEmpty,
          onTap: _saveMember,
        ),
      ),
    );
  }

  Widget _buildAvatarSection() {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: const <Widget>[
          Stack(
            children: <Widget>[
              CircleAvatar(
                radius: 50,
                backgroundColor: AppTheme.brandLight,
                child: Text('👨', style: TextStyle(fontSize: 48)),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: AppTheme.brand,
                  child: Text('📷', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
          SizedBox(height: 12),
          Text('点击更换头像', style: TextStyle(fontSize: 13, color: AppTheme.gray7)),
        ],
      ),
    );
  }

  Widget _buildFormCard() {
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TDInput(
            leftLabel: '姓名',
            controller: _nameController,
            hintText: '请输入成员姓名',
            showBottomDivider: false,
            backgroundColor: Colors.white,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 20),
          const Text(
            '身材信息',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          Row(
            children: const <Widget>[
              Expanded(
                child: _MiniStatInput(label: '身高(cm)', value: '175'),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _MiniStatInput(label: '体重(kg)', value: '70'),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _MiniStatInput(label: '体型', value: '标准'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _SimpleSelectField(title: '肤色', value: '偏白'),
          const SizedBox(height: 20),
          const Text(
            '风格偏好',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          MultiSelectTagWrap(
            labels: addStyles,
            selectedLabels: _styles,
            onToggle: (String value) => setState(() {
              if (_styles.contains(value)) {
                _styles.remove(value);
              } else {
                _styles.add(value);
              }
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard() {
    const List<Map<String, String>> options = <Map<String, String>>[
      <String, String>{'title': '可编辑所有衣物', 'desc': '可查看和编辑所有家庭成员的衣物'},
      <String, String>{'title': '仅编辑自己衣物', 'desc': '只能查看所有衣物，但只能编辑自己的衣物'},
      <String, String>{'title': '仅查看权限', 'desc': '只能查看衣物，不能进行任何编辑操作'},
      <String, String>{'title': '仅查看指定成员衣物', 'desc': '只能查看指定成员的衣物（如仅查看儿童衣物）'},
    ];

    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '权限设置',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          ...options.map(
            (Map<String, String> option) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PermissionOption(
                title: option['title']!,
                desc: option['desc']!,
                active: _permission == option['title'],
                onTap: () => setState(() => _permission = option['title']!),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeleteCard() {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _deleteMember,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFDECEE),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(
          children: <Widget>[
            _DeleteIcon(),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '删除成员',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.error,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '删除后该成员的衣物将归入家庭共享',
                    style: TextStyle(fontSize: 13, color: AppTheme.gray7),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _saveMember() {
    if (_nameController.text.trim().isEmpty) {
      showFitGenieToast(context, '姓名不能为空');
      return;
    }
    showFitGenieToast(context, '成员信息已保存', success: true);
  }

  void _deleteMember() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'delete-member',
      barrierColor: Colors.black.withValues(alpha: 0.35),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder:
          (
            BuildContext _,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) {
            return TDAlertDialog(
              title: '删除家庭成员？',
              content: '删除后该成员将失去共享衣帽库访问权限，衣物会转入家庭共享池。',
              leftBtn: TDDialogButtonOptions(
                title: '取消',
                action: () => Navigator.of(context, rootNavigator: true).pop(),
                theme: TDButtonTheme.light,
              ),
              rightBtn: TDDialogButtonOptions(
                title: '删除成员',
                action: () {
                  Navigator.of(context, rootNavigator: true).pop();
                  Navigator.of(context).pushNamedAndRemoveUntil(
                    AppRoutes.familyManage,
                    (Route<dynamic> route) => false,
                  );
                },
                theme: TDButtonTheme.danger,
              ),
            );
          },
    ).then((_) {
      if (mounted) {
        showFitGenieToast(context, '成员已删除，正在返回家庭管理页');
      }
    });
  }
}

class MemberStatPage extends StatefulWidget {
  const MemberStatPage({super.key});

  @override
  State<MemberStatPage> createState() => _MemberStatPageState();
}

class _MemberStatPageState extends State<MemberStatPage> {
  bool _weekMode = false;
  String _month = '2024年4月';

  @override
  Widget build(BuildContext context) {
    final List<BarPoint> points = _weekMode
        ? weeklyBarPoints
        : monthlyBarPoints;

    return FitGeniePageScaffold(
      title: '穿搭统计',
      showBack: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _buildHeader(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _buildMonthlyCard(),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _buildChart(points),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _buildFavorites(),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _buildStyles(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      decoration: const BoxDecoration(gradient: AppTheme.primaryGradient),
      child: const Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              CircleAvatar(
                radius: 36,
                backgroundColor: Color(0x33FFFFFF),
                child: Text('👨', style: TextStyle(fontSize: 36)),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '爸爸',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '管理员 · 加入家庭 128 天',
                      style: TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: _HeaderKpi(value: '42', label: '总穿搭'),
              ),
              Expanded(
                child: _HeaderKpi(value: '12', label: '衣物数'),
              ),
              Expanded(
                child: _HeaderKpi(value: '3', label: '风格偏好'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMonthlyCard() {
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  '本月穿搭次数',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  setState(
                    () => _month = _month == '2024年4月' ? '2024年3月' : '2024年4月',
                  );
                  showFitGenieToast(context, '已切换为$_month');
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.gray2,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$_month ▼',
                    style: const TextStyle(fontSize: 13, color: AppTheme.gray8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            _weekMode ? '22' : '14',
            style: const TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.w700,
              color: AppTheme.brand,
              height: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _weekMode ? '本周共穿搭 22 次' : '本月共穿搭 14 次',
            style: const TextStyle(fontSize: 14, color: AppTheme.gray7),
          ),
        ],
      ),
    );
  }

  Widget _buildChart(List<BarPoint> points) {
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text(
                  '穿搭趋势',
                  style: TextStyle(fontSize: 14, color: AppTheme.gray8),
                ),
              ),
              _ChartModeTab(
                label: '周',
                active: _weekMode,
                onTap: () {
                  setState(() => _weekMode = true);
                  showFitGenieToast(context, '已切换到按周统计');
                },
              ),
              const SizedBox(width: 8),
              _ChartModeTab(
                label: '月',
                active: !_weekMode,
                onTap: () {
                  setState(() => _weekMode = false);
                  showFitGenieToast(context, '已切换到按月统计');
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 170,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: points
                  .map(
                    (BarPoint point) => Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          SizedBox(
                            height: 18,
                            child: Text(
                              point.value,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.gray7,
                              ),
                            ),
                          ),
                          Container(
                            width: 24,
                            height: 120 * point.heightFactor,
                            decoration: BoxDecoration(
                              color: point.highlight
                                  ? AppTheme.brand
                                  : AppTheme.brandLight,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            point.label,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.gray7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFavorites() {
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '常用单品 TOP5',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          ...favoriteItems.map(
            (FavoriteItem item) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.gray1,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      gradient: item.highlight
                          ? const LinearGradient(
                              colors: <Color>[
                                Color(0xFFFFD700),
                                Color(0xFFFFA500),
                              ],
                            )
                          : null,
                      color: item.highlight ? null : AppTheme.brand,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${item.rank}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      item.icon,
                      style: const TextStyle(fontSize: 24),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          item.name,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.countText,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.gray7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 80,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.gray3,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: item.progress,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.brand,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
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

  Widget _buildStyles() {
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            '风格偏好',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: styleUsage
                .map(
                  (StyleUsageItem item) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: item.highlight
                          ? AppTheme.brandLight
                          : AppTheme.gray1,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          item.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: item.highlight
                                ? FontWeight.w500
                                : FontWeight.w400,
                            color: item.highlight
                                ? AppTheme.brand
                                : AppTheme.gray8,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.percent,
                          style: TextStyle(
                            fontSize: 12,
                            color: item.highlight
                                ? AppTheme.brand
                                : AppTheme.gray7,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _HeaderKpi extends StatelessWidget {
  const _HeaderKpi({required this.value, required this.label});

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

class _ShareIcon extends StatelessWidget {
  const _ShareIcon();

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

class _DeleteIcon extends StatelessWidget {
  const _DeleteIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppTheme.error,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: const Text('⚠️', style: TextStyle(fontSize: 20)),
    );
  }
}

class _MiniStatInput extends StatelessWidget {
  const _MiniStatInput({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: AppTheme.gray1,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            value,
            style: const TextStyle(fontSize: 15, color: AppTheme.gray10),
          ),
        ),
      ],
    );
  }
}

class _SimpleSelectField extends StatelessWidget {
  const _SimpleSelectField({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppTheme.gray1,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(value, style: const TextStyle(fontSize: 15)),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppTheme.gray7,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PermissionOption extends StatelessWidget {
  const _PermissionOption({
    required this.title,
    required this.desc,
    required this.active,
    required this.onTap,
  });

  final String title;
  final String desc;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: active ? AppTheme.brandLight : AppTheme.gray1,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active ? AppTheme.brand : Colors.transparent,
            width: 2,
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: active ? AppTheme.brand : AppTheme.gray5,
                  width: 2,
                ),
                color: active ? AppTheme.brand : Colors.transparent,
              ),
              child: active
                  ? const Center(
                      child: CircleAvatar(
                        radius: 4,
                        backgroundColor: Colors.white,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: active ? AppTheme.brand : AppTheme.gray10,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartModeTab extends StatelessWidget {
  const _ChartModeTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: active ? AppTheme.brandLight : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: active ? AppTheme.brand : AppTheme.gray7,
          ),
        ),
      ),
    );
  }
}
