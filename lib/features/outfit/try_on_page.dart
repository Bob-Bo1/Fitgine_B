import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/ai/coze_virtual_tryon_service.dart';
import '../../core/ai/virtual_tryon_credentials.dart';
import '../../core/ai/virtual_tryon_payload.dart';
import '../../core/cache/user_managed_cache.dart';
import '../../core/supabase/supabase_credentials.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/virtual_tryon_result.dart';
import '../../data/repositories/outfit_history_repository.dart';
import '../../shared/widgets/fitgenie_ui.dart';
import 'outfit_route_args.dart';

/// 虚拟试穿全屏页：根据 [TryOnRouteArgs] 调用 Coze 工作流并展示成图。
class TryOnPage extends StatefulWidget {
  const TryOnPage({super.key, this.routeArgs});

  final TryOnRouteArgs? routeArgs;

  @override
  State<TryOnPage> createState() => _TryOnPageState();
}

class _TryOnPageState extends State<TryOnPage> {
  bool _loading = true;
  String? _error;
  VirtualTryonResult? _result;

  /// 展示用 URL：持久化到 Storage 后为签名 URL，否则为 Coze 外链。
  String? _displayImageUrl;
  Uint8List? _tryonImageBytes;
  bool _savedToGallery = false;
  final CozeVirtualTryonService _service = CozeVirtualTryonService();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  Future<void> _run() async {
    final TryOnRouteArgs? args = widget.routeArgs;
    if (args == null || args.garments.isEmpty) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '请从穿搭结果页选择「虚拟试穿」进入';
        });
      }
      return;
    }
    if (!VirtualTryonCredentials.isConfigured) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              '未配置虚拟试穿：请在 tool/recognition_secrets.json 填写 VIRTUAL_TRYON_COZE_URL 与 VIRTUAL_TRYON_API_KEY';
        });
      }
      return;
    }
    final VirtualTryonBuildResult built = await VirtualTryonPayload.build(
      garments: args.garments,
      modelGender: args.modelGender,
    );
    if (!built.isSuccess || built.payload == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = built.error ?? '组装请求失败';
        });
      }
      return;
    }
    final VirtualTryonResult r = await _service.run(built.payload!);
    if (!mounted) {
      return;
    }
    String? displayUrl = r.resultImageUrl?.trim();
    displayUrl = displayUrl == null || displayUrl.isEmpty ? null : displayUrl;
    Uint8List? cachedBytes;
    final String? hid = widget.routeArgs?.outfitHistoryId?.trim();
    if (SupabaseCredentials.isConfigured &&
        r.ok &&
        displayUrl != null &&
        hid != null &&
        hid.isNotEmpty) {
      try {
        final TryonImagePersistResult? pr = await OutfitHistoryRepository()
            .persistVirtualTryonFromRemoteUrl(
              outfitHistoryId: hid,
              remoteImageUrl: displayUrl,
            );
        if (pr != null) {
          displayUrl = pr.displayImageUrl;
          cachedBytes = pr.imageBytes;
        } else {
          await OutfitHistoryRepository().updateVirtualTryonUrl(
            hid,
            r.resultImageUrl,
          );
        }
      } catch (_) {
        try {
          if (r.resultImageUrl != null && r.resultImageUrl!.trim().isNotEmpty) {
            await OutfitHistoryRepository().updateVirtualTryonUrl(
              hid,
              r.resultImageUrl,
            );
          }
        } catch (_) {}
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _loading = false;
      _result = r;
      _displayImageUrl = displayUrl;
      _tryonImageBytes = cachedBytes;
      _savedToGallery = false;
      if (!r.ok) {
        _error = r.rawError ?? r.errorMessage ?? r.errorCode ?? '生成失败';
      } else {
        _error = null;
      }
    });
  }

  bool get _tryOnSucceeded => _result != null && _result!.ok;

  void _restartTryOn() {
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
      _displayImageUrl = null;
      _tryonImageBytes = null;
      _savedToGallery = false;
    });
    unawaited(_run());
  }

  Widget _buildActionFooter() {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: TDButton(
          text: '取消',
          type: TDButtonType.fill,
          theme: TDButtonTheme.light,
          size: TDButtonSize.large,
          isBlock: true,
          onTap: () => Navigator.of(context).maybePop(),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TDButton(
              text: _tryOnSucceeded ? '换一套' : '重试',
              type: TDButtonType.fill,
              theme: TDButtonTheme.light,
              size: TDButtonSize.large,
              onTap: _restartTryOn,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TDButton(
              text: _savedToGallery ? '已保存' : (_saving ? '保存中…' : '保存到相册'),
              theme: _savedToGallery
                  ? TDButtonTheme.light
                  : TDButtonTheme.primary,
              size: TDButtonSize.large,
              onTap:
                  (_saving ||
                      _savedToGallery ||
                      _result == null ||
                      !_result!.ok)
                  ? null
                  : _saveToGallery,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveToGallery() async {
    final VirtualTryonResult? r = _result;
    if (r == null || !r.ok || _savedToGallery) {
      return;
    }
    Uint8List? bytes = _tryonImageBytes;
    final String? url = (_displayImageUrl ?? r.resultImageUrl)?.trim();
    if (bytes == null && (url == null || url.isEmpty)) {
      final String? b64 = r.resultImageBase64;
      if (b64 != null && b64.isNotEmpty) {
        showFitGenieToast(context, '当前返回为 base64，暂请截图保存', success: false);
        return;
      }
      showFitGenieToast(context, '无可用图片地址', success: false);
      return;
    }
    setState(() => _saving = true);
    try {
      if (!await Gal.hasAccess()) {
        await Gal.requestAccess();
      }
      if (!await Gal.hasAccess()) {
        if (mounted) {
          showFitGenieToast(context, '需要相册权限才能保存', success: false);
        }
        return;
      }
      if (bytes == null && url != null && url.isNotEmpty) {
        final http.Response res = await http.get(Uri.parse(url));
        if (res.statusCode < 200 || res.statusCode >= 300) {
          if (mounted) {
            showFitGenieToast(context, '下载图片失败', success: false);
          }
          return;
        }
        bytes = res.bodyBytes;
      }
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          showFitGenieToast(context, '无可用图片数据', success: false);
        }
        return;
      }
      await Gal.putImageBytes(
        bytes,
        name: 'fitgenie_virtual_tryon_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        setState(() => _savedToGallery = true);
        showFitGenieToast(context, '已保存到相册', success: true);
      }
    } catch (e) {
      if (mounted) {
        showFitGenieToast(context, '保存失败: $e', success: false);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  /// 预留给标题栏 + 底部按钮，成图时用紧凑 Column，避免 Expanded 撑出大块留白。
  static const double _kSheetHeaderFooterReserve = 172;

  bool get _compactTryOnBody => _tryOnSucceeded && _hasDisplayImageUrl;

  bool get _hasDisplayImageUrl {
    final VirtualTryonResult? r = _result;
    if (r == null || !r.ok) {
      return false;
    }
    String? u = _displayImageUrl?.trim();
    if (u == null || u.isEmpty) {
      u = r.resultImageUrl?.trim();
    }
    return u != null && u.isNotEmpty;
  }

  String? get _effectiveImageUrl {
    final VirtualTryonResult? r = _result;
    if (r == null || !r.ok) {
      return null;
    }
    String? u = _displayImageUrl?.trim();
    if (u == null || u.isEmpty) {
      u = r.resultImageUrl?.trim();
    }
    return (u == null || u.isEmpty) ? null : u;
  }

  @override
  Widget build(BuildContext context) {
    final double maxSheetH = MediaQuery.sizeOf(context).height * 0.88;
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.52),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Material(
              color: Colors.transparent,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 400,
                  maxHeight: maxSheetH,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
                        child: Row(
                          children: <Widget>[
                            const Expanded(
                              child: Text(
                                '虚拟试穿',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.gray10,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      if (_compactTryOnBody)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: LayoutBuilder(
                            builder: (BuildContext context, BoxConstraints c) {
                              final String? url = _effectiveImageUrl;
                              if (url == null) {
                                return const SizedBox.shrink();
                              }
                              return _buildSuccessImageCompact(url, c.maxWidth);
                            },
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: (maxSheetH - _kSheetHeaderFooterReserve)
                                .clamp(120, maxSheetH),
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: _buildBody(),
                          ),
                        ),
                      const SizedBox(height: 8),
                      _buildActionFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _trimUiMessage(String msg, {int maxChars = 1200}) {
    final String t = msg.trim();
    if (t.length <= maxChars) {
      return t;
    }
    return '${t.substring(0, maxChars)}…\n\n（内容过长已截断）';
  }

  static Uint8List? _tryDecodeDataUriImageBytes(String dataUri) {
    try {
      final int comma = dataUri.indexOf(',');
      if (comma < 0 || comma >= dataUri.length - 1) {
        return null;
      }
      return base64Decode(dataUri.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  /// 试穿结果图外链/签名 URL 会变，用穿搭记录 id 做磁盘缓存键以便下次启动秒开。
  String? _tryOnNetworkImageCacheKey() {
    final String? hid = widget.routeArgs?.outfitHistoryId?.trim();
    if (hid == null || hid.isEmpty) {
      return null;
    }
    return 'tryon-result:$hid';
  }

  /// [layoutWidth] 非空时按宽度适配高度（真实长宽比），避免固定 AspectRatio 留白。
  Widget _buildResultImage(String imageUrl, {double? layoutWidth}) {
    final String u = imageUrl.trim();
    if (u.startsWith('data:image')) {
      final Uint8List? mem = _tryDecodeDataUriImageBytes(u);
      if (mem != null && mem.isNotEmpty) {
        return Image.memory(
          mem,
          width: layoutWidth,
          fit: layoutWidth != null ? BoxFit.fitWidth : BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (BuildContext _, Object err, StackTrace? st) {
            return const Center(
              child: Icon(Icons.broken_image_outlined, size: 48),
            );
          },
        );
      }
    }
    return CachedNetworkImage(
      imageUrl: u,
      cacheKey: _tryOnNetworkImageCacheKey(),
      cacheManager: FitgenieImageCache.manager,
      width: layoutWidth,
      fit: layoutWidth != null ? BoxFit.fitWidth : BoxFit.contain,
      placeholder: (BuildContext c, String _) => const Center(
        child: TDLoading(
          size: TDLoadingSize.medium,
          icon: TDLoadingIcon.circle,
        ),
      ),
      errorWidget: (BuildContext c, String _, Object _) {
        return const Center(child: Icon(Icons.broken_image_outlined, size: 48));
      },
    );
  }

  Widget _buildSuccessImageCompact(String url, double maxWidth) {
    final String u = url.trim();
    if (u.startsWith('data:image')) {
      final Uint8List? mem = _tryDecodeDataUriImageBytes(u);
      if (mem != null && mem.isNotEmpty) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.65,
            ),
            child: Image.memory(
              mem,
              width: maxWidth,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (BuildContext _, Object err, StackTrace? st) {
                return const Center(
                  child: Icon(Icons.broken_image_outlined, size: 48),
                );
              },
            ),
          ),
        );
      }
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.65,
        ),
        child: CachedNetworkImage(
          imageUrl: u,
          cacheKey: _tryOnNetworkImageCacheKey(),
          cacheManager: FitgenieImageCache.manager,
          width: maxWidth,
          fit: BoxFit.contain,
          placeholder: (BuildContext c, String _) => const Center(
            child: TDLoading(
              size: TDLoadingSize.medium,
              icon: TDLoadingIcon.circle,
            ),
          ),
          errorWidget: (BuildContext c, String _, Object _) {
            return const Center(
              child: Icon(Icons.broken_image_outlined, size: 48),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: TDLoading(
          size: TDLoadingSize.large,
          icon: TDLoadingIcon.circle,
          text: '正在生成试穿图…',
        ),
      );
    }
    if (_error != null && _result == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          _trimUiMessage(_error!),
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.gray8,
            height: 1.4,
          ),
        ),
      );
    }
    final VirtualTryonResult? r = _result;
    if (r == null) {
      return const SizedBox.shrink();
    }
    if (!r.ok) {
      final String msg = r.rawError?.isNotEmpty == true
          ? r.rawError!
          : (r.errorMessage ?? r.errorCode ?? '生成失败');
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          _trimUiMessage(msg),
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.error,
            height: 1.4,
          ),
        ),
      );
    }
    String? u = _displayImageUrl?.trim();
    if (u == null || u.isEmpty) {
      u = r.resultImageUrl?.trim();
    }
    if (u != null && u.isNotEmpty) {
      final String url = u;
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints c) {
            return _buildResultImage(url, layoutWidth: c.maxWidth);
          },
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Text('未返回图片 URL', style: TextStyle(color: AppTheme.gray7)),
    );
  }
}
