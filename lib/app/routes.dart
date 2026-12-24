/// Every path in the app. Screens navigate with these only.
abstract final class Routes {
  static const home = '/';
  static const chatPattern = '/chat/:id';
  static const newMessage = '/new';
  static const timings = '/timings';
  static const settings = '/settings';
  static const settingsPagePattern = '/settings/page/:page';

  static const search = '/search';
  static const drafts = '/drafts';
  static const scheduled = '/scheduled';
  static const starred = '/starred';
  static const archived = '/archived';
  static const spam = '/spam';
  static const blocked = '/blocked';
  static const bin = '/bin';
  static const analytics = '/analytics';
  static const permissions = '/permissions';
  static const faq = '/faq';
  static const about = '/about';
  static const feedback = '/feedback';

  /// [reportFrom] is the chat a masked message comes from.
  static const report = '/report';
  static String reportFrom(int chatId) => '/report?chat=$chatId';
  static const backup = '/backup';
  static const licences = '/licences';
  static const rules = '/rules';
  static const checkNotifications = '/notifications/check';
  static const closedDeliveries = '/deliveries/closed';
  static const hiddenMoney = '/money/hidden';
  static const senderRules = '/sorting/senders';
  static const movedMessages = '/sorting/moved';

  /// [highlight] is a settings key to scroll to and mark.
  static String settingsPage(String page, {String? highlight}) => Uri(
    path: '/settings/page/${Uri.encodeComponent(page)}',
    queryParameters: highlight == null ? null : {'key': highlight},
  ).toString();

  /// [messageId] opens the chat scrolled to that message.
  static String chat(int id, {int? messageId}) => messageId == null ? '/chat/$id' : '/chat/$id?message=$messageId';
}
