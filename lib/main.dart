import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'navigation/app_routes.dart';
import 'pages/app_shell.dart';
import 'supabase_config.dart';
import 'theme/app_colors.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
  );
  runApp(FooTransfertApp(client: Supabase.instance.client));
}

class FooTransfertApp extends StatelessWidget {
  const FooTransfertApp({super.key, required this.client});

  final SupabaseClient client;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.green,
      brightness: Brightness.dark,
      surface: AppColors.surface,
    );
    return MaterialApp(
      title: 'FooTransfert',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.background,
          foregroundColor: AppColors.white,
          surfaceTintColor: Colors.transparent,
        ),
        textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: AppColors.white,
          displayColor: AppColors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
        ),
      ),
      home: AppShell(client: client),
      onGenerateRoute: (settings) {
        if (settings.name == '/match' || settings.name == '/team') {
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => AppShell(
              client: client,
              initialContentRoute: settings.name,
              initialContentArguments: settings.arguments,
            ),
          );
        }
        return generateAppRoute(client, settings);
      },
    );
  }
}
