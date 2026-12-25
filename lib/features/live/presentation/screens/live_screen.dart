import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_session.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_player.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_replays_menu.dart';
import 'package:flutter_pecha/features/live/presentation/providers/live_providers.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_chapters_tab.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_message.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_recordings_tab.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_text_tab.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Live tab: the brand's live event ([Brand.liveEventId]) streaming on
/// top, and under it the text being recited, following the reciter
/// ([LiveTextTab]), and that text's chapters to read freely
/// ([LiveChaptersTab]). While nothing is live the newest recording plays
/// and the past sessions ([LiveRecordingsTab]) take the text's place.
///
/// The stream and the live position both need an account, so someone
/// signed out or a guest is invited to sign in.
class LiveScreen extends ConsumerWidget {
  const LiveScreen({super.key, this.eventId = Brand.liveEventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canWatch = ref.watch(
      authProvider.select((auth) => auth.isLoggedIn && !auth.isGuest),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child:
            canWatch
                ? _LiveBody(eventId: eventId)
                : LiveMessage(
                  text: context.l10n.live_sign_in_hint,
                  actionLabel: context.l10n.sign_in,
                  onAction:
                      () => LoginDrawer.show(context, ref, feature: 'live'),
                ),
      ),
    );
  }
}

class _LiveBody extends ConsumerStatefulWidget {
  const _LiveBody({required this.eventId});

  final String eventId;

  @override
  ConsumerState<_LiveBody> createState() => _LiveBodyState();
}

