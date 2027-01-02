import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:foo_transfert/pages/statistics_page.dart';

void main() {
  late SupabaseClient client;

  setUp(() {
    client = SupabaseClient(
      'https://test-project.supabase.co',
      'test-publishable-key',
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/matches')) {
          return http.Response(
            jsonEncode([
              {
                'id': 'match-1',
                'kickoff_at': '2026-12-01T18:00:00Z',
                'status': 'finished',
                'home_score': 2,
                'away_score': 1,
                'home_team_id': 'team-1',
                'away_team_id': 'team-2',
                'home_team': {
                  'id': 'team-1',
                  'name': 'North FC',
                  'short_name': 'NOR',
                },
                'away_team': {
                  'id': 'team-2',
                  'name': 'South FC',
                  'short_name': 'SOU',
                },
                'competition': {'id': 'competition-1', 'name': 'Ligue test'},
                'team_stats': [
                  {
                    'team_id': 'team-1',
                    'xg': 1.5,
                    'possession': 60,
                    'shots': 10,
                    'shots_on_target': 4,
                    'raw_stats': {'Corner kicks': 5},
                  },
                  {
                    'team_id': 'team-2',
                    'xg': 0.8,
                    'possession': 40,
                    'shots': 7,
                    'shots_on_target': 2,
                    'raw_stats': {'Corner kicks': 3},
                  },
                ],
                'player_stats': [
                  {
                    'player_id': 'player-1',
                    'team_id': 'team-1',
                    'goals': 1,
                    'assists': 0,
                    'minutes_played': 90,
                    'raw_stats': {},
                    'player': {
                      'full_name': 'Scorer One',
                      'position': 'Forward',
                    },
                  },
                  {
                    'player_id': 'player-2',
                    'team_id': 'team-1',
                    'goals': 0,
                    'assists': 1,
                    'minutes_played': 90,
                    'raw_stats': {},
                    'player': {
                      'full_name': 'Assister One',
                      'position': 'Midfielder',
                    },
                  },
                  {
                    'player_id': 'player-3',
                    'team_id': 'team-1',
                    'goals': 0,
                    'assists': 0,
                    'minutes_played': 90,
                    'raw_stats': {},
                    'player': {
                      'full_name': 'Third Candidate',
                      'position': 'Forward',
                    },
                  },
                ],
              },
            ]),
            200,
            headers: const {
              'content-type': 'application/json',
              'content-range': '0-0/1',
            },
            request: request,
          );
        }
        if (request.url.path.endsWith('/league_standings')) {
          return http.Response(
            jsonEncode([
              {
                'position': 1,
                'points': 3,
                'games': 1,
                'wins': 1,
                'draws': 0,
                'losses': 0,
                'goals_for': 2,
                'goals_against': 1,
                'team': {
                  'id': 'team-1',
                  'name': 'North FC',
                  'short_name': 'NOR',
                },
              },
            ]),
            200,
            headers: const {
              'content-type': 'application/json',
              'content-range': '0-0/1',
            },
            request: request,
          );
        }
        return http.Response('[]', 200, request: request);
      }),
    );
  });

  tearDown(() async {
    await client.dispose();
  });

  testWidgets('shows selected league standings and team stats before filters', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StatisticsPage(client: client)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Classement général · Ligue test'), findsOneWidget);
    expect(find.text('Statistiques des équipes · Ligue test'), findsOneWidget);
    expect(find.text('NOR'), findsNWidgets(2));
    expect(find.text('1-0-0'), findsOneWidget);
    expect(find.text('2/1'), findsOneWidget);
    expect(find.text('Corner kicks'), findsOneWidget);
    expect(find.text('5.0'), findsOneWidget);
    expect(find.text('Third Candidate'), findsNWidgets(2));

    final standingsPosition = tester.getTopLeft(
      find.text('Classement général · Ligue test'),
    );
    final filtersPosition = tester.getTopLeft(find.text('Filtres de période'));
    expect(standingsPosition.dy, lessThan(filtersPosition.dy));
  });
}
