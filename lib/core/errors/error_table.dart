/// Every error the app shows. Ids are the rows of the study's `07_error_catalogue.md` in order
/// (specs/channel-api.md). Words are copied from it, and `ErrorWords.kt` must match them.
library;

/// What an error's button does. The screen that shows the error carries it out.
enum ErrorFix {
  none,
  setDefault,
  allow,
  turnOn,
  choosePhoto,
  allowAlarms,
  notificationSettings,
  channelSettings,
  simSettings,
  openSettings,
  retry,
  sendOtherSim,
  chooseSim,
  pickSim,
  howToAllow,
  editNumber,
  edit,
  dataSettings,
  sendTextOnly,
  chooseSmallerFile,
  delete,
  storageSettings,
  restartPhone,
  restoreBackup,
  tryAgain,
  chooseFile,
  playStore,
  details,
  sendNow,
  appSettings,
  sendAgain,
}

class AppError {
  const AppError(this.id, this.message, this.button, this.fix);
  final String id;
  final String message;

  /// Null when there is nothing to press.
  final String? button;
  final ErrorFix fix;
}

class _E {
  const _E(this.message, [this.button, this.fix = ErrorFix.none, this.slots = const []]);
  final String message;
  final String? button;
  final ErrorFix fix;

  /// Example words in [message] that `Result.args` replace, in order.
  final List<String> slots;
}

const _missed = _E('A scheduled message wasn\'t sent on time.', 'Send now', ErrorFix.sendNow);

