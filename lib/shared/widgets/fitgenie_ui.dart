import 'package:flutter/material.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';

void showFitGenieToast(
  BuildContext context,
  String message, {
  bool success = false,
}) {
  /// TDesign [TDToast.showSuccess] 默认 [maxLines]=1，横排胶囊 maxWidth≈191，易把中文长句打成「⋯」。
  const int kToastMessageMaxLines = 3;

  if (success) {
    TDToast.showSuccess(
      message,
      context: context,
      duration: const Duration(milliseconds: 1600),
      maxLines: kToastMessageMaxLines,
    );
    return;
  }

  TDToast.showText(
    message,
    context: context,
    duration: const Duration(milliseconds: 1600),
    maxLines: kToastMessageMaxLines,
  );
}

Future<void> showMockLoading(
  BuildContext context, {
  required String message,
  Duration duration = const Duration(milliseconds: 1200),
}) async {
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'loading',
    barrierColor: Colors.black.withValues(alpha: 0.14),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder:
        (
          BuildContext _,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) {
          return Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 220,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: _LoadingBody(message: message),
              ),
            ),
          );
        },
  );

  await Future<void>.delayed(duration);
  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pop();
  }
}

/// Shows a non-dismissible loading dialog until [action] completes.
///
/// When [cancelLabel] 与 [onCancelRequested] 同时非空时，在文案下方显示「取消」：先调用 [onCancelRequested]
///（用于中止网络请求等），再关闭弹层；[action] 结束时不再次 pop。
Future<void> runWithBlockingLoading(
  BuildContext context,
  String message,
  Future<void> Function() action, {
  String? cancelLabel,
  VoidCallback? onCancelRequested,
}) async {
  bool dialogClosedByCancel = false;
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'loading',
    barrierColor: Colors.black.withValues(alpha: 0.14),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder:
        (
          BuildContext _,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
        ) {
          return Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(minWidth: 220, maxWidth: 300),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: _LoadingBody(
                  message: message,
                  cancelLabel: cancelLabel,
                  onCancel: cancelLabel != null && onCancelRequested != null
                      ? () {
                          onCancelRequested();
                          dialogClosedByCancel = true;
                          Navigator.of(context, rootNavigator: true).pop();
                        }
                      : null,
                ),
              ),
            ),
          );
        },
  );
  try {
    await action();
  } finally {
    if (context.mounted && !dialogClosedByCancel) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }
}

class _LoadingBody extends StatelessWidget {
  const _LoadingBody({
    required this.message,
    this.cancelLabel,
    this.onCancel,
  });

  final String message;
  final String? cancelLabel;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const TDLoading(
          size: TDLoadingSize.large,
          icon: TDLoadingIcon.circle,
          iconColor: AppTheme.brand,
        ),
        const SizedBox(height: 16),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.gray8,
            height: 1.5,
          ),
        ),
        if (onCancel != null &&
            cancelLabel != null &&
            cancelLabel!.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: onCancel,
              child: Text(
                cancelLabel!,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.gray8,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class FitGeniePageScaffold extends StatelessWidget {
  const FitGeniePageScaffold({
    super.key,
    this.title,
    this.showBack = false,
    this.onBack,
    this.leading,
    this.rightText,
    this.onRightTap,
    this.rightAction,
    required this.body,
    this.bottomBar,
    this.backgroundColor,
  });

  final String? title;
  final bool showBack;
  final VoidCallback? onBack;
  /// 无返回键时显示在标题栏左侧（如当前用户昵称）；有返回键时忽略。
  final Widget? leading;
  final String? rightText;
  final VoidCallback? onRightTap;
  /// When set, replaces [rightText] / [onRightTap] (e.g. icon buttons).
  final Widget? rightAction;
  final Widget body;
  final Widget? bottomBar;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor ?? AppTheme.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            if (title case final String titleStr)
              _PageNavBar(
                title: titleStr,
                showBack: showBack,
                onBack: onBack,
                leading: leading,
                rightText: rightText,
                onRightTap: onRightTap,
                rightAction: rightAction,
              ),
            Expanded(child: body),
          ],
        ),
      ),
      bottomNavigationBar: bottomBar,
    );
  }
}

Widget _buildNavRight({
  required Widget? rightAction,
  required String? rightText,
  required VoidCallback? onRightTap,
}) {
  if (rightAction != null) {
    return rightAction;
  }
  final String? rt = rightText;
  if (rt == null) {
    return const SizedBox(width: 48);
  }
  return TextButton(
    onPressed: onRightTap,
    child: Text(
      rt,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: AppTheme.brand,
      ),
    ),
  );
}

