import 'package:flutter/material.dart';

import '../core/router/app_routes.dart';
import '../core/supabase/supabase_credentials.dart';
import '../core/theme/app_theme.dart';
import '../features/wardrobe/wardrobe_pages.dart';
import 'auth_gate.dart';

class FitGenieApp extends StatelessWidget {
  const FitGenieApp({super.key});

  static Map<String, WidgetBuilder> _routesWithoutRoot() {
    final Map<String, WidgetBuilder> routes =
        Map<String, WidgetBuilder>.from(AppRoutes.materialRoutes);
    return routes;
  }

  @override
  Widget build(BuildContext context) {
    if (!SupabaseCredentials.isConfigured) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'FitGenie',
        theme: AppTheme.lightTheme,
        home: const WardrobeHomePage(),
        routes: _routesWithoutRoot(),
        onGenerateRoute: AppRoutes.onGenerateRoute,
      );
    }

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'FitGenie',
      theme: AppTheme.lightTheme,
      home: const FitGenieAuthGate(),
      routes: _routesWithoutRoot(),
      onGenerateRoute: AppRoutes.onGenerateRoute,
    );
  }
}
