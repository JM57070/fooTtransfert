import 'package:flutter_test/flutter_test.dart';

import 'package:foo_transfert/main.dart';

void main() {
  testWidgets('navigates to transfers and opens the impact analysis', (
    tester,
  ) async {
    await tester.pumpWidget(const FooTransfertApp());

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
}
