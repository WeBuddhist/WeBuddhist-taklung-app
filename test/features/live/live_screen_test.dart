import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/group_profile/domain/entities/group_event.dart';
import 'package:flutter_pecha/features/group_profile/presentation/utils/group_event_live_session.dart';
import 'package:flutter_pecha/features/live/presentation/screens/live_screen.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_chapters_tab.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_recordings_tab.dart';
import 'package:flutter_pecha/features/live/presentation/widgets/live_text_tab.dart';
import 'package:flutter_pecha/features/plans/data/models/plan_video_model.dart';
import 'package:flutter_pecha/features/plans/presentation/utils/event_replays.dart';
import 'package:flutter_pecha/features/plans/presentation/widgets/plan_navigation/plan_embedded_host.dart';
import 'package:flutter_pecha/features/reader/presentation/providers/reader_secondary_content_provider.dart';
import 'package:flutter_pecha/features/recitation/data/models/recitation_live_position.dart';
import 'package:flutter_pecha/features/recitation/presentation/providers/recitation_live_notifier.dart';
import 'package:flutter_pecha/features/texts/data/models/text/text_outline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A live room the test moves by hand. It has no token, so it never opens
/// a socket.
class _Live extends RecitationLiveNotifier {
  _Live()
    : super(
        eventId: 'e1',
        getToken: () async => null,
        restBaseUrl: 'https://example.com',
        observeLifecycle: false,
      );

  void moveTo(String textId, String segmentId, {int revision = 1}) {
    state = state.copyWith(
      position: RecitationLivePosition(
        eventId: 'e1',
        textId: textId,
        segmentId: segmentId,
        revision: revision,
      ),
    );
  }
}

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

EventReplay _recording(String videoId, int session) => EventReplay(
  video: PlanVideoModel(
    id: videoId,
    url: 'https://youtu.be/$videoId',
    videoId: videoId,
    title: 'Session $session',
    displayOrder: session,
  ),
  dayNumber: 1,
  session: session,
  videoId: videoId,
);