class _LiveBodyState extends ConsumerState<_LiveBody>
    with SingleTickerProviderStateMixin {
  late final GroupEventLiveSession _session;
  late final TabController _tabs;
  final _textController = PlanEmbeddedController();
  final _chaptersController = PlanEmbeddedController();
  ProviderSubscription<String?>? _liveText;

  bool _liveAudioOnly = false;

  /// Recording picked from the list; null plays the stream, or the newest
  /// recording while nothing is live.
  EventReplay? _replay;

  /// Height of the slim row over the player.
  static const double _barHeight = 40;

  String get _eventId => widget.eventId;

  @override
  void initState() {
    super.initState();
    _session = GroupEventLiveSession(
      preferredLanguage: GroupEventLiveUtils.initialLanguage(
        ref.read(contentLanguageProvider),
      ),
    );
    _tabs = TabController(length: 2, vsync: this)..addListener(_onChanged);
    _textController.addListener(_onChanged);
    _chaptersController.addListener(_onChanged);
    // Remembers the text the recitation is on for the Chapters list
    // between sessions.
    _liveText = ref.listenManual<String?>(
      recitationLiveProvider(_eventId).select((s) => s.position?.textId),
      (_, textId) {
        if (textId == null || textId.isEmpty) return;
        // Not while building: the store is a provider too.
        scheduleMicrotask(() {
          if (mounted) {
            unawaited(
              ref.read(liveLastTextIdProvider.notifier).remember(textId),
            );
          }
        });
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _liveText?.close();
    _tabs
      ..removeListener(_onChanged)
      ..dispose();
    _textController
      ..removeListener(_onChanged)
      ..dispose();
    _chaptersController
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  PlanEmbeddedController get _activeController =>
      _tabs.index == 0 ? _textController : _chaptersController;

  /// A commentary or versions panel in the reader forces audio; the user's
  /// choice returns once it closes.
  bool get _audioOnly => _liveAudioOnly || _activeController.isPanelOpen;

  GroupEventLanguageKey get _liveKey => (
    eventId: _eventId,
    language: _session.liveLanguage,
  );

  /// Languages streaming now, for the dots in the language menu.
  Set<String> _liveLanguages() {
    final event = ref
        .watch(groupEventAllLanguagesProvider(_eventId))
        .valueOrNull
        ?.fold((_) => null, (event) => event);
    return _session.menuLiveLanguages(event);
  }

  void _openRecording(EventReplay recording, GroupEvent? event) {
    setState(() => _replay = recording);
    ref
        .read(groupEventAnalyticsProvider)
        .eventReplayOpened(
          eventId: _eventId,
          groupId: event?.groupId ?? '',
          dayNumber: recording.dayNumber,
          session: recording.session,
          videoId: recording.videoId,
        );
  }

  @override
  Widget build(BuildContext context) {
    final RecitationLivePosition? position = ref.watch(
      recitationLiveProvider(_eventId).select((s) => s.position),
    );
    final languages = ref.watch(groupEventStreamLanguagesProvider(_eventId));
    _session.settleLanguage(languages.valueOrNull);
    final eventAsync = ref.watch(groupEventInLanguageProvider(_liveKey));
    final status = _session.status(
      eventAsync,
      languagesLoading: languages.isLoading,
    );
    final event = eventAsync.valueOrNull?.fold((_) => null, (e) => e);
    final view = liveView(
      status: status,
      event: event,
      hasPosition: position?.isValid ?? false,
      now: DateTime.now(),
    );

    // Newest first. While live, the stream is not one of them.
    final recordings =
        event == null
            ? const <EventReplay>[]
            : _session
                .replays(event, excludeLive: view.isLive)
                .reversed
                .toList();
    final picked =
        _replay != null && recordings.contains(_replay) ? _replay : null;
    final replay =
        picked ??
        (!view.isLive &&
                GroupEventLiveSession.knowsStream(status) &&
                recordings.isNotEmpty
            ? recordings.first
            : null);
    final showsPlayer = view.isLive || replay != null;
    final chaptersTextId =
        (position?.isValid ?? false)
            ? position!.textId
            : ref.watch(liveLastTextIdProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showsPlayer)
          _buildBar(isLive: view.isLive, languages: _session.streamLanguages),
        GroupEventLiveHeader(
          eventId: _eventId,
          language: _session.liveLanguage,
          audioOnly: _audioOnly,
          fallbackTitle: event?.title ?? '',
          showsStream: view.isLive,
          replay:
              replay == null
                  ? null
                  : GroupEventReplay(
                    videoId: replay.videoId,
                    title: EventReplays.label(
                      context.l10n,
                      Localizations.localeOf(context).languageCode,
                      replay,
                    ),
                  ),
          notStartedBackground: ResponsiveCoverImage(
            image: event?.image,
            fit: BoxFit.cover,
          ),
        ),
        if (picked != null && view.isLive)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: GroupEventBackToLivePill(
                onTap: () => setState(() => _replay = null),
              ),
            ),
          ),
        Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: TabBar(
            controller: _tabs,
            tabs: [
              Tab(
                text:
                    view.showsLiveText
                        ? context.l10n.live_tab_text
                        : context.l10n.live_tab_recordings,
              ),
              Tab(text: context.l10n.live_tab_chapters),
            ],
          ),
        ),
        Expanded(
          // Both stay mounted, so each keeps its place.
          child: IndexedStack(
            index: _tabs.index,
            children: [
              view.showsLiveText
                  ? LiveTextTab(eventId: _eventId, controller: _textController)
                  : LiveRecordingsTab(
                    recordings: recordings,
                    selected: replay,
                    loading: !GroupEventLiveSession.knowsStream(status),
                    onRetry:
                        status == GroupEventLiveStatus.failed
                            ? () => ref.invalidate(
                              groupEventInLanguageProvider(_liveKey),
                            )
                            : null,
                    onSelected: (recording) => _openRecording(recording, event),
                  ),
              LiveChaptersTab(
                textId: chaptersTextId,
                controller: _chaptersController,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The video / audio switch in the middle, the language menu at the end
  /// while a stream is live in more than one language.
  Widget _buildBar({required bool isLive, required List<String>? languages}) {
    final streams = languages ?? const <String>[];
    return SizedBox(
      height: _barHeight,
      child: GroupEventLiveBar(
        height: _barHeight,
        start: const [],
        toggle: GroupEventMediaToggle(
          audioOnly: _audioOnly,
          onChanged: (audioOnly) => setState(() => _liveAudioOnly = audioOnly),
        ),
        end:
            isLive && streams.length > 1
                ? GroupEventLanguageDropdown(
                  language: _session.liveLanguage,
                  languages: streams,
                  liveLanguages: _liveLanguages(),
                  onChanged:
                      (language) =>
                          setState(() => _session.preferredLanguage = language),
                )
                : null,
      ),
    );
  }
}

/// What the Live tab shows: whether the stream is live now, and whether the
/// text that follows it takes the first tab (rather than the recordings).
typedef LiveView = ({bool isLive, bool showsLiveText});

/// The event's newest link stays its stream after a session, so a stream
/// alone is not a live session: it is live when its link says so, the
/// recitation has a position, or the event is in its daily hours now. The text
/// shows while live, while the recitation has a position (a session read
/// without a stream), and while the stream is still being looked for.
LiveView liveView({
  required GroupEventLiveStatus status,
  required GroupEvent? event,
  required bool hasPosition,
  required DateTime now,
}) {
  final labelledLive =
      event != null &&
      GroupEventLiveUtils.isLiveLabel(
        GroupEventLiveUtils.streamLinkOf(event)?.label,
      );
  final isLive =
      status == GroupEventLiveStatus.live &&
      (labelledLive || hasPosition || _inDailyHours(event, now));
  return (
    isLive: isLive,
    showsLiveText:
        isLive || hasPosition || status == GroupEventLiveStatus.loading,
  );
}

/// Whether [event] has daily hours and [now] is inside them. An event
/// without them counts as on for its whole span, which for the long-running
/// event a brand streams would mean always live.
bool _inDailyHours(GroupEvent? event, DateTime now) {
  if (event == null) return false;
  final start = event.startTime?.trim() ?? '';
  final end = event.endTime?.trim() ?? '';
  if (start.isEmpty || end.isEmpty || start == end) return false;
  return event.isLiveAt(now);
}
