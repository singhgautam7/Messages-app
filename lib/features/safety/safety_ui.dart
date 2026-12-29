import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import 'about_page.dart';
import 'backup_page.dart';
import 'faq_page.dart';
import 'feedback_page.dart';
import 'permissions_page.dart';
import 'report_page.dart';

/// Backup, app lock, reports.
final safetyUi = FeatureUi(
  routes: [
    featurePage(Routes.permissions, (_) => const PermissionsPage()),
    featurePage(Routes.faq, (_) => const FaqPage()),
    featurePage(Routes.about, (_) => const AboutPage()),
    featurePage(whatsNewPath, (_) => const TextPage(title: "What's new", asset: changelogAsset)),
    featurePage(privacyPath, (_) => const TextPage(title: 'Privacy policy', asset: 'assets/legal/privacy.md')),
    featurePage(termsPath, (_) => const TextPage(title: 'Terms of use', asset: 'assets/legal/terms.md')),
    featurePage(Routes.licences, (_) => const TextPage(title: 'Licences', asset: 'assets/legal/licences.md')),
    featurePage(Routes.feedback, (_) => const FeedbackPage()),
    featurePage(Routes.report, (s) => ReportPage(chatId: int.tryParse(s.uri.queryParameters['chat'] ?? ''))),
    featurePage(Routes.backup, (_) => const BackupPage()),
  ],
  settingActions: {'backup.restore': pickBackup},
);
