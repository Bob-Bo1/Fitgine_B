import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/cache/user_managed_cache.dart';
import '../../core/family/family_manage_cache.dart';
import '../../core/family/post_login_prefs.dart';
import '../../core/router/app_routes.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/app_family_member.dart';
import '../../data/repositories/family_repository.dart';
import '../../data/repositories/garment_repository.dart';
import '../../shared/mock/mock_data.dart';
import '../../shared/widgets/fitgenie_ui.dart';

/// 从家庭管理进入「成员信息」预览/编辑时传递。
class FamilyMemberRouteArgs {
  const FamilyMemberRouteArgs({
    this.userId,
    required this.displayName,
    this.role = 'member',
    this.isCurrentUser = false,
  });

  final String? userId;
  final String displayName;
  /// 与 [AppFamilyMember.role] 一致：`admin` | `member`
  final String role;
  final bool isCurrentUser;
}

String _routeRoleLabel(String role) {
  if (role == 'admin') {
    return '管理员';
  }
  return '成员';
}

String _routePermissionSummary(String role) {
  if (role == 'admin') {
    return '可管理家庭与成员资料、共同维护衣物';
  }
  return '家庭成员，可共同维护衣物与资料';
}

String _previewAvatarGlyph(String displayName) {
  final String t = displayName.trim();
  if (t.isEmpty) {
    return '👤';
  }
  return String.fromCharCode(t.runes.first);
}

/// 与当前登录用户为同一人时，可展示本机 [PostLoginPrefs] 的完善资料。
bool _familyRouteArgsIsSelf(FamilyMemberRouteArgs args) {
  if (args.isCurrentUser) {
    return true;
  }
  if (args.userId == 'local') {
    return true;
  }
  if (SupabaseCredentials.isConfigured) {
    final String? id = Supabase.instance.client.auth.currentUser?.id;
    if (id != null && args.userId == id) {
      return true;
    }
  }
  return false;
}

/// 家庭管理：点击成员后**先**进入只读预览，数据与「完善成员信息」本机保存一致；右上角「编辑」再进入 [FamilyDetailPage]。
class FamilyMemberPreviewPage extends StatefulWidget {
  const FamilyMemberPreviewPage({super.key, required this.args});

  final FamilyMemberRouteArgs args;

  @override
  State<FamilyMemberPreviewPage> createState() =>
      _FamilyMemberPreviewPageState();
}

