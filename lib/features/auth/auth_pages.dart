import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tdesign_flutter/tdesign_flutter.dart';

import '../../core/router/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/fitgenie_ui.dart';

String _authErrorHint(String message) {
  final String lower = message.toLowerCase();
  if (lower.contains('email not confirmed') ||
      lower.contains('email_not_confirmed')) {
    return '\n\n【说明】服务端要求先验证邮箱，所以暂时不能登录（不是密码错误）。'
        '请到注册邮箱收件箱（含垃圾箱）打开 Supabase 发来的邮件，点击确认链接后再点「登录」。\n\n'
        '仅自己开发调试时：Supabase 控制台 → Authentication → Providers → Email → 关闭「Confirm email」，'
        '之后新注册用户无需点邮件即可登录。';
  }
  if ((lower.contains('security') && lower.contains('request')) ||
      lower.contains('rate limit')) {
    return '\n\n【说明】这是 Supabase 的防刷/限速：短时间内重复注册或发验证邮件会触发。'
        '请等待约 60 秒后再试，不要连续猛点「注册」。'
        '开发阶段可在控制台 Authentication → Attack Protection / Rate Limits 查看或放宽。';
  }
  if (lower.contains('failed host lookup') ||
      lower.contains('no address associated with hostname') ||
      lower.contains('errno = 7')) {
    return '\n\n【说明】这是 **DNS 解析失败**：设备把 Supabase 域名解析不成 IP，与邮箱/密码无关。'
        '可试：① 确认模拟器/手机已联网；② 电脑用代理时，在模拟器「设置 → WLAN → 代理」填同一代理，或换 **真机** 调试；'
        '③ AVD 里 Cold Boot / 换 DNS；④ 浏览器打开同一 Supabase URL 看本机能否访问。';
  }
  return '';
}

bool _looksLikeNetworkFailure(String message) {
  final String lower = message.toLowerCase();
  return lower.contains('failed host lookup') ||
      lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('connection refused') ||
      lower.contains('network is unreachable');
}

void _showAuthMessage(BuildContext context, String message, {bool success = false}) {
  if (success) {
    showFitGenieToast(context, message, success: true);
    return;
  }
  // 英文长句、邮箱未验证等用对话框展示全文，避免 Toast 截断看不清
  final String lower = message.toLowerCase();
  final String hint = _authErrorHint(message);
  final bool useDialog = hint.isNotEmpty ||
      message.length > 42 ||
      lower.contains('security') ||
      lower.contains('rate limit');
  if (!useDialog) {
    showFitGenieToast(context, message);
    return;
  }
  showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('提示'),
      content: SingleChildScrollView(
        child: Text(
          '$message$hint',
          style: const TextStyle(height: 1.4),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('确定'),
        ),
      ],
    ),
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final String email = _email.text.trim();
    final String password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      showFitGenieToast(context, '请输入邮箱和密码');
      return;
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth
          .signInWithPassword(
            email: email,
            password: password,
          )
          .timeout(
            const Duration(seconds: 25),
            onTimeout: () =>
                throw TimeoutException('登录请求超时（无法连接 Supabase）'),
          );
      if (!mounted) {
        return;
      }
      showFitGenieToast(context, '登录成功', success: true);
    } on TimeoutException catch (_) {
      if (!mounted) {
        return;
      }
      _showAuthMessage(
        context,
        '登录超时：本机长时间连不上 Supabase（常见于网络/防火墙/需代理）。'
        '请确认能访问项目所用的 Supabase URL，或在调试机开启可用代理后再试。',
      );
    } on AuthException catch (e) {
      if (!mounted) {
        return;
      }
      _showAuthMessage(context, e.message);
    } catch (e) {
      if (!mounted) {
        return;
      }
      final String msg = e.toString();
      if (_looksLikeNetworkFailure(msg)) {
        _showAuthMessage(context, msg);
      } else {
        showFitGenieToast(context, '登录失败：$e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'FitGenie',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.gray10,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '登录后同步衣橱到云端',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppTheme.gray7),
              ),
              const SizedBox(height: 40),
              TDInput(
                leftLabel: '邮箱',
                controller: _email,
                hintText: 'you@example.com',
                type: TDInputType.normal,
                showBottomDivider: false,
                backgroundColor: Colors.white,
              ),
              const SizedBox(height: 16),
              TDInput(
                leftLabel: '密码',
                controller: _password,
                hintText: '至少 6 位',
                type: TDInputType.normal,
                obscureText: true,
                showBottomDivider: false,
                backgroundColor: Colors.white,
              ),
              const SizedBox(height: 28),
              TDButton(
                text: _busy ? '登录中…' : '登录',
                size: TDButtonSize.large,
                isBlock: true,
                theme: TDButtonTheme.primary,
                disabled: _busy,
                onTap: _busy ? null : _signIn,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => Navigator.of(context).pushNamed(AppRoutes.register),
                child: const Text('没有账号？去注册'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signUp() async {
    final String email = _email.text.trim();
    final String password = _password.text;
    if (email.isEmpty || password.length < 6) {
      showFitGenieToast(context, '请输入邮箱，且密码至少 6 位');
      return;
    }
    setState(() => _busy = true);
    try {
      await Supabase.instance.client.auth
          .signUp(
            email: email,
            password: password,
          )
          .timeout(
            const Duration(seconds: 25),
            onTimeout: () =>
                throw TimeoutException('注册请求超时（无法连接 Supabase）'),
          );
      if (!mounted) {
        return;
      }
      showFitGenieToast(
        context,
        '注册成功。若需邮箱验证，请先打开邮件内链接再登录',
        success: true,
      );
      Navigator.of(context).pop();
    } on TimeoutException catch (_) {
      if (!mounted) {
        return;
      }
      _showAuthMessage(
        context,
        '请求超时：无法连接 Supabase，请检查网络/代理后再试。',
      );
    } on AuthException catch (e) {
      if (!mounted) {
        return;
      }
      _showAuthMessage(context, e.message);
    } catch (e) {
      if (!mounted) {
        return;
      }
      final String msg = e.toString();
      if (_looksLikeNetworkFailure(msg)) {
        _showAuthMessage(context, msg);
      } else {
        showFitGenieToast(context, '注册失败：$e');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          '注册',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: AppTheme.gray10,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TDInput(
                leftLabel: '邮箱',
                controller: _email,
                hintText: 'you@example.com',
                type: TDInputType.normal,
                showBottomDivider: false,
                backgroundColor: Colors.white,
              ),
              const SizedBox(height: 16),
              TDInput(
                leftLabel: '密码',
                controller: _password,
                hintText: '至少 6 位',
                type: TDInputType.normal,
                obscureText: true,
                showBottomDivider: false,
                backgroundColor: Colors.white,
              ),
              const SizedBox(height: 28),
              TDButton(
                text: _busy ? '提交中…' : '注册',
                size: TDButtonSize.large,
                isBlock: true,
                theme: TDButtonTheme.primary,
                disabled: _busy,
                onTap: _busy ? null : _signUp,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
