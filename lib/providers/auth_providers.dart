import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Provides a stream of Firebase Auth user changes.
final authStateProvider = StreamProvider<User?>((ref) {
  return FirebaseAuth.instance.authStateChanges();
});

/// Notifier class to manage ThemeMode.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  void toggleTheme() {
    state = state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
  }
}

/// Provides the current application theme mode.
final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(() {
  return ThemeModeNotifier();
});

/// User-selectable in-app text size presets.
/// `auto` follows the phone's Display/Font Size setting safely clamped to
/// prevent overflows on high system scales.
enum AppTextSize {
  auto('auto', 'Auto', null),
  compact('compact', 'Small', 0.90),
  normal('normal', 'Normal', 1.0),
  large('large', 'Large', 1.12),
  extraLarge('extraLarge', 'XL', 1.22);

  final String key;
  final String label;
  final double? scaleFactor;

  const AppTextSize(this.key, this.label, this.scaleFactor);

  static AppTextSize fromKey(String? key) {
    for (final size in AppTextSize.values) {
      if (size.key == key) return size;
    }
    return AppTextSize.auto;
  }
}

/// Immediate local override so changing Text Size updates instantly offline.
class TextSizeNotifier extends Notifier<AppTextSize?> {
  @override
  AppTextSize? build() => null;

  void setTextSize(AppTextSize size) {
    state = size;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
    FirebaseFirestore.instance.collection('users').doc(uid).set({
      'textSize': size.key,
    }, SetOptions(merge: true)).catchError((e) {
      debugPrint('Failed to save textSize preference: $e');
    });
  }
}

final textSizeOverrideProvider =
    NotifierProvider<TextSizeNotifier, AppTextSize?>(() => TextSizeNotifier());

/// Effective text size combining immediate local selection with saved profile.
final appTextSizeProvider = Provider<AppTextSize>((ref) {
  final override = ref.watch(textSizeOverrideProvider);
  if (override != null) return override;
  final profile = ref.watch(userProfileProvider).value;
  return AppTextSize.fromKey(profile?['textSize'] as String?);
});

/// Streams the operator profile document containing settings (like onboarding completed).
final userProfileProvider = StreamProvider<Map<String, dynamic>?>((ref) {
  final authState = ref.watch(authStateProvider);
  final user = authState.value;
  final uid = user?.uid ?? 'anonymous';
  
  return FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((snap) => snap.data());
});
