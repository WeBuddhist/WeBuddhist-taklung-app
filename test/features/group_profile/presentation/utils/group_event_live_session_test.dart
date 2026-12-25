import 'package:flutter_pecha/core/error/failures.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';

GroupEventLink _link(String videoId, {int order = 0, String? language}) =>
    GroupEventLink(
      id: videoId,
      type: 'youtube',
      url: 'https://youtu.be/$videoId',
      language: language,
      displayOrder: order,
    );

GroupEvent _event({
  List<GroupEventLink> youtube = const [],
  DateTime? start,
  DateTime? end,
}) => GroupEvent(
  id: 'e1',
  groupId: 'g1',
  youtube: youtube,
  startDate: start,
  endDate: end,
);

AsyncValue<Either<Failure, GroupEvent>> _found(GroupEvent event) =>
    AsyncData(Right(event));

void main() {
  final now = DateTime(2026, 12, 25, 10);
  const live = 'aaaaaaaaaaa';
  const older = 'bbbbbbbbbbb';

  group('GroupEventLiveSession.settleLanguage', () {
    test('keeps the preferred language while the languages are unknown', () {
      final session = GroupEventLiveSession(preferredLanguage: 'bo')
        ..settleLanguage(null);
      expect(session.liveLanguage, 'bo');
    });

    test('falls back to English when the event lacks the language', () {
      final session = GroupEventLiveSession(preferredLanguage: 'bo')
        ..settleLanguage(['en', 'zh']);
      expect(session.liveLanguage, 'en');
    });

    test('a failed refresh keeps the languages last known', () {
      final session =
          GroupEventLiveSession(preferredLanguage: 'bo')
            ..settleLanguage(['en'])
            ..settleLanguage(null);
      expect(session.streamLanguages, ['en']);
      expect(session.liveLanguage, 'en');
    });
  });

  group('GroupEventLiveSession.status', () {
    test('loading until the event comes, failed on an error', () {
      final session = GroupEventLiveSession(preferredLanguage: 'en');
      expect(
        session.status(const AsyncLoading(), languagesLoading: false, now: now),
        GroupEventLiveStatus.loading,
      );
      expect(
        session.status(
          AsyncError(Exception('x'), StackTrace.empty),
          languagesLoading: false,
          now: now,
        ),
        GroupEventLiveStatus.failed,
      );
    });

    test('live while the event has a stream and has not ended', () {
      final session = GroupEventLiveSession(preferredLanguage: 'en');
      final status = session.status(
        _found(
          _event(
            youtube: [_link(live)],
            start: now.subtract(const Duration(hours: 1)),
          ),
        ),
        languagesLoading: false,
        now: now,
      );
      expect(status, GroupEventLiveStatus.live);
      expect(session.liveStreams, {'en': live});
    });

    test('none once the event is over, unless its stream was seen', () {
      final ended = _event(
        youtube: [_link(live)],
        start: now.subtract(const Duration(hours: 3)),
        end: now.subtract(const Duration(hours: 1)),
      );
      expect(
        GroupEventLiveSession(
          preferredLanguage: 'en',
        ).status(_found(ended), languagesLoading: false, now: now),
        GroupEventLiveStatus.none,
      );

      final session = GroupEventLiveSession(preferredLanguage: 'en')
        ..liveStreams['en'] = live;
      expect(
        session.status(_found(ended), languagesLoading: false, now: now),
        GroupEventLiveStatus.live,
      );
    });

    test('stays live through a failed refresh once a stream was seen', () {
      final session = GroupEventLiveSession(preferredLanguage: 'en')
        ..liveStreams['en'] = live;
      expect(
        session.status(
          AsyncError(Exception('x'), StackTrace.empty),
          languagesLoading: false,
          now: now,
        ),
        GroupEventLiveStatus.live,
      );
    });

    test('no stream here waits for the languages while they load', () {
      final session = GroupEventLiveSession(preferredLanguage: 'bo');
      expect(
        session.status(_found(_event()), languagesLoading: true, now: now),
        GroupEventLiveStatus.loading,
      );
    });

    test('drops a stream seen in a language the event does not have', () {
      final session =
          GroupEventLiveSession(preferredLanguage: 'en')
            ..liveStreams['bo'] = live
            ..settleLanguage(['en']);
      expect(
        session.status(_found(_event()), languagesLoading: false, now: now),
        GroupEventLiveStatus.none,
      );
      expect(session.liveStreams, isEmpty);
    });
  });

  test('replays leave out the streams live now, in display order', () {
    final session = GroupEventLiveSession(preferredLanguage: 'en')
      ..liveStreams['en'] = live;
    final replays = session.replays(
      _event(youtube: [_link(live, order: 2), _link(older, order: 1)]),
    );
    expect(replays.map((r) => r.videoId), [older]);
    expect(replays.single.session, 1);
  });

  test('replays can keep the newest link, for a session that is over', () {
    final session = GroupEventLiveSession(preferredLanguage: 'en')
      ..liveStreams['en'] = live;
    final replays = session.replays(
      _event(youtube: [_link(live, order: 2), _link(older, order: 1)]),
      excludeLive: false,
    );
    expect(replays.map((r) => r.videoId), [older, live]);
  });

  test('knowsStream is false while loading or failed', () {
    expect(
      GroupEventLiveSession.knowsStream(GroupEventLiveStatus.loading),
      isFalse,
    );
    expect(
      GroupEventLiveSession.knowsStream(GroupEventLiveStatus.failed),
      isFalse,
    );
    expect(
      GroupEventLiveSession.knowsStream(GroupEventLiveStatus.live),
      isTrue,
    );
    expect(
      GroupEventLiveSession.knowsStream(GroupEventLiveStatus.none),
      isTrue,
    );
  });
}
