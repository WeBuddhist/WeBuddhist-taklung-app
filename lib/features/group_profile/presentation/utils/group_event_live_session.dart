import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_utils.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';

/// Where an event's stream stands for a page that shows it.
enum GroupEventLiveStatus { loading, live, none, failed }

/// What a page streaming an event remembers between builds: the language
/// the viewer wants, the language the stream is shown in, the languages the
/// event streams in, and the streams seen live on this visit.
///
/// The page feeds it the providers' values on each build; it holds no
/// providers itself, so the same rules serve every page with a stream.
class GroupEventLiveSession {
  GroupEventLiveSession({required this.preferredLanguage})
    : liveLanguage = preferredLanguage;

  /// The language the viewer wants: the content language, until they pick
  /// one. Kept apart from [liveLanguage] so a move to another language lasts
  /// only while the event does not stream in this one.
  String preferredLanguage;

  /// The language the stream is shown in, settled by [settleLanguage].
  String liveLanguage;

  /// Languages the event streams in, as last known; null until then.
  List<String>? streamLanguages;

  /// YouTube ids of the streams seen live, by language. They keep the page
  /// live and stay out of the recordings.
  final Map<String, String> liveStreams = {};

  /// Settles [liveLanguage] on a language the event streams in. Run on every
  /// build, whether or not a stream was found: the backend falls back to
  /// English only, so an event without English has no stream in any other
  /// missing language. A failed refresh ([languages] null) keeps the
  /// languages last known.
  void settleLanguage(List<String>? languages) {
    streamLanguages = languages ?? streamLanguages;
    liveLanguage = GroupEventLiveUtils.pickLanguage(
      streamLanguages ?? const [],
      preferredLanguage,
    );
  }

  /// The stream's status from the event as fetched in [liveLanguage].
  /// Sticky per language once a stream was seen, and only a successful
  /// answer with no stream ends it. [languagesLoading] says the event's
  /// languages are being asked for, as opposed to having failed.
  GroupEventLiveStatus status(
    AsyncValue<Either<Failure, GroupEvent>> eventAsync, {
    required bool languagesLoading,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final either = eventAsync.valueOrNull;
    if (either == null) {
      if (liveStreams.isNotEmpty) return GroupEventLiveStatus.live;
      return eventAsync.hasError
          ? GroupEventLiveStatus.failed
          : GroupEventLiveStatus.loading;
    }
    final status = either.fold(
      (failure) =>
          failure is NotFoundFailure
              ? GroupEventLiveStatus.none
              : GroupEventLiveStatus.failed,
      (event) {
        final videoId = GroupEventLiveUtils.videoIdOf(event);
        if (videoId == null) return GroupEventLiveStatus.none;
        if (liveStreams.isEmpty && GroupEventLiveUtils.hasEnded(event, at)) {
          return GroupEventLiveStatus.none;
        }
        liveStreams[liveLanguage] = videoId;
        return GroupEventLiveStatus.live;
      },
    );
    if (status == GroupEventLiveStatus.none) liveStreams.remove(liveLanguage);
    // A stream seen under a language the event does not have was the
    // backend's English fallback, or its link is gone: nothing asks in that
    // language again, so it would keep the page live for good.
    final languages = streamLanguages;
    if (languages != null && status != GroupEventLiveStatus.failed) {
      liveStreams.removeWhere(
        (code, _) => code != liveLanguage && !languages.contains(code),
      );
    }
    if (liveStreams.isNotEmpty) return GroupEventLiveStatus.live;
    // No stream in this language, but another may have one: wait for the list
    // rather than start a recording in its place.
    if (status == GroupEventLiveStatus.none &&
        languages == null &&
        languagesLoading) {
      return GroupEventLiveStatus.loading;
    }
    return status;
  }

  /// Whether [status] settles whether there is a stream.
  static bool knowsStream(GroupEventLiveStatus status) =>
      status != GroupEventLiveStatus.loading &&
      status != GroupEventLiveStatus.failed;

  /// The event's recordings: its own YouTube links, minus the streams that
  /// are live right now, in display order. With [excludeLive] false the
  /// newest link counts as a recording too, for a page that knows its
  /// session is over though the link is still the event's stream.
  List<EventReplay> replays(GroupEvent event, {bool excludeLive = true}) {
    final videos = [
      for (final link in event.youtube)
        if (link.url.trim().isNotEmpty)
          PlanVideoModel(
            id: link.id,
            url: link.url.trim(),
            videoId: '',
            title: link.label,
            displayOrder: link.displayOrder,
          ),
    ];
    return EventReplays.of(
      videos,
      dayNumber: 1,
      excludeVideoIds: excludeLive ? liveStreams.values : const [],
    );
  }

  /// Languages streaming now, for the dots in the language menu, from the
  /// event as fetched in every language ([allLanguages], null until then).
  Set<String> menuLiveLanguages(GroupEvent? allLanguages, {DateTime? now}) =>
      GroupEventLiveUtils.menuLiveLanguages(
        allLanguages,
        now ?? DateTime.now(),
        liveStreams.keys,
      );
}
