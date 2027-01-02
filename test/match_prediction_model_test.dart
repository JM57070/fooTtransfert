import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:foo_transfert/data/match_prediction_service.dart';

void main() {
  group('MatchPredictionModel', () {
    test(
      'allocates player scoring and assist lambdas by their rate weights',
      () {
        final scoring = MatchPredictionModel.allocateScoringLambdas(
          playerWeights: const [2, 1, 0],
          teamLambda: 2.27,
        );
        final assists = MatchPredictionModel.allocateAssistLambdas(
          playerWeights: const [3, 1],
          teamLambda: 2.27,
        );

        expect(scoring[0], closeTo(2.27 * 0.95 * 2 / 3, 1e-8));
        expect(scoring[1], closeTo(2.27 * 0.95 / 3, 1e-8));
        expect(scoring[2], 0);
        expect(
          scoring.reduce((sum, value) => sum + value),
          closeTo(2.27 * 0.95, 1e-8),
        );
        expect(assists[0], closeTo(2.27 * 0.72 * 0.75, 1e-8));
        expect(
          assists.reduce((sum, value) => sum + value),
          closeTo(2.27 * 0.72, 1e-8),
        );
      },
    );

    test('shrinks noisy goals rates toward the position average', () {
      final rate = MatchPredictionModel.shrinkGoalsRate(
        observedGoalsPer90: 0.9,
        positionAverageGoalsPer90: 0.3,
        observedMinutes: 90,
      );

      expect(rate, closeTo(0.45, 1e-8));
    });

    test(
      'estimates anytime goals probability from xG, minutes, team context, and H2H',
      () {
        final estimate = MatchPredictionModel.estimatePlayerGoals(
          xgPer90: 0.45,
          xgSamples: 4,
          goalsPer90: 0.20,
          expectedMinutes: 81,
          expectedTeamGoals: 1.8,
          historicalTeamGoals: 1.5,
          headToHeadGoalsPer90: 0.30,
        );

        expect(estimate, isNotNull);
        final expectedLambda =
            ((0.65 * 0.45 + 0.35 * 0.20) * 0.9 + 0.30 * 0.1) * 0.9 * 1.2;
        expect(estimate!.expectedGoals, closeTo(expectedLambda, 1e-8));
        expect(
          estimate.probability,
          closeTo(1 - math.exp(-expectedLambda), 1e-8),
        );
        expect(estimate.usesXg, isTrue);
        expect(estimate.hasHeadToHeadAdjustment, isTrue);
      },
    );

    test(
      'does not claim a player probability when player rates are missing',
      () {
        final estimate = MatchPredictionModel.estimatePlayerGoals(
          xgPer90: null,
          xgSamples: 0,
          goalsPer90: null,
          expectedMinutes: 75,
          expectedTeamGoals: 1.4,
          historicalTeamGoals: 1.2,
        );

        expect(estimate, isNull);
      },
    );

    test('falls back to observed goals when xG has too few samples', () {
      final estimate = MatchPredictionModel.estimatePlayerGoals(
        xgPer90: 0.8,
        xgSamples: 1,
        goalsPer90: 0.2,
        expectedMinutes: 90,
        expectedTeamGoals: 1,
        historicalTeamGoals: 1,
      );

      expect(estimate, isNotNull);
      expect(estimate!.expectedGoals, closeTo(0.2, 1e-8));
      expect(estimate.usesXg, isFalse);
    });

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
        forecast.homeDoubleChanceProbability,
        closeTo(forecast.homeWinProbability + forecast.drawProbability, 1e-8),
      );
      expect(
        forecast.overHalfProbability + forecast.underHalfProbability,
        closeTo(100, 1e-8),
      );
      expect(
        forecast.overOneAndHalfProbability +
            forecast.underOneAndHalfProbability,
        closeTo(100, 1e-8),
      );
      expect(
        forecast.overThreeAndHalfProbability +
            forecast.underThreeAndHalfProbability,
        closeTo(100, 1e-8),
      );
      expect(
        forecast.firstHalfHomeWinProbability +
            forecast.firstHalfDrawProbability +
            forecast.firstHalfAwayWinProbability,
        closeTo(100, 1e-8),
      );
      expect(
        forecast.halfTimeFullTimeProbabilities.fold<double>(
          0,
          (sum, outcome) => sum + outcome.probability,
        ),
        closeTo(100, 1e-8),
      );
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

    test(
      'calculates corner tail and exposes no market without source stats',
      () {
        final forecast = MatchPredictionModel.calculate(
          homeName: 'Home',
          awayName: 'Away',
          competition: 'League',
          homeExpectedCorners: 5.2,
          awayExpectedCorners: 4.8,
          homeExpectedCards: 2,
          awayExpectedCards: 1.5,
          homeSampleCount: 6,
          awaySampleCount: 6,
          h2hSampleCount: 0,
        );

        expect(forecast.expectedCorners, closeTo(10, 1e-8));
        expect(forecast.overNineAndHalfCornersProbability, greaterThan(0));
        expect(forecast.expectedCards, closeTo(3.5, 1e-8));

        final missingData = MatchPredictionModel.calculate(
          homeName: 'Home',
          awayName: 'Away',
          competition: 'League',
          homeSampleCount: 0,
          awaySampleCount: 0,
          h2hSampleCount: 0,
        );
        expect(missingData.expectedCorners, isNull);
        expect(missingData.overNineAndHalfCornersProbability, isNull);
        expect(missingData.expectedCards, isNull);
      },
    );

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
