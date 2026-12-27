import 'package:flutter/material.dart';
import '../models/clearlane_models.dart';
import '../theme/app_colors.dart';

class ClearLaneAlertsTab extends StatelessWidget {
  const ClearLaneAlertsTab({
    super.key,
    required this.entries,
    required this.palette,
    required this.onClearHistory,
  });

  final List<AlertLogEntry> entries;
  final ClearLanePalette palette;
  final VoidCallback onClearHistory;

  String _formatTime(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    final s = t.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Alert Log',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entries.isEmpty
                            ? 'Recent proximity events'
                            : '${entries.length} recorded ${entries.length == 1 ? 'event' : 'events'}',
                        style: TextStyle(
                          fontSize: 13,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (entries.isNotEmpty)
                  TextButton(
                    onPressed: onClearHistory,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: AppColors.clAmber,
                    ),
                    child: const Text(
                      'Clear',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? _EmptyAlertsState(palette: palette)
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final entry = entries[index];
                      return _AlertLogCard(
                        entry: entry,
                        timeText: _formatTime(entry.timestamp),
                        palette: palette,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _AlertLogCard extends StatelessWidget {
  const _AlertLogCard({
    required this.entry,
    required this.timeText,
    required this.palette,
  });

  final AlertLogEntry entry;
  final String timeText;
  final ClearLanePalette palette;

  @override
  Widget build(BuildContext context) {
    final bool isUrgent = entry.minDistanceM <= 400;
    final Color accent = entry.cleared
        ? AppColors.clGreen
        : (isUrgent ? AppColors.clRed : AppColors.clAmber);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(
              entry.cleared ? Icons.check_circle_outline : Icons.emergency,
              color: accent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.unitId,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      timeText,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${entry.direction} · ${entry.roadName}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (isUrgent ? AppColors.clRed : AppColors.clAmber)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Min ${entry.formattedMinDistance}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isUrgent ? AppColors.clRed : AppColors.clAmber,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        entry.cleared ? 'Cleared' : 'Active',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyAlertsState extends StatelessWidget {
  const _EmptyAlertsState({required this.palette});

  final ClearLanePalette palette;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.clGreen.withValues(alpha: 0.14),
                border: Border.all(
                  color: AppColors.clGreen.withValues(alpha: 0.35),
                  width: 1.5,
                ),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.verified_user_outlined,
                size: 44,
                color: AppColors.clGreen,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No Recent Alerts',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Proximity warnings will appear here with minimum distance, approach direction, and clear status.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
