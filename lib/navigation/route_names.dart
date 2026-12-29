import 'package:flutter/material.dart';

void openMatchDetails(BuildContext context, String? matchId) {
  if (matchId == null) return;
  Navigator.of(context).pushNamed('/match', arguments: matchId);
}

void openTeamDetails(BuildContext context, String? teamId) {
  if (teamId == null) return;
  Navigator.of(context).pushNamed('/team', arguments: teamId);
}