void main() {
  group('liveView', () {
    final now = DateTime(2026, 12, 25, 10);
    GroupEvent event({String? label}) => GroupEvent(
      id: 'e1',
      groupId: 'g1',
      isRecurring: true,
      youtube: [
        GroupEventLink(
          id: 'l1',
          type: 'youtube',
          url: 'https://youtu.be/aaaaaaaaaaa',
          label: label,
        ),
      ],
    );

    test('a stream labelled live is live, its text first', () {
      final view = liveView(
        status: GroupEventLiveStatus.live,
        event: event(label: 'Live'),
        hasPosition: false,
        now: now,
      );
      expect(view.isLive, isTrue);
      expect(view.showsLiveText, isTrue);
    });

    test('a past session\'s link alone is a recording', () {
      final view = liveView(
        status: GroupEventLiveStatus.live,
        event: event(label: 'Day 3'),
        hasPosition: false,
        now: now,
      );
      expect(view.isLive, isFalse);
      expect(view.showsLiveText, isFalse);
    });

    test('live in the event\'s daily hours, not outside them', () {
      final daily = GroupEvent(
        id: 'e1',
        groupId: 'g1',
        isRecurring: true,
        startTime: '09:00',
        endTime: '11:00',
        youtube: event().youtube,
      );
      expect(
        liveView(
          status: GroupEventLiveStatus.live,
          event: daily,
          hasPosition: false,
          now: now,
        ).isLive,
        isTrue,
      );
      expect(
        liveView(
          status: GroupEventLiveStatus.live,
          event: daily,
          hasPosition: false,
          now: DateTime(2026, 12, 25, 12),
        ).isLive,
        isFalse,
      );
    });

    test('a recitation position makes it live', () {
      final view = liveView(
        status: GroupEventLiveStatus.live,
        event: event(),
        hasPosition: true,
        now: now,
      );
      expect(view.isLive, isTrue);
    });

    test('a position with no stream still shows the text', () {
      final view = liveView(
        status: GroupEventLiveStatus.none,
        event: null,
        hasPosition: true,
        now: now,
      );
      expect(view.isLive, isFalse);
      expect(view.showsLiveText, isTrue);
    });

    test('the text holds the first tab while the stream is looked for', () {
      final view = liveView(
        status: GroupEventLiveStatus.loading,
        event: null,
        hasPosition: false,
        now: now,
      );
      expect(view.showsLiveText, isTrue);
    });
  });

  testWidgets('signed out, the Live tab invites to sign in', (tester) async {
    await tester.pumpWidget(
      _app(
        const LiveScreen(eventId: 'e1'),
        overrides: [
          authProvider.overrideWith(
            (ref) => _Auth(const AuthState(isLoggedIn: false)),
          ),
        ],
      ),
    );
    expect(
      find.text('Sign in to watch the live session and follow its text.'),
      findsOneWidget,
    );
  });

  testWidgets('a guest is invited to sign in too', (tester) async {
    await tester.pumpWidget(
      _app(
        const LiveScreen(eventId: 'e1'),
        overrides: [
          authProvider.overrideWith(
            (ref) => _Auth(const AuthState(isLoggedIn: true, isGuest: true)),
          ),
        ],
      ),
    );
    expect(
      find.text('Sign in to watch the live session and follow its text.'),
      findsOneWidget,
    );
  });

  group('LiveTextTab', () {
    late _Live live;
    late PlanEmbeddedController controller;

    setUp(() {
      live = _Live();
      controller = PlanEmbeddedController();
    });

    Future<void> pumpTab(WidgetTester tester) async {
      await tester.pumpWidget(
        _app(
          LiveTextTab(eventId: 'e1', controller: controller),
          overrides: [recitationLiveProvider('e1').overrideWith((ref) => live)],
        ),
      );
      // Let the tokenless connect settle before moving the room.
      await tester.pump();
    }

    /// Takes the tree down without drawing the reader the controller opened.
    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    }

    testWidgets('waits for the session before the first position', (
      tester,
    ) async {
      await pumpTab(tester);
      expect(
        find.text('The text follows along here once the session starts.'),
        findsOneWidget,
      );
      expect(controller.isOpen, isFalse);
      await leave(tester);
    });

    testWidgets('opens the operator\'s text following the event', (
      tester,
    ) async {
      await pumpTab(tester);
      live.moveTo('t1', 's1');

      expect(controller.item?.textId, 't1');
      expect(controller.navigationContext?.eventId, 'e1');
      expect(controller.navigationContext?.isLiveRecitation, isTrue);
      expect(controller.navigationContext?.targetSegmentId, 's1');
      await leave(tester);
    });

    testWidgets('moves to the operator\'s next text while following', (
      tester,
    ) async {
      await pumpTab(tester);
      live.moveTo('t1', 's1');
      live.moveTo('t2', 's9', revision: 2);

      expect(controller.item?.textId, 't2');
      expect(controller.navigationContext?.targetSegmentId, 's9');
      await leave(tester);
    });

    testWidgets('paused, it stays on the text until following again', (
      tester,
    ) async {
      await pumpTab(tester);
      live.moveTo('t1', 's1');
      live.pauseFollowing();
      live.moveTo('t2', 's9', revision: 2);
      expect(controller.item?.textId, 't1');

      live.resumeFollowing();
      expect(controller.item?.textId, 't2');
      await leave(tester);
    });
  });

  group('LiveChaptersTab', () {
    const outline = TextOutline(
      language: 'bo',
      sections: [
        TextOutlineSection(
          id: 'c1',
          depth: 0,
          titles: {'bo': 'Chapter one'},
          segmentId: 's1',
          number: 1,
          endNumber: 9,
        ),
        TextOutlineSection(
          id: 'c2',
          parentId: 'c1',
          depth: 1,
          titles: {'bo': 'Part two'},
          segmentId: 's5',
          number: 5,
          endNumber: 9,
        ),
      ],
    );

    testWidgets('without a text yet, says chapters come with a session', (
      tester,
    ) async {
      final controller = PlanEmbeddedController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _app(LiveChaptersTab(textId: null, controller: controller)),
      );
      expect(
        find.text('Chapters show here once a session has started.'),
        findsOneWidget,
      );
    });

    testWidgets('lists the chapters and opens one to read freely', (
      tester,
    ) async {
      final controller = PlanEmbeddedController();
      await tester.pumpWidget(
        _app(
          LiveChaptersTab(textId: 't1', controller: controller),
          overrides: [
            readerOutlineProvider('t1').overrideWith((ref) async => outline),
          ],
        ),
      );
      await tester.pump();

      expect(find.text('Chapter one'), findsOneWidget);
      expect(find.text('Part two'), findsOneWidget);

      await tester.tap(find.byKey(LiveChaptersTab.sectionKey('c2')));
      expect(controller.item?.textId, 't1');
      expect(controller.navigationContext?.targetSegmentId, 's5');
      // Free reading: not tied to the event, so it never follows.
      expect(controller.navigationContext?.eventId, isNull);
      expect(controller.navigationContext?.isLiveRecitation, isFalse);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });

    testWidgets('a text without a table of contents says so', (tester) async {
      final controller = PlanEmbeddedController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _app(
          LiveChaptersTab(textId: 't1', controller: controller),
          overrides: [
            readerOutlineProvider('t1').overrideWith(
              (ref) async => const TextOutline(language: 'bo', sections: []),
            ),
          ],
        ),
      );
      await tester.pump();
      expect(find.text('This text has no chapters to show.'), findsOneWidget);
    });
  });

  group('LiveRecordingsTab', () {
    testWidgets('lists the recordings and picks one', (tester) async {
      final newest = _recording('bbbbbbbbbbb', 2);
      final older = _recording('aaaaaaaaaaa', 1);
      EventReplay? picked;
      await tester.pumpWidget(
        _app(
          LiveRecordingsTab(
            recordings: [newest, older],
            selected: newest,
            onSelected: (recording) => picked = recording,
          ),
        ),
      );
      expect(find.text('Session 2'), findsOneWidget);
      expect(find.text('Session 1'), findsOneWidget);

      await tester.tap(find.byKey(LiveRecordingsTab.rowKey(older.videoId)));
      expect(picked, older);
    });

    testWidgets('none yet', (tester) async {
      await tester.pumpWidget(
        _app(
          LiveRecordingsTab(
            recordings: const [],
            selected: null,
            onSelected: (_) {},
          ),
        ),
      );
      expect(find.text('No recordings yet.'), findsOneWidget);
    });

    testWidgets('a failed load offers to try again', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        _app(
          LiveRecordingsTab(
            recordings: const [],
            selected: null,
            onSelected: (_) {},
            onRetry: () => retried = true,
          ),
        ),
      );
      expect(
        find.text('The live session couldn\'t be loaded.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
    });
  });
}
