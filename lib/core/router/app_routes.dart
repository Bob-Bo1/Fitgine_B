import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../app/auth_gate.dart';
import '../../data/models/garment.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../features/auth/auth_pages.dart';
import '../../features/family/family_onboarding_page.dart';
import '../../features/family/family_pages.dart';
import '../../features/family/member_profile_setup_page.dart';
import '../../features/outfit/outfit_detail_page.dart';
import '../../features/outfit/outfit_edit_page.dart';
import '../../features/outfit/outfit_generate_input_page.dart';
import '../../features/outfit/outfit_history_page.dart';
import '../../features/outfit/outfit_library_page.dart';
import '../../features/outfit/outfit_pages.dart';
import '../../features/outfit/outfit_route_args.dart';
import '../../features/outfit/try_on_page.dart';
import '../../features/wardrobe/garment_taxonomy_editor_page.dart';
import '../../features/wardrobe/wardrobe_library_route_args.dart';
import '../../features/wardrobe/wardrobe_pages.dart';

class AppRoutes {
  static const String wardrobeHome = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String addClothes = '/add-clothes';
  static const String matchingCreate = '/matching-create';
  static const String outfitGenerateInput = '/outfit-generate';
  static const String familyManage = '/family-manage';
  static const String wardrobeLibrary = '/wardrobe-library';
  static const String outfitLibrary = '/outfit-library';
  static const String outfitHistory = '/outfit-history';
  static const String outfitDetail = '/outfit-detail';
  static const String outfitEdit = '/outfit-edit';
  static const String clothesDetail = '/clothes-detail';
  static const String familyDetail = '/family-detail';

  /// 家庭成员只读预览，右上角「编辑」进入 [FamilyDetailPage]。
  static const String familyMemberPreview = '/family-member-preview';
  static const String familyOnboarding = '/family-onboarding';
  static const String memberProfileSetup = '/member-profile-setup';
  static const String tryOn = '/try-on';
  static const String garmentTaxonomy = '/garment-taxonomy';

  /// 进入 [AddClothesPage] 编辑已有衣物：携带详情/列表**当前屏**的 [Garment] 快照，避免再请求 `getById` 与整图下载；可选 [previewImageBytes] 为已解码原图（一般可省略，用路径懒加载展示）。
  static Object addClothesEditArgs({
    required Garment editingGarment,
    Uint8List? previewImageBytes,
  }) => AddClothesRouteArgs(
    editingGarment: editingGarment,
    previewImageBytes: previewImageBytes,
  );

