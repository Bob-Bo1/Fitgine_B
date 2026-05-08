import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class WardrobeHomeSideMenuLayer extends StatelessWidget {
  const WardrobeHomeSideMenuLayer({
    super.key,
    required this.slideAnimation,
    required this.onMaskTap,
    required this.headerLeftText,
    required this.headerRightLabel,
    required this.onHeaderRightTap,
    required this.onFamilyManage,
    required this.onTaxonomyManage,
    required this.onClearCache,
    required this.onVersionInfo,
  });

  final Animation<double> slideAnimation;
  final VoidCallback onMaskTap;

  final String headerLeftText;
  final String headerRightLabel;
  final VoidCallback onHeaderRightTap;

  final VoidCallback onFamilyManage;
  final VoidCallback onTaxonomyManage;
  final VoidCallback onClearCache;
  final VoidCallback onVersionInfo;

  static const double _kPanelWidthFraction = 0.7;

  @override
  Widget build(BuildContext context) {
    final double w = MediaQuery.sizeOf(context).width;
    final double panelW = w * _kPanelWidthFraction;
    return RepaintBoundary(
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: FadeTransition(
                opacity: slideAnimation,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onMaskTap,
                  child: const ColoredBox(
                    color: Color(0x66000000),
                  ),
                ),
              ),
            ),
            FadeTransition(
              opacity: slideAnimation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(-0.3, 0),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: slideAnimation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
                child: RepaintBoundary(
                  child: SizedBox(
                    width: panelW,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F7FC).withValues(alpha: 0.98),
                        borderRadius: const BorderRadius.only(
                          topRight: Radius.circular(18),
                          bottomRight: Radius.circular(18),
                        ),
                        border: Border.all(
                          color: Colors.white,
                          width: 1.2,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: AppTheme.brand.withValues(alpha: 0.08),
                            blurRadius: 20,
                            offset: const Offset(4, 0),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        right: false,
                        child: _SideMenuContent(
                          headerLeftText: headerLeftText,
                          headerRightLabel: headerRightLabel,
                          onHeaderRightTap: onHeaderRightTap,
                          onFamilyManage: onFamilyManage,
                          onTaxonomyManage: onTaxonomyManage,
                          onClearCache: onClearCache,
                          onVersionInfo: onVersionInfo,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideMenuContent extends StatelessWidget {
  const _SideMenuContent({
    required this.headerLeftText,
    required this.headerRightLabel,
    required this.onHeaderRightTap,
    required this.onFamilyManage,
    required this.onTaxonomyManage,
    required this.onClearCache,
    required this.onVersionInfo,
  });

  final String headerLeftText;
  final String headerRightLabel;
  final VoidCallback onHeaderRightTap;
  final VoidCallback onFamilyManage;
  final VoidCallback onTaxonomyManage;
  final VoidCallback onClearCache;
  final VoidCallback onVersionInfo;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  headerLeftText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.gray10,
                    height: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onHeaderRightTap,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: AppTheme.brand,
                ),
                child: Text(
                  headerRightLabel,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: AppTheme.gray3),
        _MenuRow(
          icon: Icons.group_outlined,
          label: '家庭管理',
          onTap: onFamilyManage,
        ),
        _MenuRow(
          icon: Icons.tune_rounded,
          label: '编辑衣物类型 / 关键属性表',
          onTap: onTaxonomyManage,
        ),
        _MenuRow(
          icon: Icons.delete_outline_rounded,
          label: '清除缓存',
          onTap: onClearCache,
        ),
        _MenuRow(
          icon: Icons.info_outline_rounded,
          label: '版本信息',
          onTap: onVersionInfo,
        ),
        const Spacer(),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 22, color: AppTheme.gray8),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.gray10,
                  ),
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: AppTheme.gray6,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
