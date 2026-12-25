import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/theme/app_colors.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_message.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_panel.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_secondary_content_provider.dart';
import 'package:flutter_pecha/features/texts/data/models/text/text_outline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Live tab's chapters: the table of contents of [textId], the text the
/// recitation is on (or was last on). A chapter opens the text there to read
/// freely, inside the tab: that reader is not tied to the event, so it never
/// follows the operator and leaves the Live text tab's following alone. Its
/// close button comes back to the list.
class LiveChaptersTab extends StatelessWidget {
  const LiveChaptersTab({
    super.key,
    required this.textId,
    required this.controller,
  });

  /// Null until a session has been on a text.
  final String? textId;
  final PlanEmbeddedController controller;

  static Key sectionKey(String sectionId) =>
      ValueKey('live-chapter-$sectionId');

  void _openSection(String textId, TextOutlineSection section) {
    unawaited(
      controller.open<void>(
        PlanTextItem.sourceReference(textId: textId, title: ''),
        NavigationContext(
          source: NavigationSource.normal,
          targetSegmentId: section.segmentId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (controller.isOpen) {
          return PlanEmbeddedScope(
            controller: controller,
            child: PlanEmbeddedPanel(controller: controller),
          );
        }
        final textId = this.textId;
        if (textId == null) {
          return LiveMessage(text: context.l10n.live_chapters_unavailable);
        }
        return _ChapterList(
          textId: textId,
          onOpen: (section) => _openSection(textId, section),
        );
      },
    );
  }
}

class _ChapterList extends ConsumerWidget {
  const _ChapterList({required this.textId, required this.onOpen});

  final String textId;
  final ValueChanged<TextOutlineSection> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outline = ref.watch(readerOutlineProvider(textId));
    final language = ref.watch(contentLanguageProvider);
    return outline.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error:
          (_, __) => LiveMessage(
            text: context.l10n.live_no_chapters,
            actionLabel: context.l10n.retry,
            onAction: () => ref.invalidate(readerOutlineProvider(textId)),
          ),
      data: (outline) {
        final sections = [
          for (final section in outline.sections)
            if (section.titleFor(language)?.trim().isNotEmpty ?? false) section,
        ];
        if (sections.isEmpty) {
          return LiveMessage(text: context.l10n.live_no_chapters);
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: sections.length,
          separatorBuilder:
              (context, _) => Divider(
                height: 1,
                indent: 16,
                color: Theme.of(context).dividerColor,
              ),
          itemBuilder: (context, index) {
            final section = sections[index];
            return _ChapterRow(
              key: LiveChaptersTab.sectionKey(section.id),
              title: section.titleFor(language)!.trim(),
              depth: section.depth,
              onTap: () => onOpen(section),
            );
          },
        );
      },
    );
  }
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    super.key,
    required this.title,
    required this.depth,
    required this.onTap,
  });

  final String title;
  final int depth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? AppColors.textPrimaryDark : AppColors.textPrimary;
    final muted = isDark ? AppColors.textTertiaryDark : AppColors.textSecondary;
    final topLevel = depth <= 0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          16 + 16.0 * depth.clamp(0, 4),
          14,
          12,
          14,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                strutStyle: context.tibetanStrutStyle(topLevel ? 16 : 15),
                style: TextStyle(
                  fontSize: topLevel ? 16 : 15,
                  fontWeight: topLevel ? FontWeight.w600 : FontWeight.w400,
                  color: primary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Icon(AppAssets.caretRight, size: 16, color: muted),
          ],
        ),
      ),
    );
  }
}
