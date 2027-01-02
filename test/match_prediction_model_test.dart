import 'package:flutter_test/flutter_test.dart';
import 'package:foo_transfert/data/match_prediction_service.dart';

void main() {
  group('MatchPredictionModel', () {
    test('produces normalized markets and seven ranked exact scores', () {
      const topScorer = PlayerForecast(
        name: 'Striker',
        team: 'Arsenal',
        scoringProbability: 65,
        assistProbability: 20,
        decisiveIndex: 0.9,
        expectedShots: 2.4,
        basis: 'xG/xA',
      );
      const topAssistant = PlayerForecast(
        name: 'Playmaker',
        team: 'Chelsea',
        scoringProbability: 30,
        assistProbability: 55,
        decisiveIndex: 1.1,
        expectedShots: 1.3,
        basis: 'xG/xA',
      );
      const mostDecisive = PlayerForecast(
        name: 'Captain',
        team: 'Arsenal',
        scoringProbability: 45,
        assistProbability: 40,
        decisiveIndex: 1.7,
        expectedShots: 1.8,
        basis: 'buts et passes',
      );
      final forecast = MatchPredictionModel.calculate(
        homeName: 'Arsenal',
        awayName: 'Chelsea',
        competition: 'Premier League',
        homeAttack: 1.8,
        awayDefense: 1.1,
        homeDefense: 1.0,
        awayAttack: 1.2,
        competitionHomeGoals: 1.5,
        competitionAwayGoals: 1.1,
        homeSampleCount: 12,
        awaySampleCount: 10,
        h2hSampleCount: 4,
        players: const [topScorer, topAssistant, mostDecisive],
      );

      expect(forecast.exactScores, hasLength(7));
      expect(
        forecast.exactScores,
        orderedEquals(
          [...forecast.exactScores]
            ..sort((a, b) => b.probability.compareTo(a.probability)),
        ),
      );
      expect(
        forecast.homeWinProbability +
            forecast.drawProbability +
            forecast.awayWinProbability,
        closeTo(100, 1e-8),
      );
      expect(forecast.bothTeamsToScoreProbability, inInclusiveRange(0, 100));
      expect(forecast.overTwoAndHalfProbability, inInclusiveRange(0, 100));
      expect(
        forecast.bothTeamsToScoreProbability +
            forecast.noBothTeamsToScoreProbability,
        closeTo(100, 1e-8),
      );
      expect(
        forecast.overTwoAndHalfProbability +
            forecast.underTwoAndHalfProbability,
        closeTo(100, 1e-8),
      );
      expect(forecast.isFallback, isFalse);
      expect(forecast.topScorer, same(topScorer));
      expect(forecast.topAssist, same(topAssistant));
      expect(forecast.mostDecisive, same(mostDecisive));
      expect(forecast.topScorers, [topScorer, mostDecisive, topAssistant]);
      expect(forecast.topAssisters, [topAssistant, mostDecisive, topScorer]);
      expect(topScorer.estimatedGoalMinute, inInclusiveRange(1, 90));
    });

    test('uses disclosed neutral priors when match statistics are missing', () {
      final forecast = MatchPredictionModel.calculate(
        homeName: 'Home',
        awayName: 'Away',
        competition: 'Unknown competition',
        homeSampleCount: 0,
        awaySampleCount: 0,
        h2hSampleCount: 0,
        usedCompetitionFallback: true,
        dataNote: 'Fallback.',
      );

      expect(forecast.isFallback, isTrue);
      expect(forecast.expectedHomeGoals, greaterThan(0));
      expect(forecast.expectedAwayGoals, greaterThan(0));
      expect(forecast.homeShotsAreDerived, isTrue);
      expect(forecast.awayShotsAreDerived, isTrue);
      expect(forecast.dataNote, contains('Fallback'));
    });
  });
}