class _FamilyMemberPreviewPageState extends State<FamilyMemberPreviewPage> {
  bool _loading = true;
  bool _isSelf = false;
  String _name = '';
  String _height = '未填写';
  String _weight = '未填写';
  String? _localEditPermission;
  String? _avatarFilePath;
  String _avatarEmoji = '👤';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final FamilyMemberRouteArgs a = widget.args;
    _isSelf = _familyRouteArgsIsSelf(a);
    if (_isSelf) {
      final String? n = await PostLoginPrefs.getMyDisplayName();
      final String? h = await PostLoginPrefs.getMyHeightCm();
      final String? w = await PostLoginPrefs.getMyWeightKg();
      final String? perm = await PostLoginPrefs.getMyEditPermission();
      final String? emo = await PostLoginPrefs.getAvatarEmoji();
      final String? img = await PostLoginPrefs.getAvatarImagePath();
      String? path;
      if (img != null && img.isNotEmpty && File(img).existsSync()) {
        path = img;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        final String an = a.displayName.trim();
        _name = (n != null && n.trim().isNotEmpty) ? n.trim() : (an.isNotEmpty ? an : '未命名');
        _height = (h != null && h.trim().isNotEmpty) ? h.trim() : '未填写';
        _weight = (w != null && w.trim().isNotEmpty) ? w.trim() : '未填写';
        _localEditPermission = perm;
        _avatarFilePath = path;
        _avatarEmoji = (emo != null && emo.isNotEmpty) ? emo : '👤';
        _loading = false;
      });
    } else {
      if (!mounted) {
        return;
      }
      setState(() {
        _name = a.displayName.trim().isNotEmpty ? a.displayName.trim() : '未命名';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final FamilyMemberRouteArgs a = widget.args;
    if (_loading) {
      return const FitGeniePageScaffold(
        title: '成员信息',
        showBack: true,
        body: Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppTheme.brand,
            ),
          ),
        ),
      );
    }
    return FitGeniePageScaffold(
      title: '成员信息',
      showBack: true,
      rightText: '编辑',
      onRightTap: () {
        Navigator.of(context).pushNamed(
          AppRoutes.familyDetail,
          arguments: a,
        );
      },
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: <Widget>[
                  if (_isSelf && _avatarFilePath != null)
                    ClipOval(
                      child: Image.file(
                        File(_avatarFilePath!),
                        width: 100,
                        height: 100,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => CircleAvatar(
                          radius: 50,
                          backgroundColor: AppTheme.brandLight,
                          child: Text(
                            _avatarEmoji,
                            style: const TextStyle(fontSize: 48),
                          ),
                        ),
                      ),
                    )
                  else
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: AppTheme.brandLight,
                      child: Text(
                        _isSelf ? _avatarEmoji : _previewAvatarGlyph(_name),
                        style: const TextStyle(fontSize: 40),
                      ),
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    '头像',
                    style: TextStyle(fontSize: 13, color: AppTheme.gray7),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SurfaceCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _PreviewReadRow(label: '姓名', value: _name),
                  const SizedBox(height: 20),
                  const Text(
                    '身材信息',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: _PreviewMini(
                          label: '身高(cm)',
                          value: _isSelf ? _height : '未填写',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _PreviewMini(
                          label: '体重(kg)',
                          value: _isSelf ? _weight : '未填写',
                        ),
                      ),
                    ],
                  ),
                  if (_isSelf) ...<Widget>[
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        '（身高/体重在完善成员信息时选填，未填则显示「未填写」）',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.gray6,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SurfaceCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    '家庭中的角色',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _routeRoleLabel(a.role),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.brand,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _routePermissionSummary(a.role),
                    style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    '资料编辑与查看',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _isSelf
                        ? (_localEditPermission?.trim().isNotEmpty == true
                            ? _localEditPermission!.trim()
                            : '未在完善资料中选择')
                        : '该成员在云端未与当前设备同步更多资料。体型、风格等将随后续家庭资料同步上线。',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.gray7,
                      height: 1.4,
                    ),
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

class _PreviewReadRow extends StatelessWidget {
  const _PreviewReadRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: const TextStyle(fontSize: 15, color: AppTheme.gray7),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: AppTheme.gray10,
            ),
          ),
        ),
      ],
    );
  }
}

class _PreviewMini extends StatelessWidget {
  const _PreviewMini({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppTheme.gray10,
          ),
        ),
      ],
    );
  }
}

class FamilyManagePage extends StatefulWidget {
  const FamilyManagePage({super.key});

  @override
  State<FamilyManagePage> createState() => _FamilyManagePageState();
}

class _FamilyManagePageState extends State<FamilyManagePage> {
  final GarmentRepository _garmentRepository = GarmentRepository();
  final FamilyRepository _familyRepository = FamilyRepository();

