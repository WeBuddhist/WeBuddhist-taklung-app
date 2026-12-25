import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_message.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_panel.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Live tab's text: the reader on the text being recited, following
/// the operator's place (scrolling to and highlighting each verse).
///
/// The reader follows within one text; when the operator moves to another
/// text, this opens that one while the user follows. Paused, the text stays
/// until they tap Follow live. The reader runs embedded in [controller]:
/// its close button leaves a note with Follow live to come back.
class LiveTextTab extends ConsumerStatefulWidget {
  const LiveTextTab({
    super.key,
    required this.eventId,
    required this.controller,
  });

  final String eventId;
  final PlanEmbeddedController controller;

  @override
  ConsumerState<LiveTextTab> createState() => _LiveTextTabState();
}

class _LiveTextTabState extends ConsumerState<LiveTextTab> {
  /// The text the reader is on, null before the first position.
  String? _shownTextId;

  /// The user closed the reader.
  bool _closed = false;

  ProviderSubscription<RecitationLiveState>? _live;

  @override
  void initState() {
    super.initState();
    _live = ref.listenManual<RecitationLiveState>(
      recitationLiveProvider(widget.eventId),
      (_, state) => _onLive(state),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _live?.close();
    super.dispose();
  }

  void _onLive(RecitationLiveState state) {
    final position = state.position;
    if (position == null || !position.isValid) {
      // The session is over: the next one opens its text again.
      if (_closed) setState(() => _closed = false);
      return;
    }
    if (_closed) return;
    final switching = _shownTextId != null && position.textId != _shownTextId;
    // The first position opens the text; a new text only while following.
    if (_shownTextId == null || (switching && state.isFollowing)) {
      _open(position);
    }
  }

  void _open(RecitationLivePosition position) {
    _shownTextId = position.textId;
    final item = PlanTextItem.sourceReference(
      textId: position.textId,
      title: '',
    );
    final navigationContext = NavigationContext(
      source: NavigationSource.normal,
      targetSegmentId: position.segmentId,
      eventId: widget.eventId,
    );
    final controller = widget.controller;
    if (controller.isOpen) {
      controller.replace(item, navigationContext);
      return;
    }
    unawaited(controller.open<void>(item, navigationContext).then(_onClosed));
  }

  void _onClosed(void _) {
    if (!mounted) return;
    setState(() {
      _closed = true;
      _shownTextId = null;
    });
  }

  void _followAgain() {
    setState(() => _closed = false);
    final notifier = ref.read(recitationLiveProvider(widget.eventId).notifier);
    notifier.resumeFollowing();
    _onLive(ref.read(recitationLiveProvider(widget.eventId)));
  }

  @override
  Widget build(BuildContext context) {
    // Holds the event socket open while the tab is on screen, the reader
    // or not.
    final hasPosition = ref.watch(
      recitationLiveProvider(widget.eventId).select((s) => s.hasPosition),
    );
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        if (widget.controller.isOpen) {
          return PlanEmbeddedScope(
            controller: widget.controller,
            child: PlanEmbeddedPanel(controller: widget.controller),
          );
        }
        if (_closed && hasPosition) {
          return LiveMessage(
            text: context.l10n.live_tab_text,
            actionLabel: context.l10n.reader_follow_live,
            onAction: _followAgain,
          );
        }
        return LiveMessage(text: context.l10n.live_waiting_for_session);
      },
    );
  }
}
