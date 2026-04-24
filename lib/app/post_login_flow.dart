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

  /// 先读本地 [PostLoginPrefs] 立刻出界面，再从 Supabase 补齐 prefs 后可能改阶段，避免冷启动长白屏。
  Future<void> _loadLocalThenBackgroundCloud() async {
    final bool ob = await PostLoginPrefs.isFamilyOnboardingCompleted();
    final bool prof = await PostLoginPrefs.isMemberProfileCompleted();
    if (!mounted) {
      return;
    }
    setState(() {
      _setStageFromLocalPrefs(ob, prof);
      _loading = false;
    });
    if (SupabaseCredentials.isConfigured) {
      unawaited(_applyCloudAndReconcile());
    }
  }

  Future<void> _applyCloudAndReconcile() async {
    try {
      await applyCloudStateToLocalPostLoginPrefs();
    } catch (_) {
      // 已由 [applyCloudStateToLocalPostLoginPrefs] 内部 try/catch，此处兜底
    }
    if (!mounted) {
      return;
    }
    final bool ob = await PostLoginPrefs.isFamilyOnboardingCompleted();
    final bool prof = await PostLoginPrefs.isMemberProfileCompleted();
    if (!mounted) {
      return;
    }
    setState(() {
      _setStageFromLocalPrefs(ob, prof);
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
