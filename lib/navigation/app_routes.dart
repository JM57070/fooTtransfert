import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../pages/match_details_page.dart';
import '../pages/team_details_page.dart';

Route<dynamic>? generateAppRoute(
  SupabaseClient client,
  RouteSettings settings,
) {
  final page = switch (settings.name) {
    '/match' when settings.arguments is String => MatchDetailsPage(
      client: client,
      matchId: settings.arguments! as String,
    ),
    '/team' when settings.arguments is String => TeamDetailsPage(
      client: client,
      teamId: settings.arguments! as String,
    ),
    _ => null,
  };
  if (page == null) return null;
  return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
}
