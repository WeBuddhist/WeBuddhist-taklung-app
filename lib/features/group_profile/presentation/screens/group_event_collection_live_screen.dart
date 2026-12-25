import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/brand/brand.dart';
import 'package:flutter_pecha/core/config/locale/locale_notifier.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/widgets/responsive_cover_image.dart';
import 'package:flutter_pecha/core/widgets/hide_on_scroll_down.dart';
import 'package:flutter_pecha/core/widgets/slide_away_header.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/providers/group_profile_providers.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_analytics.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_session.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_player.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_tabs.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_live_toggles.dart';
import 'package:flutter_pecha/features/group_profile/presentation/widgets/group_event_replays_menu.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_panel.dart';
import 'package:flutter_pecha/features/reader/data/models/navigation_context.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// What the event page hands the online collection screen.
class GroupEventCollectionLiveArgs {
  const GroupEventCollectionLiveArgs({
    required this.event,
    required this.navigationContext,
  });

  final GroupEvent event;

  /// Opens on the collection item the reader starts with.
  final NavigationContext navigationContext;
}

/// An online attendee's view of a collection event: the stream pinned on
/// top, the collection's reader below it. It is the plan event layout with
/// no days or task list: the reader opens straight away and closing it
/// leaves the screen.
class GroupEventCollectionLiveScreen extends ConsumerStatefulWidget {
  const GroupEventCollectionLiveScreen({super.key, required this.args});

  final GroupEventCollectionLiveArgs args;

  @override
  ConsumerState<GroupEventCollectionLiveScreen> createState() =>
      _GroupEventCollectionLiveScreenState();
}