const _table = <_E>[
  // A. Role, permissions, settings.
  _E('Set Messages as your SMS app to use it.', 'Set as default', ErrorFix.setDefault),
  _E('Messages is no longer your SMS app. Nothing is sent or received here.', 'Set as default', ErrorFix.setDefault),
  _E("Messages can't access SMS.", 'Allow', ErrorFix.allow),
  _E('Allow contacts to see names.', 'Allow', ErrorFix.allow),
  _E("Notifications are off. You won't be told about new messages.", 'Turn on', ErrorFix.turnOn),
  _E('Allow the microphone to record a voice message.', 'Allow', ErrorFix.allow),
  _E('Allow the camera to take a photo.', 'Allow', ErrorFix.allow),
  _E('No camera app found.', 'Choose a photo', ErrorFix.choosePhoto),
  _E('Scheduled messages may be late.', 'Allow alarms', ErrorFix.allowAlarms),
  // "Same" as E-05 in the catalogue.
  _E("Notifications are off. You won't be told about new messages.", 'Turn on', ErrorFix.notificationSettings),
  _E('OTP notifications are off.', 'Turn on', ErrorFix.channelSettings, ['OTP']),
  // B. SIM, network, limits.
  _E('No SIM. You can read messages but not send.', 'SIM settings', ErrorFix.simSettings),
  _E('Unlock your SIM to send.', 'SIM settings', ErrorFix.simSettings),
  _E('Airplane mode is on.', 'Open settings', ErrorFix.openSettings),
  _E('Not sent. No signal.', 'Retry', ErrorFix.retry),
  _E("The SIM for this message isn't in the phone.", 'Send with other SIM', ErrorFix.sendOtherSim),
  _E("This chat is set to use SIM 2, which isn't available.", 'Choose SIM', ErrorFix.chooseSim, ['SIM 2']),
  _E('Which SIM?', null, ErrorFix.pickSim),
  _E('Too many messages at once. The rest will go shortly.', 'Retry now', ErrorFix.retry),
  _E('Your network refused the message. You may have reached a daily limit or need a recharge.', 'Retry', ErrorFix.retry),
  _E("Not sent. Sending to this paid number wasn't confirmed.", 'Retry', ErrorFix.retry),
  _E('Your phone blocks this app from paid short numbers.', 'How to allow', ErrorFix.howToAllow),
  // C. Failed SMS send.
  _E("Not sent. The phone's radio is off.", 'Retry', ErrorFix.retry),
  _E('Not sent. No signal.', 'Retry', ErrorFix.retry),
  _E('Not sent. The phone was busy.', 'Retry', ErrorFix.retry),
  _E('Your network refused the message. Check your balance or plan.', 'Retry', ErrorFix.retry),
  _E('Not sent. Check the number.', 'Edit number', ErrorFix.editNumber),
  _E("This message couldn't be sent as written.", 'Edit', ErrorFix.edit),
  _E('Your SIM only allows approved numbers.', 'SIM settings', ErrorFix.simSettings),
  _E("Not sent. There's a problem with the SIM.", 'SIM settings', ErrorFix.simSettings),
  _E("This phone didn't allow the message.", 'Retry', ErrorFix.retry),
  _E('Sending was cancelled.', 'Retry', ErrorFix.retry),
  _E('Not sent.', 'Retry', ErrorFix.retry),
  _E('Only part of this message was sent.', 'Retry', ErrorFix.retry),
  _E("We couldn't confirm this was sent.", 'Send again', ErrorFix.sendAgain),
  _E('Not delivered'),
  // D. MMS.
  _E('Turn on mobile data to send/get this.', 'Data settings', ErrorFix.dataSettings, ['send/get']),
  _E('No mobile internet.', 'Retry', ErrorFix.retry, ['No mobile internet.']),
  _E('Picture message not sent.', 'Retry', ErrorFix.retry, ['Picture message not sent.']),
  _E("Your network doesn't allow picture messages.", 'Send text only', ErrorFix.sendTextOnly),
  _E("Phone isn't ready for picture messages.", 'Retry', ErrorFix.retry),
  _E("The SIM for this message isn't in the phone.", 'Send with other SIM', ErrorFix.sendOtherSim),
  _E('File too big. Your network allows up to 300 KB.', 'Choose a smaller file', ErrorFix.chooseSmallerFile, ['300 KB']),
  _E("Your network didn't accept this message.", 'Retry', ErrorFix.retry),
  _E('This picture message has expired. Ask them to send it again.', 'Delete', ErrorFix.delete),
  _E("This message couldn't be opened.", 'Retry', ErrorFix.retry),
  _E('Free up space to download.', 'Storage settings', ErrorFix.storageSettings),
  // E. Storage, database, files, timing.
  _E('Phone storage is full. New messages may not arrive.', 'Free up space', ErrorFix.storageSettings),
  _E("Couldn't save a message. Free up space.", 'Free up space', ErrorFix.storageSettings),
  _E('Messages had to rebuild its data. Your texts are safe.', 'Restore backup', ErrorFix.restoreBackup),
  _E("The phone's message store has a problem.", 'Restart phone', ErrorFix.restartPhone),
  _E("82 messages couldn't be restored.", 'Try again', ErrorFix.tryAgain, ['82']),
  _E("This file can't be read.", 'Choose another file', ErrorFix.chooseFile),
  _E('Update Messages to restore this backup.', 'Open Play Store', ErrorFix.playStore),
  _E('Wrong password.', 'Try again', ErrorFix.tryAgain),
  _E("Couldn't open that file.", 'Choose again', ErrorFix.chooseFile, ["Couldn't open that file."]),
  _E('Restored 9,980 of 10,000.', 'See details', ErrorFix.details, ['9,980', '10,000']),
  _missed,
  _E('Your phone may delay scheduled messages.', 'Fix', ErrorFix.appSettings),
  _missed,
  _E("We couldn't confirm this was sent.", 'Send again', ErrorFix.sendAgain),
  // Locked after restart: the app shows nothing.
  _E(''),
];

/// How many ids there are: `E-01` to `E-62`.
final errorCount = _table.length;

String errorId(int n) => 'E-${n.toString().padLeft(2, '0')}';

/// The words for [id]. An id this version doesn't know reads as "Not sent." (E-33).
AppError errorFor(String? id, [List<String>? args]) {
  var n = int.tryParse(id != null && id.startsWith('E-') ? id.substring(2) : '') ?? 33;
  if (n < 1 || n > _table.length) n = 33;
  final e = _table[n - 1];
  var message = e.message;
  for (var i = 0; i < e.slots.length && i < (args?.length ?? 0); i++) {
    message = message.replaceFirst(e.slots[i], args![i]);
  }
  return AppError(errorId(n), message, e.button, e.fix);
}
