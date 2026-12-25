import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/core/widgets/cached_network_image_widget.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_message.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';

/// The Live tab's past sessions while nothing is live: the event's saved
/// YouTube recordings, newest first. A tap plays one in the player above.
class LiveRecordingsTab extends StatelessWidget {
  const LiveRecordingsTab({
    super.key,
    required this.recordings,
    required this.selected,
    required this.onSelected,
    this.loading = false,
    this.onRetry,
  });

  /// Newest first.
  final List<EventReplay> recordings;
  final EventReplay? selected;
  final ValueChanged<EventReplay> onSelected;

  /// The event is still loading.
  final bool loading;

  /// Set when the event failed to load: the list offers to try again.
  final VoidCallback? onRetry;

  static Key rowKey(String videoId) => ValueKey('live-recording-$videoId');

  @override
  Widget build(BuildContext context) {
    if (recordings.isEmpty) {
      if (loading) return const Center(child: CircularProgressIndicator());
      final retry = onRetry;
      if (retry != null) {
        return LiveMessage(
          text: context.l10n.live_unavailable,
          actionLabel: context.l10n.retry,
          onAction: retry,
        );
      }
      return LiveMessage(text: context.l10n.live_no_recordings);
    }
    final languageCode = Localizations.localeOf(context).languageCode;
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: recordings.length,
      itemBuilder: (context, index) {
        final recording = recordings[index];
        return _RecordingRow(
          key: rowKey(recording.videoId),
          recording: recording,
          label: EventReplays.label(context.l10n, languageCode, recording),
          isSelected: recording == selected,
          onTap: () => onSelected(recording),
        );
      },
    );
  }
}

class _RecordingRow extends StatelessWidget {
  const _RecordingRow({
    super.key,
    required this.recording,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final EventReplay recording;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimary;
    final muted = isDark ? AppColors.textTertiaryDark : AppColors.textSecondary;
    return Material(
      color:
          isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.08)
              : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 112,
                  height: 63,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImageWidget(
                        imageUrl: recording.thumbnailUrl,
                        width: 112,
                        height: 63,
                        fit: BoxFit.cover,
                        placeholder: const ColoredBox(color: Colors.black12),
                        errorWidget: const ColoredBox(color: Colors.black12),
                      ),
                      if (isSelected)
                        const ColoredBox(
                          color: Colors.black38,
                          child: Center(
                            child: Icon(
                              AppAssets.play,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      strutStyle: context.tibetanStrutStyle(15, compact: true),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.event_replay_recording,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      strutStyle: context.tibetanStrutStyle(12, compact: true),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
