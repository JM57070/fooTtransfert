import 'package:flutter/material.dart';

import '../data/demo_transfers.dart';
import '../models/transfer.dart';
import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';

class TransfersPage extends StatelessWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      children: [
        const PageHeading(
          eyebrow: 'MERCATO',
          title: 'Ça bouge.',
          subtitle:
              'Suivez les mouvements et estimez leur impact sur le terrain.',
        ),
        const SizedBox(height: 18),
        const _TransferSummary(),
        const SizedBox(height: 24),
        const SectionHeading(title: 'Mouvements récents', action: 'Tout voir'),
        const SizedBox(height: 12),
        for (final transfer in demoTransfers)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TransferCard(transfer: transfer),
          ),
        const SizedBox(height: 10),
        const DemoNotice(),
      ],
    );
  }
}

class _TransferSummary extends StatelessWidget {
  const _TransferSummary();

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(17),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.green.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.swap_horiz_rounded, color: AppColors.green),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Fenêtre de transferts',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 3),
                Text(
                  '3 mouvements à analyser',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          const LiveBadge(label: 'DÉMO'),
        ],
      ),
    );
  }
}

class TransferCard extends StatelessWidget {
  const TransferCard({super.key, required this.transfer, this.compact = false});
  final Transfer transfer;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: AppColors.raised,
                child: Text(
                  transfer.initials,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transfer.player,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${transfer.position}  ·  ${transfer.date}',
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                transfer.fee,
                style: const TextStyle(
                  color: AppColors.green,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _ClubTag(name: transfer.from),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 9),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: 16,
                  color: AppColors.muted,
                ),
              ),
              _ClubTag(name: transfer.to, highlighted: true),
              const Spacer(),
              if (!compact)
                Text(
                  transfer.status,
                  style: const TextStyle(color: AppColors.muted, fontSize: 10),
                ),
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Icons.insights_rounded,
                  size: 16,
                  color: AppColors.green,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Impact estimé : ${transfer.impactLabel}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  transfer.impactScore,
                  style: const TextStyle(
                    color: AppColors.green,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: transfer.impactValue,
                minHeight: 5,
                backgroundColor: AppColors.raised,
                color: AppColors.green,
              ),
            ),
          ],
          if (compact)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => _showTransferDetails(context, transfer),
                child: const Text(
                  'Voir l’impact',
                  style: TextStyle(color: AppColors.green),
                ),
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _showTransferDetails(context, transfer),
                icon: const Icon(Icons.arrow_forward_rounded, size: 15),
                label: const Text('Analyse détaillée'),
                style: TextButton.styleFrom(foregroundColor: AppColors.green),
              ),
            ),
        ],
      ),
    );
  }
}

class _ClubTag extends StatelessWidget {
  const _ClubTag({required this.name, this.highlighted = false});
  final String name;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: highlighted
              ? AppColors.green.withValues(alpha: 0.1)
              : AppColors.raised,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: highlighted
                ? AppColors.green.withValues(alpha: 0.35)
                : AppColors.border,
          ),
        ),
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: highlighted ? AppColors.green : AppColors.white,
          ),
        ),
      ),
    );
  }
}

void _showTransferDetails(BuildContext context, Transfer transfer) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => _TransferImpactSheet(transfer: transfer),
  );
}

class _TransferImpactSheet extends StatelessWidget {
  const _TransferImpactSheet({required this.transfer});
  final Transfer transfer;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const LiveBadge(label: 'ANALYSE D’IMPACT'),
            const SizedBox(height: 12),
            Text(
              transfer.player,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              '${transfer.from}  →  ${transfer.to}',
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 22),
            Panel(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Effet estimé sur l’équipe',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        transfer.impactScore,
                        style: const TextStyle(
                          color: AppColors.green,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: transfer.impactValue,
                      minHeight: 7,
                      backgroundColor: AppColors.raised,
                      color: AppColors.green,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    transfer.analysis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      height: 1.5,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const DemoNotice(),
          ],
        ),
      ),
    );
  }
}
