import 'dart:async';

import 'package:flutter_pecha/core/storage/preferences_service.dart';
import 'package:flutter_pecha/core/storage/storage_keys.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The text the Live tab's recitation was last on, kept on the phone so the
/// Chapters list has a text between sessions. Null until a session has been
/// followed once.
class LiveLastTextIdNotifier extends StateNotifier<String?> {
  LiveLastTextIdNotifier()
    : super(
        _clean(
          SharedPreferencesService.instance.getSync<String>(
            StorageKeys.liveLastTextId,
          ),
        ),
      ) {
    unawaited(_load());
  }

  /// Set once a text is remembered, so a late read cannot undo it.
  bool _changed = false;

  static String? _clean(String? value) {
    final id = value?.trim();
    return id == null || id.isEmpty ? null : id;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _changed) return;
      state = _clean(prefs.getString(StorageKeys.liveLastTextId));
    } catch (_) {
      // No preferences (tests, a failed plugin): nothing remembered.
    }
  }

  Future<void> remember(String textId) async {
    final id = _clean(textId);
    if (id == null) return;
    _changed = true;
    if (state == id) return;
    state = id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(StorageKeys.liveLastTextId, id);
    } catch (_) {
      // Remembered for this run only.
    }
  }
}

final liveLastTextIdProvider =
    StateNotifierProvider<LiveLastTextIdNotifier, String?>(
      (ref) => LiveLastTextIdNotifier(),
    );