class _PageNavBar extends StatelessWidget {
  const _PageNavBar({
    required this.title,
    required this.showBack,
    this.onBack,
    this.leading,
    this.rightText,
    this.onRightTap,
    this.rightAction,
  });

  final String title;
  final bool showBack;
  final VoidCallback? onBack;
  final Widget? leading;
  final String? rightText;
  final VoidCallback? onRightTap;
  final Widget? rightAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppTheme.gray3, width: 0.7)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: showBack
                ? IconButton(
                    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                    color: AppTheme.gray10,
                  )
                : (leading != null
                    ? Padding(
                        padding: const EdgeInsets.only(left: 4, right: 4),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: DefaultTextStyle.merge(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.gray10,
                            ),
                            child: leading!,
                          ),
                        ),
                      )
                    : const SizedBox(width: 48)),
          ),
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: _buildNavRight(
              rightAction: rightAction,
              rightText: rightText,
              onRightTap: onRightTap,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionTitleRow extends StatelessWidget {
  const SectionTitleRow({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.gray10,
            ),
          ),
        ),
        if (trailing case final Widget widget) widget,
      ],
    );
  }
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class SelectableTagRow extends StatelessWidget {
  const SelectableTagRow({
    super.key,
    required this.labels,
    required this.selectedLabel,
    required this.onSelect,
  });

  final List<String> labels;
  final String selectedLabel;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: labels
            .map(
              (String label) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TDSelectTag(
                  key: ValueKey<String>('row-$label-$selectedLabel'),
                  label,
                  theme: TDTagTheme.primary,
                  isLight: true,
                  shape: TDTagShape.round,
                  isSelected: label == selectedLabel,
                  onSelectChanged: (_) => onSelect(label),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class MultiSelectTagWrap extends StatelessWidget {
  const MultiSelectTagWrap({
    super.key,
    required this.labels,
    required this.selectedLabels,
    required this.onToggle,
  });

  final List<String> labels;
  final Set<String> selectedLabels;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: labels
          .map(
            (String label) => TDSelectTag(
              key: ValueKey<String>(
                'wrap-$label-${selectedLabels.contains(label)}',
              ),
              label,
              theme: TDTagTheme.primary,
              isLight: true,
              shape: TDTagShape.round,
              isSelected: selectedLabels.contains(label),
              onSelectChanged: (_) => onToggle(label),
            ),
          )
          .toList(),
    );
  }
}

class BottomActionContainer extends StatelessWidget {
  const BottomActionContainer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: SafeArea(top: false, child: child),
    );
  }
}

class FitGenieBottomNav extends StatelessWidget {
  const FitGenieBottomNav({super.key, required this.currentIndex});

  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    return BottomActionContainer(
      child: TDBottomTabBar(
        TDBottomTabBarBasicType.iconText,
        currentIndex: currentIndex,
        barHeight: 56,
        componentType: TDBottomTabBarComponentType.label,
        navigationTabs: <TDBottomTabBarTabConfig>[
          TDBottomTabBarTabConfig(
            tabText: '衣帽库',
            selectedIcon: const Icon(
              Icons.checkroom_rounded,
              color: AppTheme.brand,
            ),
            unselectedIcon: const Icon(
              Icons.checkroom_outlined,
              color: AppTheme.gray7,
            ),
            onTap: () {
              if (currentIndex != 0) {
                Navigator.of(
                  context,
                ).pushReplacementNamed(AppRoutes.wardrobeHome);
              }
            },
          ),
          TDBottomTabBarTabConfig(
            tabText: '穿搭',
            selectedIcon: const Icon(
              Icons.auto_awesome_rounded,
              color: AppTheme.brand,
            ),
            unselectedIcon: const Icon(
              Icons.auto_awesome_outlined,
              color: AppTheme.gray7,
            ),
            onTap: () {
              if (currentIndex != 1) {
                Navigator.of(
                  context,
                ).pushReplacementNamed(AppRoutes.matchingCreate);
              }
            },
          ),
          TDBottomTabBarTabConfig(
            tabText: '家庭',
            selectedIcon: const Icon(
              Icons.family_restroom_rounded,
              color: AppTheme.brand,
            ),
            unselectedIcon: const Icon(
              Icons.family_restroom_outlined,
              color: AppTheme.gray7,
            ),
            onTap: () {
              if (currentIndex != 2) {
                Navigator.of(
                  context,
                ).pushReplacementNamed(AppRoutes.familyManage);
              }
            },
          ),
        ],
      ),
    );
  }
}

class LabeledValue extends StatelessWidget {
  const LabeledValue({
    super.key,
    required this.label,
    required this.value,
    this.icon,
  });

  final String label;
  final String value;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Text(icon!, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.gray10,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