  /// 仅「N 人 · 共 M 件衣物」，不含姓名/邮箱/家庭码。
  String? _summaryStatsLine;
  String? _roleLine;
  bool _headerLoading = true;
  bool _useCloudHousehold = false;
  List<AppFamilyMember> _members = <AppFamilyMember>[];
  String? _memberListError;
  String _familyCardName = '我的家庭';
  String? _familyCardImagePath;
  /// 云 [household.avatar_path] 的 Storage 路径（与签名 URL 分离，供持久化）。
  String? _householdAvatarStoragePath;
  /// 云 [household.avatar_path] 的签名图（有则优先生效）；内存会话用，不单独依赖磁盘长存。
  String? _householdAvatarSignedUrl;
  bool _isHouseholdAdmin = false;
  final ImagePicker _familyCardImagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    await _loadFamilyCardPrefs();
    if (!mounted) {
      return;
    }
    if (SupabaseCredentials.isConfigured) {
      final String? uid = Supabase.instance.client.auth.currentUser?.id;
      FamilyManageSnapshot? snap = FamilyManageCache.get(uid);
      if (snap == null && uid != null) {
        snap = await FamilyManageCache.loadPersisted(uid);
        if (snap != null) {
          FamilyManageCache.primeMemory(uid, snap);
        }
      }
      if (snap != null) {
        final FamilyManageSnapshot s = snap;
        if (mounted) {
          setState(() {
            _summaryStatsLine = s.summaryStatsLine;
            _roleLine = s.roleLine;
            _useCloudHousehold = s.useCloudHousehold;
            _members = List<AppFamilyMember>.from(s.members);
            _isHouseholdAdmin = s.isHouseholdAdmin;
            _householdAvatarStoragePath = s.householdAvatarStoragePath;
            _householdAvatarSignedUrl = s.householdAvatarSignedUrl;
            _memberListError = s.memberListError;
            _headerLoading = false;
            if (s.familyCardName.trim().isNotEmpty) {
              _familyCardName = s.familyCardName;
            }
          });
        }
        final String? avPath = s.householdAvatarStoragePath?.trim();
        if (avPath != null &&
            avPath.isNotEmpty &&
            (s.householdAvatarSignedUrl == null ||
                s.householdAvatarSignedUrl!.isEmpty)) {
          unawaited(_signHouseholdAvatarFromPath(avPath));
        }
        unawaited(_loadData());
        return;
      }
    }
    await _loadData();
  }

  Future<void> _loadFamilyCardPrefs() async {
    final String? n = await PostLoginPrefs.getFamilyCardName();
    final String? img = await PostLoginPrefs.getFamilyCardImagePath();
    if (!mounted) {
      return;
    }
    String? validPath;
    if (img != null && img.isNotEmpty && File(img).existsSync()) {
      validPath = img;
    }
    setState(() {
      if (n != null && n.trim().isNotEmpty) {
        _familyCardName = n.trim();
      } else {
        _familyCardName = '我的家庭';
      }
      _familyCardImagePath = validPath;
      _householdAvatarSignedUrl = null;
    });
  }

  Future<void> _signHouseholdAvatarFromPath(String storagePath) async {
    if (!SupabaseCredentials.isConfigured) {
      return;
    }
    try {
      final String? u =
          await _familyRepository.createSignedUrlHouseholdMedia(storagePath);
      if (u == null || u.isEmpty || !mounted) {
        return;
      }
      setState(() => _householdAvatarSignedUrl = u);
    } catch (_) {
      // 离线或签名失败时保持占位
    }
  }

  Future<void> _pickFamilyCardImage() async {
    try {
      final XFile? x = await _familyCardImagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 90,
      );
      if (x == null) {
        return;
      }
      final Directory support = await getApplicationSupportDirectory();
      final String name = p.basename(x.path);
      final String ext = p.extension(name).isEmpty ? '.jpg' : p.extension(name);
      final String destPath = p.join(
        support.path,
        'family_card${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await File(x.path).copy(destPath);
      await PostLoginPrefs.setFamilyCardImagePath(destPath);
      if (SupabaseCredentials.isConfigured && _useCloudHousehold) {
        if (!_isHouseholdAdmin) {
          if (mounted) {
            showFitGenieToast(context, '仅家庭管理员可更换家庭头像');
          }
          return;
        }
        final HouseholdContext? hctx =
            await _familyRepository.getMyHouseholdContext();
        if (hctx == null) {
          if (mounted) {
            setState(() => _familyCardImagePath = destPath);
          }
          return;
        }
        final String? storagePath = await _familyRepository.uploadHouseholdAvatarFile(
          householdId: hctx.householdId,
          localFilePath: destPath,
        );
        if (storagePath == null) {
          if (mounted) {
            showFitGenieToast(context, '上传家庭头像失败');
          }
          return;
        }
        try {
          await _familyRepository.updateHouseholdBranding(
            displayName: _familyCardName,
            avatarStoragePath: storagePath,
            setAvatar: true,
          );
        } catch (e) {
          if (mounted) {
            showFitGenieToast(
              context,
              FamilyRepository.mapRpcError(e),
            );
          }
          return;
        }
        final String? signed =
            await _familyRepository.createSignedUrlHouseholdMedia(storagePath);
        if (mounted) {
          setState(() {
            _familyCardImagePath = destPath;
            _householdAvatarStoragePath = storagePath;
            _householdAvatarSignedUrl = signed;
          });
        }
        return;
      }
      if (!mounted) {
        return;
      }
      setState(() => _familyCardImagePath = destPath);
    } catch (e) {
      if (mounted) {
        showFitGenieToast(context, '选择图片失败：$e');
      }
    }
  }

  Future<void> _showEditFamilyNameDialog() async {
    final String? result = await showDialog<String>(
      context: context,
      builder: (BuildContext ctx) {
        return _EditFamilyCardNameDialog(initialName: _familyCardName);
      },
    );
    if (!mounted || result == null) {
      return;
    }
    final String next = result.trim();
    if (next.isEmpty) {
      showFitGenieToast(context, '家庭名称不能为空');
      return;
    }
    await PostLoginPrefs.setFamilyCardName(next);
    if (SupabaseCredentials.isConfigured && _isHouseholdAdmin) {
      try {
        await _familyRepository.updateHouseholdBranding(
          displayName: next,
          setAvatar: false,
        );
      } catch (e) {
        if (mounted) {
          showFitGenieToast(
            context,
            FamilyRepository.mapRpcError(e),
          );
        }
        return;
      }
    }
    if (mounted) {
      setState(() => _familyCardName = next);
    }
  }

  Future<void> _loadData() async {
    final String? role = await PostLoginPrefs.getFamilyRole();
    if (!SupabaseCredentials.isConfigured) {
      final String? localName = await PostLoginPrefs.getMyDisplayName();
      final int myCount = await _garmentRepository.countForCurrentUser();
      if (mounted) {
        setState(() {
          _useCloudHousehold = false;
          _summaryStatsLine = '1 人 · 共 $myCount 件衣物';
          _roleLine = _roleLabel(role);
          _headerLoading = false;
          _memberListError = null;
          _members = <AppFamilyMember>[
            AppFamilyMember(
              userId: 'local',
              displayName: (localName != null && localName.isNotEmpty)
                  ? localName
                  : '我',
              role: role == PostLoginPrefs.roleAdmin ? 'admin' : 'member',
              isCurrentUser: true,
            ),
          ];
        });
      }
      return;
    }
    try {
      await Future.wait<void>(<Future<void>>[
        _familyRepository.trySyncFromLocalPrefs(),
        _familyRepository.syncLocalHouseholdBrandingFromPrefs(),
      ]);
      if (!mounted) {
        return;
      }
      final List<AppFamilyMember> list =
          await _familyRepository.listMembersForDisplayWithFallback();
      if (!mounted) {
        return;
      }
      final Future<HouseholdStats> statsFuture =
          _familyRepository.getHouseholdStats(members: list);
      final Future<HouseholdContext?> ctxFuture =
          _familyRepository.getMyHouseholdContext();
      final List<Future<Object?>> batch = <Future<Object?>>[
        statsFuture,
        ctxFuture,
      ];
      if (list.isEmpty) {
        batch.add(_garmentRepository.countForCurrentUser());
      }
      final List<Object?> parallel = await Future.wait<Object?>(batch);
      if (!mounted) {
        return;
      }
      final HouseholdStats stats = parallel[0]! as HouseholdStats;
      final HouseholdContext? ctx = parallel[1] as HouseholdContext?;
      final int myGarmentCount = list.isEmpty
          ? (parallel[2]! as int)
          : 0;
      String? roleLine;
      if (ctx != null) {
        roleLine = ctx.myRole == 'admin'
            ? '管理员'
            : (ctx.myRole == 'member' ? '成员' : _roleLabel(role));
      } else {
        roleLine = _roleLabel(role);
      }
      String? houseSigned;
      String? avatarStorage;
      bool admin = false;
      String? cloudHouseName;
      if (ctx != null) {
        admin = ctx.myRole == 'admin';
        if (ctx.avatarPath != null && ctx.avatarPath!.trim().isNotEmpty) {
          avatarStorage = ctx.avatarPath!.trim();
          houseSigned = await _familyRepository.createSignedUrlHouseholdMedia(
            avatarStorage,
          );
        }
        if (ctx.displayName != null && ctx.displayName!.trim().isNotEmpty) {
          cloudHouseName = ctx.displayName!.trim();
        }
      }
      if (!mounted) {
        return;
      }
      final String summaryStats;
      if (list.isNotEmpty) {
        summaryStats =
            '${stats.memberCount} 人 · 共 ${stats.garmentCount} 件衣物';
      } else {
        summaryStats = '1 人 · 共 $myGarmentCount 件衣物';
      }
      final String nextCardName =
          (cloudHouseName != null && cloudHouseName.trim().isNotEmpty)
              ? cloudHouseName.trim()
              : _familyCardName;
      final String? cacheUid = Supabase.instance.client.auth.currentUser?.id;
      final FamilyManageSnapshot next = FamilyManageSnapshot(
        summaryStatsLine: summaryStats,
        roleLine: roleLine,
        useCloudHousehold: true,
        members: list,
        isHouseholdAdmin: admin,
        householdAvatarStoragePath: avatarStorage,
        householdAvatarSignedUrl: houseSigned,
        familyCardName: nextCardName,
        memberListError: null,
      );
      final FamilyManageSnapshot prev = FamilyManageSnapshot(
        summaryStatsLine: _summaryStatsLine,
        roleLine: _roleLine,
        useCloudHousehold: _useCloudHousehold,
        members: _members,
        isHouseholdAdmin: _isHouseholdAdmin,
        householdAvatarStoragePath: _householdAvatarStoragePath,
        householdAvatarSignedUrl: _householdAvatarSignedUrl,
        familyCardName: _familyCardName,
        memberListError: _memberListError,
      );
      final bool dataSame = FamilyManageCache.dataEqualsIgnoringAvatar(
        prev,
        next,
      );
      if (dataSame) {
        if (cacheUid != null) {
          FamilyManageCache.put(cacheUid, next);
        }
        if (mounted) {
          setState(() {
            _headerLoading = false;
            _householdAvatarStoragePath = avatarStorage;
            _householdAvatarSignedUrl = houseSigned;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _useCloudHousehold = true;
          _summaryStatsLine = summaryStats;
          _roleLine = roleLine;
          _headerLoading = false;
          _memberListError = null;
          _members = list;
          _isHouseholdAdmin = admin;
          _householdAvatarStoragePath = avatarStorage;
          _householdAvatarSignedUrl = houseSigned;
          if (cloudHouseName != null) {
            _familyCardName = cloudHouseName;
          }
        });
      }
      if (cacheUid != null) {
        FamilyManageCache.put(
          cacheUid,
          FamilyManageSnapshot(
            summaryStatsLine: summaryStats,
            roleLine: roleLine,
            useCloudHousehold: true,
            members: list,
            isHouseholdAdmin: admin,
            householdAvatarStoragePath: avatarStorage,
            householdAvatarSignedUrl: houseSigned,
            familyCardName: _familyCardName,
            memberListError: null,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _useCloudHousehold = true;
          _summaryStatsLine = '家庭统计暂不可用';
          _roleLine = _roleLabel(role);
          _headerLoading = false;
          _memberListError = e.toString();
          _members = <AppFamilyMember>[];
          _isHouseholdAdmin = false;
          _householdAvatarStoragePath = null;
          _householdAvatarSignedUrl = null;
        });
      }
    }
  }

  String? _roleLabel(String? role) {
    if (role == PostLoginPrefs.roleAdmin) {
      return '管理员';
    }
    if (role == PostLoginPrefs.roleMember) {
      return '成员';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FitGeniePageScaffold(
      title: '家庭管理',
      showBack: true,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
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
          ],
        ),
      ),
    );
  }

  Widget _buildFamilyHeader(BuildContext context) {
    final String summary = _headerLoading
        ? '加载中…'
        : (_summaryStatsLine ?? '连接云端后可显示家庭人数与衣物数。');
    final String? roleLine = _roleLine;
    return SurfaceCard(
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Material(
            color: AppTheme.brandLight,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _pickFamilyCardImage,
              child: SizedBox(
                width: 64,
                height: 64,
                child: _householdAvatarSignedUrl != null &&
                        _householdAvatarSignedUrl!.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: _householdAvatarSignedUrl!,
                        cacheKey:
                            (_householdAvatarStoragePath != null &&
                                    _householdAvatarStoragePath!.trim().isNotEmpty)
                                ? 'household-media:'
                                    '${_householdAvatarStoragePath!.trim()}'
                                : null,
                        fit: BoxFit.cover,
                        cacheManager: FitgenieImageCache.manager,
                        placeholder: (BuildContext c, String url) {
                          return const Center(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          );
                        },
                        errorWidget: (
                          BuildContext c,
                          String url,
                          Object e,
                        ) {
                          return const Center(
                            child: Text('🏠', style: TextStyle(fontSize: 32)),
                          );
                        },
                      )
                    : _familyCardImagePath != null
                        ? Image.file(
                            File(_familyCardImagePath!),
                            fit: BoxFit.cover,
                            errorBuilder: (
                              BuildContext context,
                              Object error,
                              StackTrace? stackTrace,
                            ) {
                              return const Center(
                                child: Text('🏠', style: TextStyle(fontSize: 32)),
                              );
                            },
                          )
                        : const Center(
                            child: Text('🏠', style: TextStyle(fontSize: 32)),
                          ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _familyCardName,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (roleLine != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.brandLight,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      roleLine,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.brand,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  summary,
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
            onTap: _showEditFamilyNameDialog,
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

  static const Color _kMemberRoleBg = Color(0xFFE8F8F2);

  String _displayNameForMember(AppFamilyMember m) {
    final String? d = m.displayName?.trim();
    if (d != null && d.isNotEmpty) {
      return d;
    }
    if (m.isCurrentUser) {
      return '我';
    }
    return '成员';
  }

  String _avatarGlyph(AppFamilyMember m) {
    final String? d = m.displayName?.trim();
    if (d == null || d.isEmpty) {
      return '👤';
    }
    final List<int> runes = d.runes.toList();
    if (runes.isEmpty) {
      return '👤';
    }
    return String.fromCharCode(runes.first);
  }

  (Color fg, Color bg) _roleColorsFor(AppFamilyMember m) {
    if (m.isAdmin) {
      return (AppTheme.brand, AppTheme.brandLight);
    }
    return (AppTheme.success, _kMemberRoleBg);
  }

  String _uiRoleLabel(AppFamilyMember m) => m.isAdmin ? '管理员' : '成员';

  String _permissionLineFor(AppFamilyMember m) {
    if (m.isAdmin) {
      return '可管理家庭与成员资料、共同维护衣物';
    }
    return '家庭成员，可共同维护衣物与资料';
  }

  Widget _buildMemberList(BuildContext context) {
    final List<Widget> children = <Widget>[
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
    ];
    if (SupabaseCredentials.isConfigured && _headerLoading) {
      children.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppTheme.brand,
              ),
            ),
          ),
        ),
      );
    } else if (_memberListError != null) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '成员列表加载失败：$_memberListError',
            style: const TextStyle(fontSize: 13, color: AppTheme.error),
          ),
        ),
      );
    } else if (_useCloudHousehold && _members.isEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '你在云端尚未加入任何家庭。请完成家庭引导或让管理员使用相同家庭码加入。',
            style: TextStyle(fontSize: 14, color: AppTheme.gray7, height: 1.3),
          ),
        ),
      );
    } else {
      for (final AppFamilyMember m in _members) {
        final (Color fg, Color bg) = _roleColorsFor(m);
        final String name = _displayNameForMember(m);
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                Navigator.of(context).pushNamed(
                  AppRoutes.familyMemberPreview,
                  arguments: FamilyMemberRouteArgs(
                    userId: m.userId,
                    displayName: name,
                    role: m.role,
                    isCurrentUser: m.isCurrentUser,
                  ),
                );
              },
              child: SurfaceCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: bg,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _avatarGlyph(m),
                        style: const TextStyle(fontSize: 22),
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
                                name,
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
                                  color: bg,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  _uiRoleLabel(m),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _permissionLineFor(m),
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
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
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
}

