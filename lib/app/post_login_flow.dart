import 'dart:async';

import 'package:flutter/material.dart';

import '../core/family/post_login_cloud_sync.dart';
import '../core/family/post_login_prefs.dart';
import '../core/supabase/supabase_credentials.dart';
import '../core/theme/app_theme.dart';
import '../features/family/family_onboarding_page.dart';
import '../features/family/member_profile_setup_page.dart';
import '../features/wardrobe/wardrobe_pages.dart';

/// 登录成功后：未完成家庭码 → 未完成成员资料 → 衣橱首页。
class PostLoginFlow extends StatefulWidget {
  const PostLoginFlow({super.key});

  @override
  State<PostLoginFlow> createState() => _PostLoginFlowState();
}

class _PostLoginFlowState extends State<PostLoginFlow> {
  bool _loading = true;
  _PostLoginStage _stage = _PostLoginStage.loading;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocalThenBackgroundCloud());
  }

  void _setStageFromLocalPrefs(bool ob, bool prof) {
    if (!ob) {
      _stage = _PostLoginStage.onboarding;
    } else if (!prof) {
      _stage = _PostLoginStage.profileSetup;
    } else {
      _stage = _PostLoginStage.home;
    }
  }

  Future<void> _applyCloudAndReconcileStage() async {
    if (!SupabaseCredentials.isConfigured) {
      return;
    }
    try {
      await applyCloudStateToLocalPostLoginPrefs();
    } catch (_) {
      return;
    }
    if (!mounted) {
      return;
    }
    final bool ob = await PostLoginPrefs.isFamilyOnboardingCompleted();
    final bool prof = await PostLoginPrefs.isMemberProfileCompleted();
    if (!mounted) {
      return;
    }
    final _PostLoginStage next = !ob
        ? _PostLoginStage.onboarding
        : !prof
            ? _PostLoginStage.profileSetup
            : _PostLoginStage.home;
    if (next != _stage) {
      setState(() => _stage = next);
    }
  }

  /// 本地已标记「引导 + 资料」均完成时，直接进首页，云端对齐改后台执行，避免每次冷启动白屏转圈。
  /// 未完成引导时仍先 [applyCloudStateToLocalPostLoginPrefs]，减少错页闪烁（换机场景）。
  Future<void> _loadLocalThenBackgroundCloud() async {
    final bool ob0 = await PostLoginPrefs.isFamilyOnboardingCompleted();
    final bool prof0 = await PostLoginPrefs.isMemberProfileCompleted();
    if (!mounted) {
      return;
    }

    if (ob0 && prof0) {
      setState(() {
        _setStageFromLocalPrefs(ob0, prof0);
        _loading = false;
      });
      unawaited(_applyCloudAndReconcileStage());
      return;
    }

    if (SupabaseCredentials.isConfigured) {
      try {
        await applyCloudStateToLocalPostLoginPrefs();
      } catch (_) {
        // 离线等失败时退回下方仅本地 prefs
      }
    }
    final bool ob = await PostLoginPrefs.isFamilyOnboardingCompleted();
    final bool prof = await PostLoginPrefs.isMemberProfileCompleted();
    if (!mounted) {
      return;
    }
    setState(() {
      _setStageFromLocalPrefs(ob, prof);
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: AppTheme.bg,
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.brand),
        ),
      );
    }
    switch (_stage) {
      case _PostLoginStage.loading:
        return const SizedBox.shrink();
      case _PostLoginStage.onboarding:
        return FamilyOnboardingPage(
          onCompleted: () {
            setState(() => _stage = _PostLoginStage.profileSetup);
          },
        );
      case _PostLoginStage.profileSetup:
        return MemberProfileSetupPage(
          onCompleted: () {
            setState(() => _stage = _PostLoginStage.home);
          },
        );
      case _PostLoginStage.home:
        return const WardrobeHomePage();
    }
  }
}

enum _PostLoginStage {
  loading,
  onboarding,
  profileSetup,
  home,
}
