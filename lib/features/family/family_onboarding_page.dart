import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/family/post_login_prefs.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/repositories/family_repository.dart';
import '../../shared/widgets/fitgenie_ui.dart';

/// 首次登录：创建家庭（自定 4 位数字）或加入家庭（输入家庭码）。
class FamilyOnboardingPage extends StatefulWidget {
  const FamilyOnboardingPage({
    super.key,
    required this.onCompleted,
  });

  final VoidCallback onCompleted;

  @override
  State<FamilyOnboardingPage> createState() => _FamilyOnboardingPageState();
}

class _FamilyOnboardingPageState extends State<FamilyOnboardingPage> {
  final TextEditingController _codeController = TextEditingController();
  final FamilyRepository _familyRepository = FamilyRepository();
  bool _createMode = true;
  bool _submitting = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  bool get _validLength => _digitsOnly(_codeController.text).length == 4;

  String _digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');

  Future<void> _submit() async {
    final String code = _digitsOnly(_codeController.text);
    if (code.length != 4) {
      showFitGenieToast(context, '请输入 4 位数字家庭码');
      return;
    }
    final String role =
        _createMode ? PostLoginPrefs.roleAdmin : PostLoginPrefs.roleMember;

    if (SupabaseCredentials.isConfigured) {
      setState(() => _submitting = true);
      try {
        String? hid;
        if (_createMode) {
          hid = await _familyRepository.createHouseholdWithCode(code);
        } else {
          hid = await _familyRepository.joinHouseholdWithCode(code);
        }
        if (hid == null || hid.isEmpty) {
          if (mounted) {
            showFitGenieToast(context, '云端创建/加入家庭失败，请稍后重试');
          }
          return;
        }
      } catch (e) {
        // 已在本机其他流程加入过家庭（或重装后云端仍有成员行）：用云端家庭码续写引导
        if (await _familyRepository.isInHousehold()) {
          final ctx = await _familyRepository.getMyHouseholdContext();
          if (ctx != null) {
            await PostLoginPrefs.setFamilyOnboardingCompleted(
              familyCode4: ctx.code,
              role: ctx.myRole == 'admin'
                  ? PostLoginPrefs.roleAdmin
                  : PostLoginPrefs.roleMember,
            );
            if (!mounted) {
              return;
            }
            showFitGenieToast(context, '已识别你的家庭，请完善成员信息', success: true);
            widget.onCompleted();
            return;
          }
        }
        if (mounted) {
          showFitGenieToast(context, FamilyRepository.mapRpcError(e));
        }
        return;
      } finally {
        if (mounted) {
          setState(() => _submitting = false);
        }
      }
    }

    await PostLoginPrefs.setFamilyOnboardingCompleted(
      familyCode4: code,
      role: role,
    );
    if (!mounted) {
      return;
    }
    showFitGenieToast(
      context,
      _createMode ? '家庭已创建，请完善成员信息' : '已加入家庭，请完善成员信息',
      success: true,
    );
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
              const SizedBox(height: 8),
              Text(
                '欢迎来到 FitGenie',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.gray10,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                SupabaseCredentials.isConfigured
                    ? '请先创建或加入家庭，家庭码为 4 位数字，将同步到云端供家庭成员使用。'
                    : '请先创建或加入家庭，家庭码为 4 位数字（未配置云端时仅保存在本机）。',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppTheme.gray7,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    SegmentedButton<bool>(
                      segments: const <ButtonSegment<bool>>[
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('创建家庭'),
                          icon: Icon(Icons.add_home_outlined, size: 18),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('加入家庭'),
                          icon: Icon(Icons.login_rounded, size: 18),
                        ),
                      ],
                      selected: <bool>{_createMode},
                      onSelectionChanged: (Set<bool> next) {
                        setState(() {
                          _createMode = next.first;
                          _codeController.clear();
                        });
                      },
                    ),
                    const SizedBox(height: 20),
                    Text(
                      _createMode
                          ? '设置 4 位数字作为家庭码，创建后你将为家庭管理员。'
                          : '向管理员索取家庭码，输入后即可加入。',
                      style: const TextStyle(fontSize: 13, color: AppTheme.gray7),
                    ),
                    const SizedBox(height: 16),
                    TDInput(
                      leftLabel: '家庭码',
                      controller: _codeController,
                      hintText: '请输入 4 位数字',
                      type: TDInputType.normal,
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      showBottomDivider: false,
                      backgroundColor: Colors.white,
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              TDButton(
                text: _submitting ? '提交中…' : '下一步',
                size: TDButtonSize.large,
                isBlock: true,
                theme: TDButtonTheme.primary,
                disabled: !_validLength || _submitting,
                onTap: _validLength && !_submitting ? _submit : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
