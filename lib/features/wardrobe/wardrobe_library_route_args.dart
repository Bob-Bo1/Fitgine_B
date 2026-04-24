/// [`AppRoutes.wardrobeLibrary`] 的 [RouteSettings.arguments] 扩展形态。
class WardrobeLibraryRouteArgs {
  const WardrobeLibraryRouteArgs({
    required this.initialCategory,
    this.pickerMode = false,
    this.memberLabel,
    this.initialSelectedIds = const <String>{},
  });

  final String initialCategory;
  final bool pickerMode;
  final String? memberLabel;
  final Set<String> initialSelectedIds;
}
