import 'package:flutter/material.dart';

import '../../app/auth_gate.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../features/auth/auth_pages.dart';
import '../../features/family/family_pages.dart';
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
  static const String memberStat = '/member-stat';
  static const String tryOn = '/try-on';

  /// 注册到 [MaterialApp.routes]，与 [onGenerateRoute] 一致。
  /// 根路径 `/` 由 [MaterialApp.home] 的 [FitGenieAuthGate] 提供，勿重复写入 routes。
  /// （`/try-on` 需全屏对话框，仅由 [onGenerateRoute] 处理。）
  static Map<String, WidgetBuilder> get materialRoutes =>
      <String, WidgetBuilder>{
        login: (_) => const LoginPage(),
        register: (_) => const RegisterPage(),
        addClothes: (_) => const AddClothesPage(),
        matchingCreate: (_) => const MatchingCreatePage(),
        familyManage: (_) => const FamilyManagePage(),
        clothesDetail: (_) => const ClothesDetailPage(),
        familyDetail: (_) => const FamilyDetailPage(),
        memberStat: (_) => const MemberStatPage(),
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
      case addClothes:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AddClothesPage(),
        );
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
      case familyDetail:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const FamilyDetailPage(),
        );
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
