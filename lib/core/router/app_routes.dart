import 'package:flutter/material.dart';

import '../../app/auth_gate.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../features/auth/auth_pages.dart';
import '../../features/family/family_onboarding_page.dart';
import '../../features/family/family_pages.dart';
import '../../features/family/member_profile_setup_page.dart';
import '../../features/outfit/outfit_pages.dart';
import '../../features/wardrobe/wardrobe_pages.dart';

class AppRoutes {
  static const String wardrobeHome = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String addClothes = '/add-clothes';
  static const String matchingCreate = '/matching-create';
  static const String familyManage = '/family-manage';
  static const String wardrobeLibrary = '/wardrobe-library';
  static const String clothesDetail = '/clothes-detail';
  static const String familyDetail = '/family-detail';
  /// 家庭成员只读预览，右上角「编辑」进入 [FamilyDetailPage]。
  static const String familyMemberPreview = '/family-member-preview';
  static const String memberStat = '/member-stat';
  static const String familyOnboarding = '/family-onboarding';
  static const String memberProfileSetup = '/member-profile-setup';
  static const String tryOn = '/try-on';

  /// 注册到 [MaterialApp.routes]，与 [onGenerateRoute] 一致。
  /// 根路径 `/` 由 [MaterialApp.home] 的 [FitGenieAuthGate] 提供，勿重复写入 routes。
  /// （`/try-on` 需全屏对话框，仅由 [onGenerateRoute] 处理。）
  static Map<String, WidgetBuilder> get materialRoutes =>
      <String, WidgetBuilder>{
        login: (_) => const LoginPage(),
        register: (_) => const RegisterPage(),
        matchingCreate: (_) => const MatchingCreatePage(),
        familyManage: (_) => const FamilyManagePage(),
        clothesDetail: (_) => const ClothesDetailPage(),
        memberStat: (_) => const MemberStatPage(),
        familyOnboarding: (BuildContext ctx) => FamilyOnboardingPage(
              onCompleted: () {
                if (Navigator.of(ctx).canPop()) {
                  Navigator.of(ctx).pop();
                }
              },
            ),
        memberProfileSetup: (BuildContext ctx) => MemberProfileSetupPage(
              onCompleted: () {
                if (Navigator.of(ctx).canPop()) {
                  Navigator.of(ctx).pop();
                }
              },
            ),
      };

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case wardrobeHome:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => SupabaseCredentials.isConfigured
              ? const FitGenieAuthGate()
              : const WardrobeHomePage(),
        );
      case login:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const LoginPage(),
        );
      case register:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const RegisterPage(),
        );
      case addClothes: {
        final Object? a = settings.arguments;
        final String? editId = a is String && a.isNotEmpty ? a : null;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => AddClothesPage(editingGarmentId: editId),
        );
      }
      case matchingCreate:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const MatchingCreatePage(),
        );
      case familyManage:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const FamilyManagePage(),
        );
      case wardrobeLibrary:
        final Object? libArgs = settings.arguments;
        final String? category =
            libArgs is String && libArgs.isNotEmpty ? libArgs : null;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => WardrobeLibraryPage(initialCategory: category),
        );
      case clothesDetail:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const ClothesDetailPage(),
        );
      case familyMemberPreview: {
        final Object? a = settings.arguments;
        final FamilyMemberRouteArgs args = a is FamilyMemberRouteArgs
            ? a
            : const FamilyMemberRouteArgs(displayName: '成员');
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => FamilyMemberPreviewPage(args: args),
        );
      }
      case familyDetail: {
        final Object? a = settings.arguments;
        final FamilyMemberRouteArgs? args = a is FamilyMemberRouteArgs ? a : null;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => FamilyDetailPage(args: args),
        );
      }
      case memberStat:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const MemberStatPage(),
        );
      case tryOn:
        return MaterialPageRoute<void>(
          fullscreenDialog: true,
          settings: settings,
          builder: (_) => const TryOnPage(),
        );
      case familyOnboarding:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (BuildContext ctx) => FamilyOnboardingPage(
            onCompleted: () {
              if (Navigator.of(ctx).canPop()) {
                Navigator.of(ctx).pop();
              }
            },
          ),
        );
      case memberProfileSetup:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (BuildContext ctx) => MemberProfileSetupPage(
            onCompleted: () {
              if (Navigator.of(ctx).canPop()) {
                Navigator.of(ctx).pop();
              }
            },
          ),
        );
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => SupabaseCredentials.isConfigured
              ? const FitGenieAuthGate()
              : const WardrobeHomePage(),
        );
    }
  }
}