/// 由子 [State] 持有 [TextEditingController]，避免在 [showDialog] 返回当帧就 dispose 触发表层断言。
class _EditFamilyCardNameDialog extends StatefulWidget {
  const _EditFamilyCardNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditFamilyCardNameDialog> createState() =>
      _EditFamilyCardNameDialogState();
}

class _EditFamilyCardNameDialogState extends State<_EditFamilyCardNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('编辑家庭名称'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 32,
        decoration: const InputDecoration(
          hintText: '请输入家庭名称',
        ),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => Navigator.of(context).pop(_controller.text),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class FamilyDetailPage extends StatefulWidget {
  const FamilyDetailPage({super.key, this.args});

  /// 从 [FamilyMemberPreviewPage] 进入时非空，用于预填；从「+ / 添加新成员」进入时为 null。
  final FamilyMemberRouteArgs? args;

  @override
  State<FamilyDetailPage> createState() => _FamilyDetailPageState();
}

class _FamilyDetailPageState extends State<FamilyDetailPage> {
  late final TextEditingController _nameController;
  late final TextEditingController _heightController;
  late final TextEditingController _weightController;
  final Set<String> _styles = <String>{'休闲', '通勤'};
  late String _permission;
  String _avatarEmoji = '👤';
  String? _avatarFilePath;

  /// 与 [FamilyMemberPreviewPage] 一致：本人才绑定 [PostLoginPrefs]。
  bool get _isViewingSelf =>
      widget.args != null && _familyRouteArgsIsSelf(widget.args!);

  @override
  void initState() {
    super.initState();
    final FamilyMemberRouteArgs? a = widget.args;
    _nameController = TextEditingController(
      text: (a != null && a.displayName.trim().isNotEmpty)
          ? a.displayName.trim()
          : '',
    );
    _heightController = TextEditingController();
    _weightController = TextEditingController();
    if (a != null) {
      _permission = a.role == 'admin' ? '可编辑所有衣物' : '仅编辑自己衣物';
    } else {
      _permission = '可编辑所有衣物';
    }
    if (_isViewingSelf) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadPrefsForSelf());
    }
  }

  Future<void> _loadPrefsForSelf() async {
    if (!_isViewingSelf) {
      return;
    }
    final String? n = await PostLoginPrefs.getMyDisplayName();
    final String? h = await PostLoginPrefs.getMyHeightCm();
    final String? w = await PostLoginPrefs.getMyWeightKg();
    final String? emo = await PostLoginPrefs.getAvatarEmoji();
    final String? img = await PostLoginPrefs.getAvatarImagePath();

    String? validImagePath;
    if (img != null && img.isNotEmpty && File(img).existsSync()) {
      validImagePath = img;
    }
    String nextEmoji = (emo == null || emo.isEmpty) ? '👤' : emo.trim();
    if (nextEmoji.isEmpty) {
      nextEmoji = '👤';
    }

    if (!mounted) {
      return;
    }
    if (n != null && n.trim().isNotEmpty) {
      _nameController.text = n.trim();
    }
    if (h != null && h.trim().isNotEmpty) {
      _heightController.text = h.trim();
    }
    if (w != null && w.trim().isNotEmpty) {
      _weightController.text = w.trim();
    }
    setState(() {
      _avatarEmoji = nextEmoji;
      _avatarFilePath = validImagePath;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _heightController.dispose();
    _weightController.dispose();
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
    if (_isViewingSelf) {
      const double kAvatar = 100;
      return SurfaceCard(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: SizedBox(
                width: kAvatar,
                height: kAvatar,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: <Widget>[
                    if (_avatarFilePath != null)
                      Positioned.fill(
                        child: ClipOval(
                          child: Image.file(
                            File(_avatarFilePath!),
                            fit: BoxFit.cover,
                            errorBuilder: (
                              BuildContext context,
                              Object error,
                              StackTrace? stackTrace,
                            ) {
                              return ColoredBox(
                                color: AppTheme.brandLight,
                                child: Center(
                                  child: Text(
                                    _avatarEmoji,
                                    style: const TextStyle(fontSize: 48),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                    if (_avatarFilePath == null)
                      Positioned.fill(
                        child: CircleAvatar(
                          backgroundColor: AppTheme.brandLight,
                          child: Text(
                            _avatarEmoji,
                            style: const TextStyle(fontSize: 48),
                          ),
                        ),
                      ),
                    const Positioned(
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
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '头像以「完善成员信息」中设置为准，可在该流程中更换',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.gray7),
            ),
          ],
        ),
      );
    }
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
    if (_isViewingSelf) {
      return SurfaceCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TDInput(
              leftLabel: '姓名',
              controller: _nameController,
              hintText: '请输入成员姓名',
              type: TDInputType.normal,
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
            TDInput(
              leftLabel: '身高(cm)',
              controller: _heightController,
              hintText: '选填',
              type: TDInputType.normal,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(
                  RegExp(r'[0-9.]'),
                ),
              ],
              showBottomDivider: false,
              backgroundColor: Colors.white,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            TDInput(
              leftLabel: '体重(kg)',
              controller: _weightController,
              hintText: '选填',
              type: TDInputType.normal,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(
                  RegExp(r'[0-9.]'),
                ),
              ],
              showBottomDivider: false,
              backgroundColor: Colors.white,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Text(
              '体型、肤色、风格偏好等尚未在本地保存，以成员预览为准。',
              style: TextStyle(fontSize: 12, color: AppTheme.gray6),
            ),
          ],
        ),
      );
    }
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
                child: _MiniStatInput(label: '身高(cm)', value: '未填写'),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _MiniStatInput(label: '体重(kg)', value: '未填写'),
              ),
              SizedBox(width: 12),
              Expanded(
                child: _MiniStatInput(label: '体型', value: '未填写'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const _SimpleSelectField(title: '肤色', value: '未填写'),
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

  Future<void> _saveMember() async {
    if (_nameController.text.trim().isEmpty) {
      showFitGenieToast(context, '姓名不能为空');
      return;
    }
    if (_isViewingSelf) {
      final String? perm = await PostLoginPrefs.getMyEditPermission();
      final String? emo = await PostLoginPrefs.getAvatarEmoji();
      final String? path = await PostLoginPrefs.getAvatarImagePath();
      await PostLoginPrefs.setMemberProfileCompleted(
        displayName: _nameController.text.trim(),
        heightCm: _heightController.text.trim().isEmpty
            ? null
            : _heightController.text.trim(),
        weightKg: _weightController.text.trim().isEmpty
            ? null
            : _weightController.text.trim(),
        editPermission: perm?.trim().isNotEmpty == true
            ? perm!.trim()
            : '家庭内可互相编辑成员信息与衣物',
        avatarEmoji: (emo == null || emo.isEmpty) ? '👤' : emo,
        avatarImageFilePath: path,
      );
    }
    if (!mounted) {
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
