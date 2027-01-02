import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:foo_transfert/main.dart';
import 'package:foo_transfert/models/match.dart';

void main() {
  late SupabaseClient client;

  setUp(() {
    client = SupabaseClient(
      'https://test-project.supabase.co',
      'test-publishable-key',
      httpClient: MockClient(
        (_) async => http.Response(
          '[]',
          200,
          headers: const {'content-type': 'application/json'},
        ),
      ),
    );
  });

  tearDown(() async {
    await client.dispose();
  });

  test('maps a Supabase match and its 1X2 predictions', () {
    final match = Match.fromSupabase({
      'id': 'match-1',
      'kickoff_at': '2027-01-01T18:30:00Z',
      'competition': {'name': 'Premier League'},
      'home_team': {'name': 'Arsenal', 'short_name': 'ARS'},
      'away_team': {'name': 'Manchester City', 'short_name': 'MCI'},
      'predictions': [
        {
          'market': '1X2',
          'pick': 'HOME',
          'confidence': 50,
          'model_version': 'v1',
          'computed_at': '2026-12-28T22:00:00Z',
        },
        {
          'market': '1X2',
          'pick': 'DRAW',
          'confidence': 25,
          'model_version': 'v1',
          'computed_at': '2026-12-28T22:00:00Z',
        },
        {
          'market': '1X2',
          'pick': 'AWAY',
          'confidence': 25,
          'model_version': 'v1',
          'computed_at': '2026-12-28T22:00:00Z',
        },
      ],
    });

    expect(match.id, 'match-1');
    expect(match.league, 'Premier League');
    expect(match.home, 'Arsenal');
    expect(match.away, 'Manchester City');
    expect(match.probability, '1 50%  ·  N 25%  ·  2 25%');
  });

  testWidgets('navigates to transfers and opens the impact analysis', (
    tester,
  ) async {
    await tester.pumpWidget(FooTransfertApp(client: client));
    await tester.pumpAndSettle();

    expect(find.text('Le foot, en clair.'), findsOneWidget);

    await tester.tap(find.text('Transferts'));
    await tester.pumpAndSettle();

    expect(find.text('Ça bouge.'), findsOneWidget);
    final detailsButton = find.text('Analyse détaillée').first;
    await tester.ensureVisible(detailsButton);
    await tester.tap(detailsButton);
    await tester.pumpAndSettle();

    expect(find.text('ANALYSE D’IMPACT'), findsOneWidget);
    expect(find.text('Effet estimé sur l’équipe'), findsOneWidget);
  });

  testWidgets('shows Supabase email sign-in and signup options', (
    tester,
  ) async {
    await tester.pumpWidget(FooTransfertApp(client: client));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();

    expect(find.text('Connexion'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));

    await tester.tap(find.text('Nouveau sur FooTransfert ? Créer un compte'));
    await tester.pumpAndSettle();

    expect(find.text('Créer un compte'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(3));
  });
}
