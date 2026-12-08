import 'package:flutter_riverpod/legacy.dart';

import 'package:aurora_music/features/account/data/account_service.dart';
import 'package:aurora_music/features/friends/data/friends_data.dart';
import 'package:aurora_music/features/friends/application/friends_service.dart';

/// Friends, bound to the session of [accountServiceProvider].
final friendsServiceProvider = ChangeNotifierProvider<FriendsService>((ref) {
  final account = ref.read(accountServiceProvider);
  return FriendsService(
    auth: account,
    currentUid: () => account.profile?.id,
    dataFor: (uid) =>
        account.api == null ? null : CloudFriendsData(account.api!),
    avatarUrl: account.avatarUrlFor,
  );
});