class _GroupEventCollectionLiveScreenState
    extends ConsumerState<GroupEventCollectionLiveScreen> {
  final _embedded = PlanEmbeddedController();

  /// The stream's languages and the streams seen live on this visit.
  late final GroupEventLiveSession _session;
  bool _liveAudioOnly = false;
  bool _leaving = false;

  /// Recording picked from the Replays menu; null plays the live stream.
  EventReplay? _replay;

  /// Height of the slim top row (#1378, design F).
  static const double _barHeight = 40;

  GroupEvent get _event => widget.args.event;

  @override
  void initState() {
    super.initState();
    _session = GroupEventLiveSession(
      preferredLanguage: GroupEventLiveUtils.initialLanguage(
        ref.read(contentLanguageProvider),
      ),
    );
    final navigationContext = widget.args.navigationContext;
    final item = navigationContext.currentItem;
    if (item != null) {
      // Closing the reader (its close button, or Finish on the last chant)
      // ends the visit: there is no list to return to here.
      unawaited(
        _embedded.open<void>(item, navigationContext).then((_) => _leave()),
      );
    }
    _embedded.addListener(_onEmbeddedChanged);
    if (item == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
    }
  }

  @override
  void dispose() {
    _embedded.removeListener(_onEmbeddedChanged);
    _embedded.dispose();
    super.dispose();
  }

  void _onEmbeddedChanged() {
    if (mounted) setState(() {});
  }

  void _leave() {
    if (!mounted || _leaving) return;
    _leaving = true;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  /// A commentary / versions panel forces audio; the user's choice returns
  /// once it closes.
  bool get _audioOnly => _liveAudioOnly || _embedded.isPanelOpen;

  /// Audio mode slides the top chrome away on scroll-down; video stays pinned.
  bool get _chromeVisible => !(_audioOnly && _embedded.isContentScrollingDown);

  GroupEventLanguageKey get _liveKey => (
    eventId: _event.id,
    language: _session.liveLanguage,
  );

  /// The event as last fetched in the stream language, or the one the event
  /// page passed in until then.
  GroupEvent _liveEvent({bool listen = true}) {
    final provider = groupEventInLanguageProvider(_liveKey);
    final async = listen ? ref.watch(provider) : ref.read(provider);
    return async.valueOrNull?.fold((_) => null, (event) => event) ?? _event;
  }

  /// Languages streaming now, for the dots in the language menu.
  Set<String> _liveLanguages() {
    final event = ref
        .watch(groupEventAllLanguagesProvider(_event.id))
        .valueOrNull
        ?.fold((_) => null, (event) => event);
    return _session.menuLiveLanguages(event);
  }

  /// Same rules as the plan event page; see [GroupEventLiveSession.status].
  GroupEventLiveStatus _liveStatus() {
    final languages = ref.watch(groupEventStreamLanguagesProvider(_event.id));
    _session.settleLanguage(languages.valueOrNull);
    return _session.status(
      ref.watch(groupEventInLanguageProvider(_liveKey)),
      languagesLoading: languages.isLoading,
    );
  }

  void _openReplay(EventReplay replay) {
    setState(() => _replay = replay);
    ref
        .read(groupEventAnalyticsProvider)
        .eventReplayOpened(
          eventId: _event.id,
          groupId: _event.groupId,
          dayNumber: replay.dayNumber,
          session: replay.session,
          videoId: replay.videoId,
        );
  }

  @override
  Widget build(BuildContext context) {
    final live = _liveStatus();
    final event = _liveEvent();
    final replays =
        GroupEventLiveSession.knowsStream(live)
            ? _session.replays(event)
            : const <EventReplay>[];
    // Once the stream is over, the first recording plays in its place, as
    // on a plan's day; before the start the countdown keeps the slot.
    final start = event.startDate;
    final hasBegun = start == null || !DateTime.now().isBefore(start);
    final autoReplay =
        live == GroupEventLiveStatus.none && replays.isNotEmpty && hasBegun
            ? replays.first
            : null;
    final replay = _replay ?? autoReplay;
    final panelOpen = ref.watch(eventPrayerPanelOpenProvider);

    return PopScope(
      canPop: !_embedded.isOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _embedded.close();
      },
      child: Scaffold(
        body: PlanEmbeddedScope(
          controller: _embedded,
          child: SafeArea(
            bottom: false,
            // The slim top row slides away while what is under the stream
            // scrolls down (#1378, design G).
            child: HideOnScrollDown(
              view: panelOpen,
              builder:
                  (context, barHidden) => Column(
                    children: [
                      // The slim icon row slides away on its own; the stream
                      // stays.
                      SlideAwayHeader(
                        visible: _chromeVisible && !barHidden,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: _buildAppBar(
                            live: live,
                            replays: replays,
                            replay: replay,
                          ),
                        ),
                      ),
                      // Stays mounted while hidden so the live player keeps
                      // playing.
                      SlideAwayHeader(
                        visible: _chromeVisible,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildHeader(event, live: live, replay: replay),
                            if (_replay != null &&
                                live == GroupEventLiveStatus.live)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: GroupEventBackToLivePill(
                                    onTap: () => setState(() => _replay = null),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child:
                            Brand.featurePrayerRequests && event.chatEnabled
                                // Prayer requests fill the space under the stream;
                                // closed, the text takes it. The reader stays
                                // mounted: it keeps its place, and closing it still
                                // leaves the screen.
                                ? GroupEventPrayerPanel(
                                  eventId: event.id,
                                  count: event.prayerRequestCount,
                                  belowLabel: context.l10n.event_live_tab_text,
                                  belowHint:
                                      context.l10n.event_prayer_panel_hint_text,
                                  source: 'collection_live_tab',
                                  below: PlanEmbeddedPanel(
                                    controller: _embedded,
                                  ),
                                )
                                : PlanEmbeddedPanel(controller: _embedded),
                      ),
                    ],
                  ),
            ),
          ),
        ),
      ),
    );
  }

  /// The reader's own header carries prayer requests, so this bar holds
  /// only the Replays menu and the player toggles.
  AppBar _buildAppBar({
    required GroupEventLiveStatus live,
    required List<EventReplay> replays,
    required EventReplay? replay,
  }) {
    final isLive = live == GroupEventLiveStatus.live;
    final languages = _session.streamLanguages ?? const <String>[];
    final showsPlayer = isLive || replay != null;
    final backButton = IconButton(
      icon: const Icon(AppAssets.arrowLeft),
      tooltip: context.l10n.back,
      onPressed: _embedded.isOpen ? _embedded.close : _leave,
    );
    final replaysMenu =
        GroupEventLiveSession.knowsStream(live)
            ? GroupEventReplaysMenu(
              replays: replays,
              selected: replay,
              onSelected: _openReplay,
            )
            : null;
    if (showsPlayer) {
      // The video / audio switch is centered, so a language name of another
      // width does not move it.
      return AppBar(
        primary: false,
        toolbarHeight: _barHeight,
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: GroupEventLiveBar(
          height: _barHeight,
          start: [
            SizedBox(width: kToolbarHeight, child: backButton),
            if (replaysMenu != null) replaysMenu,
          ],
          toggle: GroupEventMediaToggle(
            audioOnly: _audioOnly,
            onChanged:
                (audioOnly) => setState(() => _liveAudioOnly = audioOnly),
          ),
          end:
              isLive && languages.length > 1
                  ? GroupEventLanguageDropdown(
                    language: _session.liveLanguage,
                    languages: languages,
                    liveLanguages: _liveLanguages(),
                    onChanged:
                        (language) => setState(
                          () => _session.preferredLanguage = language,
                        ),
                  )
                  : null,
        ),
        elevation: 0,
      );
    }
    return AppBar(
      primary: false,
      toolbarHeight: _barHeight,
      centerTitle: false,
      titleSpacing: 0,
      leading: backButton,
      title: replaysMenu,
      elevation: 0,
    );
  }

  Widget _buildHeader(
    GroupEvent event, {
    required GroupEventLiveStatus live,
    required EventReplay? replay,
  }) {
    return GroupEventLiveHeader(
      eventId: event.id,
      language: _session.liveLanguage,
      audioOnly: _audioOnly,
      fallbackTitle: event.title,
      showsStream: live != GroupEventLiveStatus.none,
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
        image: event.image,
        fit: BoxFit.cover,
      ),
    );
  }
}
