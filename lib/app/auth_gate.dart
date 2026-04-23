import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/supabase/supabase_credentials.dart';
import '../core/theme/app_theme.dart';
import '../features/auth/auth_pages.dart';
import '../features/wardrobe/wardrobe_pages.dart';
import 'post_login_flow.dart';

/// Root content when Supabase is configured: one widget tree under a single [MaterialApp],
/// so login → home does not swap entire [MaterialApp] (which often causes a black screen).
class FitGenieAuthGate extends StatelessWidget {
  const FitGenieAuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    if (!SupabaseCredentials.isConfigured) {
      return const WardrobeHomePage();
    }

    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (BuildContext context, AsyncSnapshot<AuthState> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            snapshot.data == null &&
            Supabase.instance.client.auth.currentSession == null) {
          return const Scaffold(
            backgroundColor: AppTheme.bg,
            body: Center(
              child: CircularProgressIndicator(color: AppTheme.brand),
            ),
          );
        }

        final Session? session = snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;

        if (session == null) {
          return const LoginPage();
        }
        return const PostLoginFlow();
      },
    );
  }
}
