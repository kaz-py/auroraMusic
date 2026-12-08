import 'package:flutter/material.dart';

import 'package:aurora_music/app/app_controller.dart';
import 'package:aurora_music/features/friends/application/friends_service.dart';
import 'package:aurora_music/features/jam/application/jam_controller.dart';

/// State and callbacks the friends page hands to the current theme.
///
/// `FriendsPage` keeps the search, tab and chat-selection state; the theme
/// decides the layout.
class FriendsPageData {
  const FriendsPageData({
    required this.friends,
    required this.controller,
    required this.openChat,
    required this.peer,
    required this.tab,
    required this.onTab,
    required this.query,
    required this.onQuery,
    required this.results,
    required this.searching,
    required this.act,
    this.jam,
    this.onJoinJam,
    this.onSettings,
  });

  /// Friends service (list, requests, relations, actions).
  final FriendsService friends;
  final AppController controller;

  /// Id of the friend whose chat is open; null shows the list.
  final ValueNotifier<String?> openChat;

  /// The friend whose chat is open, if any.
  final FriendUser? peer;

  /// Selected list tab: 0 friends, 1 requests, 2 chats.
  final int tab;
  final ValueChanged<int> onTab;

  /// People search field, its change handler and the current results.
  final TextEditingController query;
  final ValueChanged<String> onQuery;
  final List<FriendUser> results;
  final bool searching;

  /// Runs a service action and shows its error, if any.
  final Future<void> Function(Future<String?> Function() run) act;
  final JamController? jam;
  final Future<void> Function(String code)? onJoinJam;
  final VoidCallback? onSettings;

  bool get signedIn => friends.signedIn;
}