  /// 注册到 [MaterialApp.routes]，与 [onGenerateRoute] 一致。
  /// 根路径 `/` 由 [MaterialApp.home] 的 [FitGenieAuthGate] 提供，勿重复写入 routes。
  /// （`/try-on` 需全屏对话框，仅由 [onGenerateRoute] 处理。）
  static Map<String, WidgetBuilder> get materialRoutes =>
      <String, WidgetBuilder>{
        login: (_) => const LoginPage(),
        register: (_) => const RegisterPage(),
        familyManage: (_) => const FamilyManagePage(),
        clothesDetail: (_) => const ClothesDetailPage(),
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

  static PageRouteBuilder<T> _noAnimRoute<T>({
    required WidgetBuilder builder,
    RouteSettings? settings,
  }) {
    return PageRouteBuilder<T>(
      settings: settings,
      transitionDuration: Duration.zero,
      reverseTransitionDuration: Duration.zero,
      pageBuilder:
          (
            BuildContext context,
            Animation<double> animation,
            Animation<double> secondaryAnimation,
          ) => builder(context),
    );
  }

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case wardrobeHome:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => SupabaseCredentials.isConfigured
              ? const FitGenieAuthGate()
              : const WardrobeHomePage(),
        );
      case login:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const LoginPage(),
        );
      case register:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const RegisterPage(),
        );
      case addClothes:
        {
          final Object? a = settings.arguments;
          String? editId;
          Garment? editingGarment;
          Uint8List? previewBytes;
          if (a is AddClothesRouteArgs) {
            editingGarment = a.editingGarment;
            previewBytes = a.previewImageBytes;
            editId = editingGarment.id;
          } else if (a is String && a.isNotEmpty) {
            editId = a;
          }
          return _noAnimRoute<void>(
            settings: settings,
            builder: (_) => AddClothesPage(
              editingGarmentId: editId,
              editingGarment: editingGarment,
              initialPreviewImageBytes: previewBytes,
            ),
          );
        }
      case matchingCreate:
        {
          final Object? a = settings.arguments;
          final MatchingCreateRouteArgs? m = a is MatchingCreateRouteArgs
              ? a
              : null;
          return _noAnimRoute<void>(
            settings: settings,
            builder: (_) => MatchingCreatePage(routeArgs: m),
          );
        }
      case outfitGenerateInput:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const OutfitGenerateInputPage(),
        );
      case familyManage:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const FamilyManagePage(),
        );
      case outfitLibrary:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const OutfitLibraryPage(),
        );
      case outfitHistory:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const OutfitHistoryPage(),
        );
      case outfitDetail:
        {
          final Object? a = settings.arguments;
          final OutfitDetailRouteArgs? args = a is OutfitDetailRouteArgs
              ? a
              : null;
          return _noAnimRoute<void>(
            settings: settings,
            builder: (_) => OutfitDetailPage(routeArgs: args),
          );
        }
      case outfitEdit:
        {
          final Object? a = settings.arguments;
          final OutfitEditRouteArgs? args = a is OutfitEditRouteArgs ? a : null;
          return _noAnimRoute<void>(
            settings: settings,
            builder: (_) => OutfitEditPage(routeArgs: args),
          );
        }
      case wardrobeLibrary:
        {
          final Object? libArgs = settings.arguments;
          if (libArgs is WardrobeLibraryRouteArgs) {
            return _noAnimRoute<List<Garment>?>(
              settings: settings,
              builder: (_) => WardrobeLibraryPage(
                initialCategory: libArgs.initialCategory,
                pickerMode: libArgs.pickerMode,
                memberLabel: libArgs.memberLabel,
                initialSelectedIds: libArgs.initialSelectedIds,
              ),
            );
          }
          final String? category = libArgs is String && libArgs.isNotEmpty
              ? libArgs
              : null;
          return _noAnimRoute<void>(
            settings: settings,
            builder: (_) => WardrobeLibraryPage(initialCategory: category),
          );
        }
      case clothesDetail:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const ClothesDetailPage(),
        );
      case familyMemberPreview:
        {
          final Object? a = settings.arguments;
          final FamilyMemberRouteArgs args = a is FamilyMemberRouteArgs
              ? a
              : const FamilyMemberRouteArgs(displayName: '成员');
          return _noAnimRoute<void>(
            settings: settings,
            builder: (_) => FamilyMemberPreviewPage(args: args),
          );
        }
      case familyDetail:
        {
          final Object? a = settings.arguments;
          final FamilyMemberRouteArgs? args = a is FamilyMemberRouteArgs
              ? a
              : null;
          return _noAnimRoute<void>(
            settings: settings,
            builder: (_) => FamilyDetailPage(args: args),
          );
        }
      case tryOn:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) {
            final Object? a = settings.arguments;
            final TryOnRouteArgs? args = a is TryOnRouteArgs ? a : null;
            return TryOnPage(routeArgs: args);
          },
        );
      case garmentTaxonomy:
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => const GarmentTaxonomyEditorPage(),
        );
      case familyOnboarding:
        return _noAnimRoute<void>(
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
        return _noAnimRoute<void>(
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
        return _noAnimRoute<void>(
          settings: settings,
          builder: (_) => SupabaseCredentials.isConfigured
              ? const FitGenieAuthGate()
              : const WardrobeHomePage(),
        );
    }
  }
}

/// 与 [AppRoutes.addClothes] 搭配使用；编辑时优先用 [editingGarment] 快照（与 [AppRoutes.addClothesEditArgs] 一致）。
class AddClothesRouteArgs {
  const AddClothesRouteArgs({
    required this.editingGarment,
    this.previewImageBytes,
  });

  final Garment editingGarment;
  final Uint8List? previewImageBytes;
}

/// 进入 [ClothesDetailPage]：从衣帽库点击时带上 [listSnapshot]（当前列表行数据），详情先展示再后台 `getById` 补全。
class ClothesDetailRouteArgs {
  const ClothesDetailRouteArgs({required this.id, this.listSnapshot});

  final String id;

  /// 来自列表接口的轻量行；与全量详情可能略有差异，随后台刷新覆盖。
  final Garment? listSnapshot;
}
