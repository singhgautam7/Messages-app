import '../../app/feature_ui.dart';
import '../../app/routes.dart';
import 'scheduled_page.dart';

/// Picture messages, attachments, audio, scheduling, dictation.
final composeUi = FeatureUi(routes: [featurePage(Routes.scheduled, (_) => const ScheduledPage())]);
