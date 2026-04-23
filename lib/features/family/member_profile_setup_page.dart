import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/family/post_login_prefs.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/app_profile.dart';
import '../../data/repositories/profile_repository.dart';
import '../../shared/widgets/fitgenie_ui.dart';

/// 首次登录后完善本人成员信息（头像/姓名/身高体重/编辑权限）。
class MemberProfileSetupPage extends StatefulWidget {
  const MemberProfileSetupPage({
    super.key,
    required this.onCompleted,
  });

  final VoidCallback onCompleted;

  @override
  State<MemberProfileSetupPage> createState() => _MemberProfileSetupPageState();
}

class _MemberProfileSetupPageState extends State<MemberProfileSetupPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();
  final TextEditingController _weightController = TextEditingController();
  final ProfileRepository _profileRepository = ProfileRepository();
  final ImagePicker _imagePicker = ImagePicker();

  static const List<String> _avatarEmojis = <String>[
    '👤',
    '👨',
    '👩',
    '🧑',
    '👧',
    '👦',
  ];

  String _avatarEmoji = '👤';
  /// 从相册选图后持久化到应用支持目录的本地文件路径；与 emoji 二选一展示。
  String? _customAvatarFilePath;
  /// 云端 [profiles.avatar_path] 的签名预览（无本机图时）。
  String? _remoteAvatarPreviewUrl;
  String _editPermission = _kPermMutual;

  static const String _kPermMutual = '家庭内可互相编辑成员信息与衣物';
  static const String _kPermSelfOnly = '仅自己可修改我的成员资料（他人仅查看）';

  @override
  void initState() {
    super.initState();
    _loadFromPrefs();
  }

  /// 本机 [PostLoginPrefs] 与云端 [profiles] 合并，云端有值时覆盖。
  Future<void> _loadFromPrefs() async {
    final String? name = await PostLoginPrefs.getMyDisplayName();
    final String? h = await PostLoginPrefs.getMyHeightCm();
    final String? w = await PostLoginPrefs.getMyWeightKg();
    final String? perm = await PostLoginPrefs.getMyEditPermission();
    final String? emoji = await PostLoginPrefs.getAvatarEmoji();
    final String? imagePath = await PostLoginPrefs.getAvatarImagePath();

    String? validImagePath;
    if (imagePath != null && imagePath.isNotEmpty && File(imagePath).existsSync()) {
      validImagePath = imagePath;
    }

    String nextPerm = _kPermMutual;
    if (perm == _kPermSelfOnly) {
      nextPerm = _kPermSelfOnly;
    } else if (perm == _kPermMutual) {
      nextPerm = _kPermMutual;
    }

    String nextEmoji = emoji ?? '👤';
    if (nextEmoji.isEmpty) {
      nextEmoji = '👤';
    }

    AppProfile? cloud;
    if (SupabaseCredentials.isConfigured) {
      cloud = await _profileRepository.fetchCurrentProfile();
    }
    String? remoteUrl;
    if (validImagePath == null &&
        cloud != null &&
        cloud.avatarPath != null &&
        cloud.avatarPath!.isNotEmpty) {
      remoteUrl = await _profileRepository.createSignedUrlProfileAvatar(cloud.avatarPath!);
    }

    if (!mounted) {
      return;
    }

    setState(() {
      if (name != null) {
        _nameController.text = name;
      }
      if (h != null) {
        _heightController.text = h;
      }
      if (w != null) {
        _weightController.text = w;
      }
      _editPermission = nextPerm;
      _avatarEmoji = nextEmoji;
      _customAvatarFilePath = validImagePath;
      _remoteAvatarPreviewUrl = remoteUrl;
      if (cloud != null) {
        if (cloud.displayName != null && cloud.displayName!.trim().isNotEmpty) {
          _nameController.text = cloud.displayName!.trim();
        }
        if (cloud.heightCm != null && cloud.heightCm!.trim().isNotEmpty) {
          _heightController.text = cloud.heightCm!.trim();
        }
        if (cloud.weightKg != null && cloud.weightKg!.trim().isNotEmpty) {
          _weightController.text = cloud.weightKg!.trim();
        }
        if (cloud.editPermission == _kPermSelfOnly) {
          _editPermission = _kPermSelfOnly;
        } else if (cloud.editPermission == _kPermMutual) {
          _editPermission = _kPermMutual;
        }
        if (cloud.avatarEmoji != null && cloud.avatarEmoji!.isNotEmpty) {
          _avatarEmoji = cloud.avatarEmoji!.trim();
        }
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  bool get _useCustomAvatar =>
      _customAvatarFilePath != null &&
      _customAvatarFilePath!.isNotEmpty &&
      File(_customAvatarFilePath!).existsSync();

  bool _validateOptionalNumber(String raw, double min, double max, String label) {
    final String t = raw.trim();
    if (t.isEmpty) {
      return true;
    }
    final double? v = double.tryParse(t);
    if (v == null || v < min || v > max) {
      showFitGenieToast(context, '$label 请输入合理数值');
      return false;
    }
    return true;
  }

  Future<void> _pickAvatarFromGallery() async {
    try {
      final XFile? x = await _imagePicker.pickImage(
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
        'member_avatar${DateTime.now().millisecondsSinceEpoch}$ext',
      );
      await File(x.path).copy(destPath);
      if (!mounted) {
        return;
      }
      setState(() {
        _customAvatarFilePath = destPath;
        _remoteAvatarPreviewUrl = null;
      });
    } catch (e) {
      if (mounted) {
        showFitGenieToast(context, '选择图片失败：$e');
      }
    }
  }

  Future<void> _save() async {
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      showFitGenieToast(context, '请输入姓名');
      return;
    }
    if (!_validateOptionalNumber(_heightController.text, 50, 260, '身高(cm)')) {
      return;
    }
    if (!_validateOptionalNumber(_weightController.text, 15, 300, '体重(kg)')) {
      return;
    }

    await PostLoginPrefs.setMemberProfileCompleted(
      displayName: name,
      heightCm: _heightController.text.trim(),
      weightKg: _weightController.text.trim(),
      editPermission: _editPermission,
      avatarEmoji: _avatarEmoji,
      avatarImageFilePath: _useCustomAvatar ? _customAvatarFilePath : null,
    );

    if (SupabaseCredentials.isConfigured) {
      try {
        await _profileRepository.upsertMemberProfile(
          displayName: name,
          heightCm: _heightController.text,
          weightKg: _weightController.text,
          editPermission: _editPermission,
          avatarEmoji: _avatarEmoji,
          avatarLocalFilePath: _useCustomAvatar ? _customAvatarFilePath : null,
          clearCustomAvatar: !_useCustomAvatar,
        );
      } catch (e) {
        if (mounted) {
          showFitGenieToast(context, '已保存到本机，同步资料失败：$e');
        }
      }
    }

    if (!mounted) {
      return;
    }
    showFitGenieToast(context, '资料已保存', success: true);
    widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '完善成员信息',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.gray10,
                    ),
              ),
              const SizedBox(height: 8),
              const Text(
                '姓名将出现在添加衣物时的「归属人」等选项中。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppTheme.gray7, height: 1.4),
              ),
              const SizedBox(height: 24),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: <Widget>[
                    _buildAvatarPreview(),
                    const SizedBox(height: 8),
                    const Text(
                      '选择头像',
                      style: TextStyle(fontSize: 13, color: AppTheme.gray7),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: <Widget>[
                        _GalleryAvatarTile(
                          selected: _useCustomAvatar,
                          onTap: _pickAvatarFromGallery,
                        ),
                        ..._avatarEmojis.map((String e) {
                          final bool sel =
                              !_useCustomAvatar && e == _avatarEmoji;
                          return InkWell(
                            onTap: () => setState(() {
                              _customAvatarFilePath = null;
                              _remoteAvatarPreviewUrl = null;
                              _avatarEmoji = e;
                            }),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: sel ? AppTheme.brandLight : AppTheme.gray1,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: sel ? AppTheme.brand : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(e, style: const TextStyle(fontSize: 26)),
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildNameField(),
                    const SizedBox(height: 20),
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
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      '编辑权限',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.gray10,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _PermTile(
                      title: _kPermMutual,
                      subtitle: '适合家庭成员共同维护衣橱与资料',
                      selected: _editPermission == _kPermMutual,
                      onTap: () => setState(() => _editPermission = _kPermMutual),
                    ),
                    const SizedBox(height: 8),
                    _PermTile(
                      title: _kPermSelfOnly,
                      subtitle: '他人仍可查看，但只有你本人可改资料',
                      selected: _editPermission == _kPermSelfOnly,
                      onTap: () => setState(() => _editPermission = _kPermSelfOnly),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              ListenableBuilder(
                listenable: _nameController,
                builder: (BuildContext context, Widget? child) {
                  final bool nameOk = _nameController.text.trim().isNotEmpty;
                  return TDButton(
                    text: '完成并进入衣橱',
                    size: TDButtonSize.large,
                    isBlock: true,
                    theme: TDButtonTheme.primary,
                    disabled: !nameOk,
                    onTap: nameOk ? _save : null,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarPreview() {
    if (_useCustomAvatar) {
      return ClipOval(
        child: Image.file(
          File(_customAvatarFilePath!),
          width: 80,
          height: 80,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const Text('👤', style: TextStyle(fontSize: 56)),
        ),
      );
    }
    if (_remoteAvatarPreviewUrl != null && _remoteAvatarPreviewUrl!.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          _remoteAvatarPreviewUrl!,
          width: 80,
          height: 80,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Text(
            _avatarEmoji,
            style: const TextStyle(fontSize: 56),
          ),
        ),
      );
    }
    return Text(
      _avatarEmoji,
      style: const TextStyle(fontSize: 56),
    );
  }

  /// 使用标准 [TextField] + 系统输入法。姓名行不在 [onChanged] 里调 [setState]，
  /// 避免整页重建打断中文组字；清除按钮与底栏状态用 [ListenableBuilder] 局部刷新。
  Widget _buildNameField() {
    const OutlineInputBorder nameBorder = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(10)),
      borderSide: BorderSide(color: AppTheme.gray3),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            '姓名',
            style: TextStyle(
              fontSize: 16,
              color: AppTheme.gray10,
            ),
          ),
        ),
        Stack(
          alignment: Alignment.center,
          children: <Widget>[
            TextField(
              controller: _nameController,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              enableSuggestions: true,
              // 不限制码点、不在 onChanged 里 setState，保证中文、日文等组字可完成
              style: const TextStyle(fontSize: 16, color: AppTheme.gray10),
              spellCheckConfiguration: const SpellCheckConfiguration.disabled(),
              decoration: const InputDecoration(
                hintText: '请输入姓名',
                filled: true,
                fillColor: Colors.white,
                contentPadding: EdgeInsets.fromLTRB(16, 14, 44, 14),
                border: nameBorder,
                enabledBorder: nameBorder,
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(10)),
                  borderSide: BorderSide(color: AppTheme.brand, width: 1.2),
                ),
              ),
            ),
            ListenableBuilder(
              listenable: _nameController,
              builder: (BuildContext context, Widget? child) {
                if (_nameController.text.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    onPressed: _nameController.clear,
                    style: IconButton.styleFrom(
                      padding: const EdgeInsets.only(right: 4),
                    ),
                    icon: const Icon(Icons.close_rounded, color: AppTheme.gray7, size: 20),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _GalleryAvatarTile extends StatelessWidget {
  const _GalleryAvatarTile({
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: selected ? AppTheme.brandLight : AppTheme.gray1,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.brand : AppTheme.gray3,
            width: selected ? 2 : 1,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.add_photo_alternate_outlined,
          color: selected ? AppTheme.brand : AppTheme.gray7,
          size: 26,
        ),
      ),
    );
  }
}

class _PermTile extends StatelessWidget {
  const _PermTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppTheme.brandLight : AppTheme.gray1,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.brand : AppTheme.gray3,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: selected ? AppTheme.brand : AppTheme.gray7,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.gray10,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: AppTheme.gray7),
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
