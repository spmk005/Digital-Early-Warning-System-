import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/clearlane_models.dart';
import '../theme/app_colors.dart';

class ClearLaneSettingsTab extends StatelessWidget {
  const ClearLaneSettingsTab({
    super.key,
    required this.settings,
    required this.palette,
    required this.onChanged,
    required this.onChangeRole,
  });

  final ClearLaneSettings settings;
  final ClearLanePalette palette;
  final ValueChanged<ClearLaneSettings> onChanged;
  final VoidCallback onChangeRole;

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      final km = meters / 1000;
      return km == km.roundToDouble()
          ? '${km.round()} km'
          : '${km.toStringAsFixed(2)} km';
    }
    return '${meters.round()} m';
  }

  Future<void> _previewSound(BuildContext context) async {
    await SystemSound.play(SystemSoundType.alert);
    if (settings.vibrationFeedback) {
      await HapticFeedback.mediumImpact();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Playing alert chime preview'),
        backgroundColor: AppColors.clAmber,
        duration: Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Settings',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Detection thresholds & dashboard alerts',
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          _SectionCard(
            title: 'Detection Distances',
            palette: palette,
            children: [
              _SliderRow(
                label: 'Alert Detection Radius',
                valueLabel: _formatDistance(settings.alertRadiusM),
                value: settings.alertRadiusM,
                min: 250,
                max: 2000,
                divisions: 35,
                accent: AppColors.clGreen,
                palette: palette,
                onChanged: (v) =>
                    onChanged(settings.copyWith(alertRadiusM: v)),
              ),
              Divider(color: palette.border, height: 18),
              _SliderRow(
                label: 'Early Warning Distance',
                valueLabel: _formatDistance(settings.earlyWarningM),
                value: settings.earlyWarningM.clamp(300, settings.alertRadiusM),
                min: 300,
                max: settings.alertRadiusM < 350 ? 350 : settings.alertRadiusM,
                divisions: null,
                accent: AppColors.clAmber,
                palette: palette,
                onChanged: (v) =>
                    onChanged(settings.copyWith(earlyWarningM: v)),
              ),
              Divider(color: palette.border, height: 18),
              _SliderRow(
                label: 'Critical Alert Distance',
                valueLabel: _formatDistance(settings.criticalAlertM),
                value: settings.criticalAlertM
                    .clamp(150, settings.earlyWarningM - 50),
                min: 150,
                max: (settings.earlyWarningM - 50) < 200
                    ? 200
                    : settings.earlyWarningM - 50,
                divisions: null,
                accent: AppColors.clRed,
                palette: palette,
                onChanged: (v) =>
                    onChanged(settings.copyWith(criticalAlertM: v)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Alerts & Feedback',
            palette: palette,
            children: [
              _ToggleTile(
                icon: Icons.volume_up_outlined,
                title: 'Audio Alert Chime',
                subtitle: 'Subtle warning tone when an ambulance approaches',
                value: settings.audioChime,
                palette: palette,
                onChanged: (v) => onChanged(settings.copyWith(audioChime: v)),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 40, bottom: 8, top: 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: () => _previewSound(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(140, 48),
                      foregroundColor: AppColors.clAmber,
                      side: const BorderSide(color: AppColors.clAmber),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                    label: const Text(
                      'Preview Sound',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              Divider(color: palette.border, height: 8),
              _ToggleTile(
                icon: Icons.record_voice_over_outlined,
                title: 'Voice Readout',
                subtitle: 'Announce distance and direction hands-free',
                value: settings.voiceReadout,
                palette: palette,
                onChanged: (v) => onChanged(settings.copyWith(voiceReadout: v)),
              ),
              Divider(color: palette.border, height: 8),
              _ToggleTile(
                icon: Icons.flash_on_outlined,
                title: 'Screen Edge Flash',
                subtitle: 'Pulsing red border during critical alerts',
                value: settings.screenEdgeFlash,
                palette: palette,
                onChanged: (v) =>
                    onChanged(settings.copyWith(screenEdgeFlash: v)),
              ),
              Divider(color: palette.border, height: 8),
              _ToggleTile(
                icon: Icons.vibration_outlined,
                title: 'Vibration Feedback',
                subtitle: 'Haptic pulse when entering critical range',
                value: settings.vibrationFeedback,
                palette: palette,
                onChanged: (v) =>
                    onChanged(settings.copyWith(vibrationFeedback: v)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _SectionCard(
            title: 'Display & Road Side',
            palette: palette,
            children: [
              _ToggleTile(
                icon: Icons.my_location_rounded,
                title: 'Live Location',
                subtitle: 'Track & share real-time GPS for proximity alerts',
                value: settings.liveLocation,
                palette: palette,
                onChanged: (v) =>
                    onChanged(settings.copyWith(liveLocation: v)),
              ),
              Divider(color: palette.border, height: 8),
              _ToggleTile(
                icon: Icons.dark_mode_outlined,
                title: 'Auto Dark Mode',
                subtitle: 'Use high-contrast night HUD theme',
                value: settings.autoDarkMode,
                palette: palette,
                onChanged: (v) =>
                    onChanged(settings.copyWith(autoDarkMode: v)),
              ),
              Divider(color: palette.border, height: 14),
              Text(
                'Traffic Side',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Adjusts lane-clearing guidance diagram direction',
                style: TextStyle(
                  fontSize: 12.5,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _TrafficSideButton(
                      label: 'Left-hand',
                      selected: settings.trafficSide == TrafficSide.leftHand,
                      palette: palette,
                      onTap: () => onChanged(
                        settings.copyWith(trafficSide: TrafficSide.leftHand),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TrafficSideButton(
                      label: 'Right-hand',
                      selected: settings.trafficSide == TrafficSide.rightHand,
                      palette: palette,
                      onTap: () => onChanged(
                        settings.copyWith(trafficSide: TrafficSide.rightHand),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              onPressed: onChangeRole,
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.textPrimary,
                side: BorderSide(color: palette.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.swap_horiz_rounded),
              label: const Text(
                'Switch Role (Civilian / Ambulance)',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.palette,
    required this.children,
  });

  final String title;
  final ClearLanePalette palette;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title.toUpperCase(),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.accent,
    required this.palette,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final Color accent;
  final ClearLanePalette palette;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                valueLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'monospace',
                  color: accent,
                ),
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: accent,
            thumbColor: accent,
            inactiveTrackColor: palette.border,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ToggleTile extends StatelessWidget {
  const _ToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.palette,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ClearLanePalette palette;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Icon(icon, size: 22, color: palette.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              activeThumbColor: AppColors.clGreen,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _TrafficSideButton extends StatelessWidget {
  const _TrafficSideButton({
    required this.label,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final ClearLanePalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.clGreen.withValues(alpha: 0.16)
          : palette.surfaceElevated,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.clGreen : palette.border,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.clGreen : palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
