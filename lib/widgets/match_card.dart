import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'common_widgets.dart';

class MatchCard extends StatelessWidget {
  const MatchCard({
    super.key,
    required this.league,
    required this.time,
    required this.home,
    required this.away,
    required this.homeCode,
    required this.awayCode,
    required this.probability,
    this.homeLogoUrl,
    this.awayLogoUrl,
    this.favorite = false,
    this.onFavorite,
    this.onTap,
    this.onOpenTeam,
    this.homeTeamId,
    this.awayTeamId,
    this.status = 'scheduled',
    this.homeScore,
    this.awayScore,
  });

  final String league;
  final String time;
  final String home;
  final String away;
  final String homeCode;
  final String awayCode;
  final String probability;
  final String? homeLogoUrl;
  final String? awayLogoUrl;
  final bool favorite;
  final VoidCallback? onFavorite;
  final VoidCallback? onTap;
  final ValueChanged<String>? onOpenTeam;
  final String? homeTeamId;
  final String? awayTeamId;
  final String status;
  final int? homeScore;
  final int? awayScore;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Panel(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.sports_soccer_rounded,
                    size: 15,
                    color: AppColors.green,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      league,
                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ),
                  if (status == 'live')
                    const LiveBadge(label: 'EN DIRECT')
                  else
                    Text(
                      time,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (onFavorite != null) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: onFavorite,
                      tooltip: favorite
                          ? 'Retirer des favoris'
                          : 'Ajouter aux favoris',
                      icon: Icon(
                        favorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: favorite ? AppColors.green : AppColors.muted,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TeamLine(
                      code: homeCode,
                      name: home,
                      logoUrl: homeLogoUrl,
                      onTap: homeTeamId == null || onOpenTeam == null
                          ? null
                          : () => onOpenTeam!(homeTeamId!),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      status == 'live' && homeScore != null && awayScore != null
                          ? '$homeScore - $awayScore'
                          : 'VS',
                      style: TextStyle(
                        color: status == 'live'
                            ? AppColors.green
                            : AppColors.muted,
                        fontSize: status == 'live' ? 16 : 11,
                        fontWeight: status == 'live'
                            ? FontWeight.w900
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _TeamLine(
                      code: awayCode,
                      name: away,
                      logoUrl: awayLogoUrl,
                      alignEnd: true,
                      onTap: awayTeamId == null || onOpenTeam == null
                          ? null
                          : () => onOpenTeam!(awayTeamId!),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (status == 'live')
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Score du match en direct',
                    style: TextStyle(color: AppColors.muted, fontSize: 11),
                  ),
                )
              else
                Row(
                  children: [
                    const Text(
                      'Tendance 1 · N · 2',
                      style: TextStyle(color: AppColors.muted, fontSize: 11),
                    ),
                    const Spacer(),
                    Text(
                      probability,
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TeamLine extends StatelessWidget {
  const _TeamLine({
    required this.code,
    required this.name,
    this.logoUrl,
    this.alignEnd = false,
    this.onTap,
  });
  final String code;
  final String name;
  final String? logoUrl;
  final bool alignEnd;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final badge = TeamBadge(code: code, logoUrl: logoUrl);
    final nameWidget = Flexible(
      child: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        textAlign: alignEnd ? TextAlign.right : TextAlign.left,
      ),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: alignEnd
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: alignEnd
              ? [nameWidget, const SizedBox(width: 8), badge]
              : [badge, const SizedBox(width: 8), nameWidget],
        ),
      ),
    );
  }
}

class TeamBadge extends StatelessWidget {
  const TeamBadge({
    super.key,
    required this.code,
    this.logoUrl,
    this.large = false,
  });
  final String code;
  final String? logoUrl;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final size = large ? 48.0 : 34.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.raised,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border),
      ),
      child: logoUrl == null || logoUrl!.isEmpty
          ? _codeLabel()
          : ClipOval(
              child: Image.network(
                logoUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _codeLabel(),
              ),
            ),
    );
  }

  Widget _codeLabel() => Text(
    code,
    style: TextStyle(
      color: AppColors.white,
      fontSize: large ? 11 : 9,
      fontWeight: FontWeight.w800,
    ),
  );
}

class TeamColumn extends StatelessWidget {
  const TeamColumn({
    super.key,
    required this.code,
    required this.name,
    this.logoUrl,
    this.alignEnd = false,
    this.onTap,
  });
  final String code;
  final String name;
  final String? logoUrl;
  final bool alignEnd;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          crossAxisAlignment: alignEnd
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            TeamBadge(code: code, logoUrl: logoUrl, large: true),
            const SizedBox(height: 8),
            Text(
              name,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
