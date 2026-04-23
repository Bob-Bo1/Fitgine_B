import 'package:flutter/material.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../core/wardrobe/default_garment_taxonomy.dart';
import '../../core/wardrobe/garment_constants.dart';
import '../../data/repositories/family_repository.dart';
import '../../data/repositories/garment_taxonomy_repository.dart';
import '../../shared/widgets/fitgenie_ui.dart';

/// 按家庭编辑 [garment_taxonomy.data]：每类「衣物类型」「关键属性」一行一项。
class GarmentTaxonomyEditorPage extends StatefulWidget {
  const GarmentTaxonomyEditorPage({super.key});

  @override
  State<GarmentTaxonomyEditorPage> createState() =>
      _GarmentTaxonomyEditorPageState();
}

class _GarmentTaxonomyEditorPageState extends State<GarmentTaxonomyEditorPage> {
  final GarmentTaxonomyRepository _repo = GarmentTaxonomyRepository();
  final FamilyRepository _familyRepository = FamilyRepository();
  final Map<String, TextEditingController> _typeControllers =
      <String, TextEditingController>{};
  final Map<String, TextEditingController> _keyControllers =
      <String, TextEditingController>{};

  bool _loading = true;
  String? _error;
  String? _householdId;

  @override
  void initState() {
    super.initState();
    for (final String c in kGarmentCategories) {
      _typeControllers[c] = TextEditingController();
      _keyControllers[c] = TextEditingController();
    }
    _load();
  }

  @override
  void dispose() {
    for (final TextEditingController t in _typeControllers.values) {
      t.dispose();
    }
    for (final TextEditingController t in _keyControllers.values) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!SupabaseCredentials.isConfigured) {
        setState(() {
          _error = '未配置 Supabase';
          _loading = false;
        });
        return;
      }
      final ctx = await _familyRepository.getMyHouseholdContext();
      if (ctx == null) {
        setState(() {
          _error = '加入家庭后才可编辑本表';
          _loading = false;
        });
        return;
      }
      _householdId = ctx.householdId;
      final Map<String, dynamic> data =
          await _repo.ensureRowForHousehold(ctx.householdId);
      for (final String c in kGarmentCategories) {
        final List<String> types = taxonomyTypesForCategory(data, c);
        final List<String> keys = taxonomyKeyAttributesForCategory(data, c);
        _typeControllers[c]!.text = types.join('\n');
        _keyControllers[c]!.text = keys.join('\n');
      }
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  List<String> _linesToList(String raw) {
    return raw
        .split('\n')
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
  }

  Future<void> _save() async {
    final String? hid = _householdId;
    if (hid == null) {
      return;
    }
    final Map<String, dynamic> out = <String, dynamic>{};
    for (final String c in kGarmentCategories) {
      out[c] = <String, dynamic>{
        'types': _linesToList(_typeControllers[c]!.text),
        'key_attributes': _linesToList(_keyControllers[c]!.text),
      };
    }
    try {
      await runWithBlockingLoading(
        context,
        '正在保存…',
        () => _repo.upsertDataForHousehold(
              householdId: hid,
              data: out,
            ),
      );
      if (mounted) {
        showFitGenieToast(context, '已保存', success: true);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        showFitGenieToast(context, '保存失败：$e', success: false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(
          child: TDLoading(
            size: TDLoadingSize.large,
            icon: TDLoadingIcon.circle,
            iconColor: AppTheme.brand,
          ),
        ),
      );
    }
    if (_error != null) {
      return FitGeniePageScaffold(
        title: '衣物分类表',
        showBack: true,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_error!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    return FitGeniePageScaffold(
      title: '衣物分类表',
      showBack: true,
      rightText: '保存',
      onRightTap: _save,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 100),
        children: <Widget>[
          const Text(
            '以下为当前家庭在添加衣物时的可选项。每行一条；保存后同家庭内生效。',
            style: TextStyle(fontSize: 13, color: AppTheme.gray7),
          ),
          const SizedBox(height: 12),
          ...kGarmentCategories.map(
            (String c) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SurfaceCard(
                child: ExpansionTile(
                  title: Text(
                    c,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.gray10,
                    ),
                  ),
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text('衣物类型（一行一项）',
                              style: TextStyle(
                                  fontSize: 12, color: AppTheme.gray7)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _typeControllers[c],
                            minLines: 3,
                            maxLines: 8,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text('关键属性（一行一项）',
                              style: TextStyle(
                                  fontSize: 12, color: AppTheme.gray7)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _keyControllers[c],
                            minLines: 2,
                            maxLines: 8,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
