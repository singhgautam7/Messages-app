import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import '../../core/data/apis.dart';
import '../../shared/widgets/timed_snackbar.dart';
import 'analytics_page.dart';
import 'bin_page.dart';
import 'drafts_page.dart';
import 'lists.dart';
import 'search_page.dart';

/// Recycle bin, clean-up, search history, sender rules.
final libraryUi = FeatureUi(
  routes: [
    featurePage(Routes.search, (s) => SearchPage(starred: s.extra == 'starred')),
    featurePage(Routes.drafts, (_) => const DraftsPage()),
    featurePage(Routes.starred, (_) => const StarredPage()),
    featurePage(Routes.archived, (_) => const ArchivedPage()),
    featurePage(Routes.spam, (_) => const SpamPage()),
    featurePage(Routes.blocked, (_) => const BlockedContactsPage()),
    featurePage(Routes.bin, (_) => const BinPageView()),
    featurePage(Routes.senderRules, (_) => const SenderRulesPage()),
    featurePage(Routes.movedMessages, (_) => const MovedPage()),
    featurePage(Routes.analytics, (_) => const AnalyticsPage()),
  ],
  settingScreens: const {
    'sorting.senderRules': Routes.senderRules,
    'sorting.moved': Routes.movedMessages,
    'cleanup.blocked': Routes.blocked,
  },
  settingActions: {
    'sorting.again': (context, ref) async {
      await ref.read(chatsApiProvider).sortAgain();
      if (context.mounted) showMsgSnackBar(context, 'Sorting all messages again');
    },
  },
);
