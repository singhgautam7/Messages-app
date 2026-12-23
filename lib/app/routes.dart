/// Every path in the app. Screens navigate with these only.
abstract final class Routes {
  static const home = '/';
  static const chatPattern = '/chat/:id';
  static const newMessage = '/new';
  static const timings = '/timings';
  static const settings = '/settings';
  static const settingsPagePattern = '/settings/page/:page';
  static const settingsSoonPattern = '/settings/soon/:key';

  /// [highlight] is a settings key to scroll to and mark.
  static String settingsPage(String page, {String? highlight}) => Uri(
    path: '/settings/page/${Uri.encodeComponent(page)}',
    queryParameters: highlight == null ? null : {'key': highlight},
  ).toString();

  /// [messageId] opens the chat scrolled to that message.
  static String chat(int id, {int? messageId}) => messageId == null ? '/chat/$id' : '/chat/$id?message=$messageId';

  /// The page of a row whose screen is not built yet.
  static String settingsSoon(String key) => '/settings/soon/$key';
}
