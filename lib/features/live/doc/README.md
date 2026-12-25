# Live Feature

> **LLM context doc**: read this before changing anything under `lib/features/live/`.

## Purpose

The **Live** bottom-nav tab of a community app (on for Taklung). It streams one
fixed event, `BRAND_LIVE_EVENT_ID`, and shows the text being recited under the
video:

- **Live text**: the reader on the operator's text, following their place.
- **Chapters**: that text's table of contents. A chapter opens the text there
  to read freely.
- **Recordings** (in Live text's place while nothing is live): the event's
  past sessions, newest first. A tap plays one in the player.

The tab shows only with `BRAND_FEATURE_LIVE` on and an event set
(`Brand.showsLive`). Someone signed out, or a guest, gets a sign-in prompt: the
stream and the live socket need an account.

## Architecture

```
live/
├── presentation/
│   ├── screens/live_screen.dart        # LiveScreen, liveView()
│   ├── widgets/live_text_tab.dart      # reader following the operator
│   ├── widgets/live_chapters_tab.dart  # outline list → free reader
│   ├── widgets/live_recordings_tab.dart
│   ├── widgets/live_message.dart       # centred note + button
│   └── providers/live_providers.dart   # liveLastTextIdProvider
└── doc/README.md
```

There is no data layer of its own. Everything comes from other features:

| Need | From |
|------|------|
| Event, its streams per language | `groupEventInLanguageProvider`, `groupEventStreamLanguagesProvider`, `groupEventAllLanguagesProvider` (group_profile) |
| Live / ended rules, recordings | `GroupEventLiveSession` (group_profile utils), shared with the collection live screen |
| Player, media switch, language menu | `GroupEventLiveHeader`, `GroupEventLiveBar`, `GroupEventMediaToggle`, `GroupEventLanguageDropdown` |
| Live position | `recitationLiveProvider(eventId)` (recitation) |
| Reader | `ReaderScreen`, embedded through `PlanEmbeddedController` / `PlanEmbeddedPanel` (plans) |
| Table of contents | `readerOutlineProvider(textId)` (reader) |

## Rules

- **Live or not**: the newest YouTube link stays the event's stream after a
  session, so a stream alone isn't live. `liveView()` counts it live when its
  link is labelled live, the recitation has a position, or the event has daily
  hours and is inside them now (without hours an event counts as on for its
  whole span, which would make a long-running event always live).
- **Live text** opens with `NavigationContext(eventId: …)` and
  `isOnlineAttendee: false`, so the reader follows. The reader follows within
  one text only: when the operator's `textId` changes, the tab opens the new
  text while the user follows. Paused, it waits until they tap Follow live.
  The reader's close button leaves a note with Follow live.
- **Chapters** opens readers **without** an event ID, so free reading never
  follows and never changes the shared follow mode. Its close button returns to
  the list. Between sessions, the list uses the last text seen
  (`StorageKeys.liveLastTextId`).
- Both tabs stay mounted (`IndexedStack`), so each keeps its place.
- A reader panel (commentary, versions) in the visible tab switches the player
  to audio, as on the collection live screen.

## Don't

- Don't put the event ID anywhere but `brand.json` (`Brand.liveEventId`).
- Don't give the Chapters reader the event ID.
- Don't copy the live-status rules: extend `GroupEventLiveSession`.
