import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../compose/scheduled_page.dart';
import '../library/bin_page.dart';
import '../library/drafts_page.dart';
import '../library/lists.dart';
import '../library/page.dart';
import 'home_tab.dart';

/// The line above a folder's list, where the count line is for a category, and the page "Manage" opens.
(String, String) folderLine(HomeTab tab, Object? binDays) => switch (tab) {
  HomeTab.archived => ('Archived chats', Routes.archived),
  HomeTab.drafts => ('Messages not sent yet', Routes.drafts),
  HomeTab.scheduled => ('Messages waiting to be sent', Routes.scheduled),
  HomeTab.starred => ('Messages you starred', Routes.starred),
  HomeTab.bin => (
    switch (binDays) {
      0 => 'The recycle bin is off',
      final int n => 'Deleted messages are kept for $n days',
      _ => 'Deleted messages',
    },
    Routes.bin,
  ),
  _ => throw ArgumentError.value(tab),
};

/// A folder's list as one sliver: the rows and empty states of its own page. Read only while it is in the tree.
Widget folderSliver(HomeTab tab, {required DateTime Function() now}) {
  Widget paged<T>(
    Future<Fetched<T>> Function(WidgetRef, String?, int) fetch,
    List<Widget> Function(BuildContext, WidgetRef, Paged<T>) slivers,
  ) => PagedBuilder<T>(
    key: ValueKey(tab),
    fetch: fetch,
    builder: (context, ref, list) => SliverMainAxisGroup(slivers: slivers(context, ref, list)),
  );

  return switch (tab) {
    HomeTab.archived => paged<ChatRow>(fetchArchived, archivedSlivers),
    HomeTab.drafts => paged<ChatRow>(fetchDrafts, draftSlivers),
    HomeTab.scheduled => ScheduledSlivers(key: ValueKey(tab), now: now),
    HomeTab.starred => paged<Found>(fetchStarred, starredSlivers),
    HomeTab.bin => paged<BinRow>(
      fetchBin,
      (context, ref, list) => binSlivers(
        context,
        ref,
        list,
        onTap: (r) => binAsk(context, ref, list, r),
        onLongPress: (r) => binAsk(context, ref, list, r),
      ),
    ),
    _ => throw ArgumentError.value(tab),
  };
}
