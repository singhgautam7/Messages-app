import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../app/transitions.dart';
import '../../core/channel/api.g.dart';
import '../../core/channel/compose.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/contact_photo.dart';
import '../../core/data/events.dart';
import '../../core/errors/error_table.dart';
import '../../core/format/format.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_app_bar.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_menu.dart';
import '../../shared/widgets/timed_snackbar.dart';
import '../compose/compose_api.dart';
import '../compose/schedule_sheet.dart';
import '../library/actions.dart' show moveTo;
import 'chat_pages.dart';
import 'widgets/attachments.dart';
import 'widgets/chat_sheets.dart';
import 'widgets/compose_controller.dart';
import 'widgets/tray.dart';
import 'widgets/chat_header.dart';
import 'widgets/chat_tokens.dart';
import 'widgets/composer.dart';
import 'widgets/links.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_list.dart';
import 'widgets/problem_card.dart';
import 'widgets/select_text_page.dart';
import 'widgets/share_contact_sheet.dart';
import 'widgets/sheets.dart';
import 'widgets/thread_controller.dart';

/// Typing must stop this long before the draft is saved.
const draftDelay = Duration(milliseconds: 500);

/// Attachments being forwarded, until the chat they go to takes them.
final forwardFilesProvider = StateProvider<List<ComposeFile>>((ref) => const []);

/// One chat. [messageId] opens it scrolled to that message.
class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({required this.chatId, this.messageId, this.text, super.key});
  final int chatId;
  final int? messageId;

  /// From a share or a link. Fills the composer and is never sent by itself.
  final String? text;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> with WidgetsBindingObserver implements BubbleActions {
  /// The chat pages on the stack, the one on top last.
  static final _open = <_ChatPageState>[];

  /// So a failed send in the chat on screen posts no notification.
  void _tellOnScreen() => unawaited(_send.onScreen(_open.lastOrNull?.widget.chatId ?? 0).catchError((_) {}));

  final _opened = Stopwatch()..start();
  late final ThreadApi _thread = ref.read(threadApiProvider);
  late final SendApi _send = ref.read(sendApiProvider);
  late final SystemApi _system = ref.read(systemApiProvider);
  late final ChatsApi _chats = ref.read(chatsApiProvider);
  late final _list = ThreadController(_thread, widget.chatId, widget.messageId);
  late final ComposeApi _media = ref.read(composeApiProvider);
  late final _compose = ComposeController(_media, subId: () => _subId ?? -1);

  List<ComposeScheduled> _scheduled = [];

  /// Message ids ticked, while selecting.
  Set<int>? _selected;

  /// Search in chat: null when closed. Hits are newest first.
  TextEditingController? _search;
  List<int> _hits = [];
  int _hit = 0, _hitTotal = 0, _searchAsked = 0;
  bool _starredOnly = false;
  int? _highlight;

  final _field = TextEditingController();
  final _scroll = ScrollController();
  final _fieldKey = GlobalKey();
  final _fieldFocus = FocusNode();
  final _random = Random.secure();
  StreamSubscription<EngineEvent>? _events;
  Timer? _draft, _count;

  /// The draft the engine has.
  String _saved = '';
  bool _draftLoaded = false;

  /// The draft the chat opened with, while it is untouched: its text and when it was saved.
  ({String text, int ms})? _draftAsSaved;

  List<Sim> _sims = [];

  /// A SIM chosen here, over what the chat would use.
  int? _picked;
  PartCount? _parts;

  /// Set while a send is in flight, so a second tap does nothing.
  String? _clientId;
  ValueNotifier<MessageRow>? _lift;
  bool _jump = false, _marked = false, _unread = false;

  final _pointers = <int, Offset>{};
  double _pinchFrom = 0;
  int _sizeFrom = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _field.addListener(_typed);
    _scroll.addListener(_scrolled);
    _list.addListener(_listChanged);
    _list.onIncoming = _incoming;
    _events = ref.read(engineEventsProvider).listen(_event);
    _compose.addListener(_redraw);
    _list.open();
    _loadSims();
    _loadScheduled();
    _takeHandedOver();
    _open.add(this);
    _tellOnScreen();
  }

  void _redraw() => setState(() {});

  /// What a share or a forward brought along.
  Future<void> _takeHandedOver() async {
    await Future<void>.value();
    if (!mounted) return;
    final forwarded = ref.read(forwardFilesProvider);
    if (forwarded.isNotEmpty) {
      ref.read(forwardFilesProvider.notifier).state = const [];
      await _compose.addFiles(forwarded);
    }
    if (widget.text != null) await _compose.take(() => _media.takeShared(_subId ?? -1));
  }

  Future<void> _loadScheduled() async {
    final rows = await _media.scheduled(widget.chatId);
    if (!mounted) return;
    final bottom = _atBottom;
    setState(() => _scheduled = rows);
    // It sits under the newest message, so the list has to move to show it.
    if (bottom && rows.isNotEmpty) _toBottom();
  }

  @override
  void dispose() {
    _open.remove(this);
    _tellOnScreen();
    WidgetsBinding.instance.removeObserver(this);
    _saveDraft();
    _events?.cancel();
    _draft?.cancel();
    _count?.cancel();
    _compose.dispose();
    _search?.dispose();
    _field.dispose();
    _fieldFocus.dispose();
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _saveDraft();
    } else {
      if (_unread) _markRead();
      _loadSims();
      _list.loadInfo();
    }
  }

  // ── Data ──

  Future<void> _loadSims() async {
    final sims = await _send.sims();
    if (mounted) setState(() => _sims = sims);
  }

  void _listChanged() {
    final info = _list.info;
    if (info != null && !_draftLoaded) {
      _draftLoaded = true;
      _saved = info.draft ?? '';
      if (_saved.isNotEmpty) _draftAsSaved = (text: _saved, ms: info.draftMs);
      // A draft is never written over: the new text goes below it.
      final text = [_saved, widget.text ?? ''].where((t) => t.isNotEmpty).join('\n');
      if (_field.text.isEmpty && text.isNotEmpty) {
        _field.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
      }
    }
    if (_list.loaded && !_marked) {
      _marked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _system.addTiming('chat', _opened.elapsedMilliseconds);
        if (mounted) _markRead();
      });
    }
    setState(() {});
  }

  void _markRead() {
    _unread = false;
    _chats.setRead([widget.chatId], Chip.all, true);
  }

  void _incoming() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) {
      _markRead();
    } else {
      _unread = true;
    }
    if (!_atBottom) setState(() => _jump = true);
  }

  Future<void> _event(EngineEvent e) async {
    switch (e) {
      case ThreadEvent() when e.chatId == widget.chatId:
        final bottom = _atBottom;
        await _list.changed(e.messageIds);
        if (bottom) _toBottom(glide: true);
      case ChatsEvent() when e.chatIds.isEmpty || e.chatIds.contains(widget.chatId):
        await _list.loadInfo();
      case StatusEvent():
        await _loadSims();
        await _list.loadInfo();
      case DataEvent() when e.what == 'scheduled':
        await _loadScheduled();
      default:
    }
  }

  bool get _atBottom =>
      _list.newerCursor == null &&
      (!_scroll.hasClients || _scroll.position.pixels - _scroll.position.minScrollExtent < MsgSpace.navClearance);

  void _scrolled() {
    if (_jump && _atBottom) setState(() => _jump = false);
  }

  /// [glide]: scrolls there, when it is near. A sent bubble is not glided to: its lift measures where it lands.
  void _toBottom({bool glide = false}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    final away = p.pixels - p.minScrollExtent;
    if (glide && away > 0.5 && away < 2 * p.viewportDimension && MsgMotion.levelOf(context) != MotionLevel.off) {
      _scroll.animateTo(p.minScrollExtent, duration: MsgMotion.reflow, curve: MsgMotion.standardCurve);
    } else {
      _scroll.jumpTo(p.minScrollExtent);
    }
  });

  Future<void> _showNewest() async {
    setState(() => _jump = false);
    if (_list.newerCursor != null) await _list.openNewest();
    _toBottom(glide: true);
  }

  // ── Draft and counter ──

  void _typed() {
    if (_draftAsSaved != null && _field.text != _draftAsSaved!.text) setState(() => _draftAsSaved = null);
    if (_field.text != _saved) {
      _draft?.cancel();
      _draft = Timer(draftDelay, _saveDraft);
    }
    _count?.cancel();
    _count = Timer(MsgMotion.fast, () async {
      final text = _field.text;
      final parts = text.isEmpty ? null : await _send.count(text);
      if (mounted && text == _field.text) setState(() => _parts = parts);
    });
  }

  void _saveDraft() {
    _draft?.cancel();
    if (!_draftLoaded || _field.text == _saved) return;
    _saved = _field.text;
    _thread.saveDraft(widget.chatId, _saved);
  }

  Widget _draftLine(({String text, int ms}) draft) {
    final today = DateUtils.isSameDay(now(), DateTime.fromMillisecondsSinceEpoch(draft.ms));
    final when = today ? formatClock(draft.ms, h24: _h24) : formatDate(draft.ms, now: now(), h24: _h24);
    return DraftLine(saved: 'Draft saved, $when', onDelete: _deleteDraft);
  }

  void _deleteDraft() {
    final draft = _draftAsSaved;
    if (draft == null) return;
    final chatId = widget.chatId;
    _draft?.cancel();
    _saved = '';
    _field.clear();
    _thread.saveDraft(chatId, '');
    showMsgSnackBar(
      context,
      'Draft deleted',
      actionLabel: 'Undo',
      onAction: () {
        if (!mounted) return unawaited(_thread.saveDraft(chatId, draft.text));
        _restore(draft.text);
        _saveDraft();
        if (_field.text == draft.text) setState(() => _draftAsSaved = draft);
      },
    );
  }

  ({String left, String? parts})? get _counter {
    final p = _parts;
    if (p == null || _field.text.isEmpty) return null;
    final show = switch (ref.watch(settingProvider('send.counter'))) {
      'always' => true,
      'never' => false,
      _ => p.parts > 1 || p.left <= ChatSize.nearLimit,
    };
    if (!show) return null;
    return (left: '${p.left} left', parts: p.parts > 1 ? '${p.parts} SMS' : null);
  }

  // ── SIM ──

  int? get _subId {
    final choice = _list.info?.sim;
    if (choice == null) return null;
    return _picked ??
        (choice.ask ? null : choice.subId) ??
        (_sims.length == 1 && choice.errorId == null ? _sims.first.subId : null);
  }

  int? _slotOf(int? subId) => _sims.where((s) => s.subId == subId).firstOrNull?.slot;

  Future<int?> _chooseSim() async {
    final choice = _list.info?.sim;
    if (choice == null || _sims.isEmpty) return null;
    var locked = choice.locked;
    final subId = await showMsgSheet<int>(
      context,
      builder: (_) => SimSheet(
        sims: _sims,
        selected: _subId,
        onSetNumber: (id, number) async {
          await _send.setSimNumber(id, number);
          await _loadSims();
          return _sims;
        },
        lastReceivedSlot: choice.lastReceivedSlot,
        locked: locked,
        onLock: (id) async {
          await _send.lockSim(widget.chatId, id);
          locked = id != null;
          await _list.loadInfo();
        },
      ),
    );
    if (subId != null && mounted) setState(() => _picked = subId);
    return subId;
  }

  // ── Sending ──

  String _newClientId() => '${now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';

  /// With attachments: the engine stores it and it shows with its event. On failure everything stays.
  Future<void> _sendPictures(String text, {ComposeFile? voice}) async {
    if (_clientId != null || !_canSend) return;
    if (voice == null && _compose.tooBig) return;
    _clientId = _newClientId();
    try {
      final sub = _subId ?? await _chooseSim();
      if (sub == null || !mounted) return;
      if (_list.newerCursor != null) await _list.openNewest();
      _draft?.cancel();
      final files = voice == null ? _compose.takeAll() : [voice];
      if (voice == null) {
        _saved = '';
        _field.clear();
      } else {
        _compose.discardVoice();
      }
      ComposeResult? result;
      try {
        result = await _media.send(_clientId!, widget.chatId, voice == null ? text : '', [for (final f in files) f.path], sub);
      } finally {
        if (result == null || !result.ok) {
          if (mounted) {
            if (voice == null) _restore(text);
            await _compose.addFiles(files);
          } else {
            _thread.saveDraft(widget.chatId, text);
          }
        }
      }
      if (!mounted) return;
      if (!result.ok) {
        showMsgSnackBar(context, errorFor(result.errorId, result.args).message, isError: true);
      } else if (result.id != null) {
        await _list.changed([result.id!]);
        _toBottom();
      }
    } finally {
      _clientId = null;
    }
  }

  Future<void> _sendText() async {
    if (_clientId != null || !_canSend) return;
    final text = _field.text;
    if (_compose.files.isNotEmpty) return _sendPictures(text);
    if (text.trim().isEmpty) return;
    // Taken before the first await: the second tap of a double tap stops here.
    _clientId = _newClientId();
    try {
      final sub = _subId ?? await _chooseSim();
      if (sub == null || !mounted) return;
      if (_list.newerCursor != null) await _list.openNewest();
      _draft?.cancel();
      _saved = '';
      _field.clear();
      final stand = _list.addPending(text, now().millisecondsSinceEpoch, _slotOf(sub));
      setState(() {
        _lift = stand;
        _jump = false;
        // A locked SIM that is missing is asked for each time.
        if (_list.info?.sim.errorId != null) _picked = null;
      });
      _toBottom();
      final chatId = widget.chatId;
      Result? result;
      try {
        result = await _send.send(_clientId!, chatId, text, sub);
      } finally {
        if (result == null || !result.ok) {
          if (mounted) {
            if (stand.value.id < 0) _list.drop(stand.value.id);
            _restore(text);
          } else {
            _thread.saveDraft(chatId, text);
          }
        }
      }
      if (result.ok) {
        await _list.confirm(stand, result.id);
        _toBottom();
      } else {
        _report(result);
      }
    } finally {
      _clientId = null;
    }
  }

  /// Typed text is never lost.
  void _restore(String text) {
    final now = _field.text;
    _field.text = now.isEmpty ? text : '$text\n$now';
    _field.selection = TextSelection.collapsed(offset: _field.text.length);
  }

  void _report(Result r) {
    if (!r.ok && mounted) showMsgSnackBar(context, errorFor(r.errorId, r.args).message, isError: true);
  }

  @override
  Future<void> cancelSend(MessageRow row) async {
    // The files are copied first: cancelling deletes the message.
    final files = row.mms ? await _media.takeBack(row.id) : const <ComposeFile>[];
    final r = await _send.cancel(row.id);
    if (!mounted) return;
    if (!r.ok) return _report(r);
    _list.drop(row.id);
    await _compose.addFiles(files);
    // The engine made it the draft. Anything typed since stays after it.
    _saved = row.text;
    _restore(row.text);
  }

  Future<void> _retry(MessageRow row, {bool otherSim = false}) async {
    final error = errorFor(row.errorId ?? (row.state == MessageState.notConfirmed ? 'E-35' : null));
    // These may already have gone, in part or whole.
    final warning = switch (error.id) {
      'E-34' => 'The other person may see part of it twice.',
      'E-35' || 'E-61' => 'The other person may get it twice.',
      _ => null,
    };
    if (warning != null) {
      final go = await showMsgSheet<bool>(context, builder: (_) => ResendSheet(message: error.message, warning: warning));
      if (go != true || !mounted) return;
    }
    final same = _sims.where((s) => s.slot == row.simSlot).firstOrNull?.subId;
    final sub = otherSim ? await _chooseSim() : (same ?? _subId ?? await _chooseSim());
    if (sub == null || !mounted) return;
    final r = await _send.retry(row.id, sub);
    if (!r.ok) return _report(r);
    await _list.changed([row.id]);
  }

  // ── Bubble actions ──

  @override
  DateTime now() => ref.read(chatNowProvider)();

  @override
  void errorButton(MessageRow row, AppError error) {
    switch (error.fix) {
      case ErrorFix.retry || ErrorFix.sendAgain:
        _retry(row);
      case ErrorFix.sendOtherSim || ErrorFix.chooseSim || ErrorFix.pickSim:
        _retry(row, otherSim: true);
      case ErrorFix.edit || ErrorFix.editNumber || ErrorFix.sendTextOnly:
        _restore(row.text);
      case ErrorFix.chooseSmallerFile || ErrorFix.chooseFile:
        _attach();
      default:
        _fix(error.fix);
    }
  }

  void _fix(ErrorFix fix) {
    final page = switch (fix) {
      ErrorFix.simSettings => SystemPage.sim,
      ErrorFix.openSettings => SystemPage.network,
      ErrorFix.dataSettings => SystemPage.data,
      ErrorFix.storageSettings => SystemPage.storage,
      ErrorFix.howToAllow || ErrorFix.appSettings || ErrorFix.allow => SystemPage.app,
      _ => null,
    };
    if (page != null) {
      _system.openPage(page, null);
    } else if (fix == ErrorFix.setDefault) {
      _system.requestRole();
    } else if (fix == ErrorFix.chooseSim) {
      _chooseSim();
    }
  }

  @override
  void copyCode(String code) => _system.copy(code, true);

  @override
  Future<void> download(MessageRow row) async => _report(await _thread.download(row.id));

  @override
  Future<String?> thumbnail(int messageId, int partId, int maxPx) => _thread.thumbnail(messageId, partId, maxPx);

  @override
  Future<void> link(MessageRow row, TextLink link) async {
    switch (link.kind) {
      case LinkKind.phone:
        _system.dial(link.value);
      case LinkKind.upi:
        _system.copy(link.value, false);
      case LinkKind.email:
        await _system.openLink(link.value);
      case LinkKind.web:
        final risky = row.scam || (_list.info?.blocked ?? false);
        if (risky && ref.read(settingProvider('privacy.confirmLinks')) == true) {
          final open = await showMsgSheet<bool>(context, builder: (_) => LinkSheet(url: link.value));
          if (open != true) return;
        }
        await _system.openLink(link.value);
    }
  }

  @override
  Future<void> holdLink(MessageRow row, TextLink link) async {
    final value = link.value.replaceFirst('mailto:', '');
    final open = switch (link.kind) {
      LinkKind.web => (Icons.open_in_browser_rounded, 'Open'),
      LinkKind.phone => (Icons.call_outlined, 'Call'),
      LinkKind.email => (Icons.mail_outline_rounded, 'Send email'),
      LinkKind.upi => null,
    };
    final choice = await showMsgSheet<String>(
      context,
      builder: (_) => ChoiceSheet<String>(
        title: value,
        items: [
          if (open != null) ('open', open.$1, open.$2),
          if (link.kind == LinkKind.phone) ...[
            ('message', Icons.chat_bubble_outline_rounded, 'Message'),
            ('contact', Icons.person_add_alt_outlined, 'Add to contacts'),
          ],
          ('copy', Icons.content_copy_rounded, link.kind == LinkKind.web ? 'Copy link' : 'Copy'),
          if (link.kind == LinkKind.web) ('share', Icons.share_outlined, 'Share'),
          ('select', Icons.text_fields_rounded, 'Copy a part'),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'open':
        await this.link(row, link);
      case 'message':
        final id = await _thread.chatFor([value]);
        if (mounted) context.push(Routes.chat(id));
      case 'contact':
        _media.addContact(value);
      case 'copy':
        _system.copy(value, false);
      case 'share':
        _media.shareText(value);
      case 'select':
        await _selectText(row);
    }
  }

  Future<void> _selectText(MessageRow row) => Navigator.of(context).push(
    msgRoute<void>(SelectTextPage(text: row.text, onCopy: (part) => _system.copy(part, row.otpCode != null), onShare: _media.shareText)),
  );

  @override
  Future<void> remove(MessageRow row) => _delete([row.id]);

  @override
  ComposeController get audio => _compose;

  @override
  Future<String?> videoFrame(int messageId, int partId, int maxPx) => _media.videoFrame(messageId, partId, maxPx);

  @override
  void playAttachment(Attachment part) => _compose.play('part:${part.partId}');

  @override
  void addContactFrom(MessageRow row, Attachment part) => _openFile(row, part);

  Future<void> _openFile(MessageRow row, Attachment part) async => _result(await _media.open(row.id, part.partId));

  void _result(ComposeResult r, [String? done]) {
    if (!mounted) return;
    if (!r.ok) {
      showMsgSnackBar(context, errorFor(r.errorId, r.args).message, isError: true);
    } else if (done != null) {
      showMsgSnackBar(context, done);
    }
  }

  @override
  Future<void> openAttachment(MessageRow row, Attachment part) async {
    if (!part.mime.startsWith('image/')) return _openFile(row, part);
    final side = (MediaQuery.sizeOf(context).longestSide * MediaQuery.devicePixelRatioOf(context)).round().clamp(1024, 3072);
    await Navigator.of(context).push(
      msgRoute<void>(
        PictureViewer(
          path: _thread.thumbnail(row.id, part.partId, side),
          onSave: () async => _result(await _media.save(row.id, part.partId), 'Saved to phone'),
          onShare: () async => _result(await _media.share(row.id, part.partId)),
        ),
      ),
    );
  }

  @override
  Future<void> hold(MessageRow row) async {
    if (_selected != null) return;
    final info = _list.info;
    final who = row.incoming ? (row.senderName ?? info?.title ?? '') : 'You';
    final choice = await showMsgSheet<MessageChoice>(
      context,
      builder: (_) => MessageSheet(row: row, who: who, time: formatClock(row.timeMs, h24: _h24)),
    );
    if (choice == null || !mounted) return;
    final sensitive = row.otpCode != null;
    final files = [for (final a in row.attachments) if (a.mime != 'text/plain' && a.mime != 'application/smil') a];
    switch (choice) {
      case MessageChoice.copy:
        _system.copy(row.text, sensitive);
      case MessageChoice.copyCode:
        _system.copy(row.otpCode!, true);
      case MessageChoice.selectText:
        await _selectText(row);
      case MessageChoice.forward:
        await _forward([row]);
      case MessageChoice.share:
        if (files.isEmpty) {
          _media.shareText(row.text);
        } else {
          _result(await _media.share(row.id, files.first.partId));
        }
      case MessageChoice.save:
        var last = ComposeResult(ok: true);
        for (final f in files) {
          last = await _media.save(row.id, f.partId);
          if (!last.ok) break;
        }
        _result(last, 'Saved to phone');
      case MessageChoice.star:
        final r = await _thread.setStarred([row.id], !row.starred);
        if (!r.ok) return _report(r);
        await _list.changed([row.id]);
      case MessageChoice.select:
        FocusManager.instance.primaryFocus?.unfocus();
        setState(() => _selected = {row.id});
      case MessageChoice.move:
        await _moveMessage(row);
      case MessageChoice.info:
        final parts = row.mms || row.text.isEmpty ? null : (await _send.count(row.text)).parts;
        if (!mounted || info == null) return;
        final other = info.title == info.address ? info.address : '${row.senderName ?? info.title}, ${info.address}';
        final move = await showMsgSheet<bool>(context, builder: (_) => MessageInfoSheet(row: row, from: other, parts: parts, h24: _h24));
        if (move == true && mounted) await _moveMessage(row);
      case MessageChoice.report:
        context.push(Routes.reportFrom(widget.chatId));
      case MessageChoice.retry:
        await _retry(row);
      case MessageChoice.delete:
        // What never went has no place in the bin.
        if (row.state == MessageState.failed || row.state == MessageState.notConfirmed) {
          final r = await _send.deleteUnsent(row.id);
          if (!r.ok) return _report(r);
          await _list.changed([row.id]);
        } else {
          await _delete([row.id]);
        }
    }
  }

  // ── Delete, forward, move ──

  Future<void> _moveMessage(MessageRow row) async {
    final number = _list.info?.kind == SenderKind.number;
    if (await moveTo(context, ref, messageId: row.id, mobile: number, current: row.chip)) await _list.changed([row.id]);
  }

  void _undoable(String message, int? token, Future<Result> Function(int) undo) {
    if (!mounted) return;
    // The page may be gone by the time Undo is pressed: the engine does it either way.
    showMsgSnackBar(context, message, actionLabel: token == null ? null : 'Undo', onAction: token == null ? null : () => undo(token));
  }

  Future<void> _delete(List<int> ids) async {
    final r = await _thread.deleteMessages(ids);
    if (!r.ok) return _report(r);
    _undoable(ids.length == 1 ? 'Message deleted' : '${ids.length} messages deleted', r.id, (id) => _chats.undoDelete(id));
    await _list.changed(ids);
  }

  Future<void> _forward(List<MessageRow> rows) async {
    final files = <ComposeFile>[];
    for (final r in rows) {
      if (r.mms) files.addAll(await _media.copyForForward(r.id));
    }
    if (!mounted) return;
    ref.read(forwardFilesProvider.notifier).state = files;
    context.push(Routes.newMessage, extra: [for (final r in rows) if (r.text.isNotEmpty) r.text].join('\n'));
  }

  // ── Selecting ──

  /// Oldest first.
  List<MessageRow> get _chosen =>
      [for (final n in _list.all.reversed) if (_selected!.contains(n.value.id)) n.value];

  void _toggle(int id) => setState(() {
    if (!_selected!.remove(id)) _selected!.add(id);
    if (_selected!.isEmpty) _selected = null;
  });

  String get _joined {
    final rows = _chosen;
    if (rows.length == 1) return rows.first.text;
    final title = _list.info?.title ?? '';
    return [
      for (final r in rows) '${r.incoming ? (r.senderName ?? title) : 'You'}, ${formatClock(r.timeMs, h24: _h24)}: ${r.text}',
    ].join('\n');
  }

  Future<void> _selection(MessageChoice choice) async {
    final rows = _chosen;
    final text = _joined;
    setState(() => _selected = null);
    switch (choice) {
      case MessageChoice.copy:
        _system.copy(text, rows.any((r) => r.otpCode != null));
      case MessageChoice.share:
        _media.shareText(text);
      case MessageChoice.forward:
        await _forward(rows);
      case MessageChoice.star:
        final r = await _thread.setStarred([for (final m in rows) m.id], !rows.every((m) => m.starred));
        if (!r.ok) return _report(r);
        await _list.changed([for (final m in rows) m.id]);
      case MessageChoice.delete:
        await _delete([for (final m in rows) m.id]);
      default:
    }
  }

  // ── Search in chat ──

  void _openSearch({bool starred = false}) {
    // The composer stays in the tree, so its keyboard has to be let go.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _search = TextEditingController();
      _starredOnly = starred;
      _hits = [];
      _hit = _hitTotal = 0;
    });
    if (starred) _runSearch('');
  }

  void _closeSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _search = null;
      _highlight = null;
    });
  }

  Future<void> _runSearch(String text) async {
    final asked = ++_searchAsked;
    if (text.trim().isEmpty && !_starredOnly) return setState(() => _hits = []);
    // ponytail: the newest 200 matches. Page on when someone has more in one chat.
    final page = await _thread.search(
      SearchQuery(text: text.trim(), chatId: widget.chatId, unread: false, starred: _starredOnly, hasLink: false, hasAttachment: false),
      null,
      200,
    );
    if (!mounted || asked != _searchAsked || _search == null) return;
    setState(() {
      _hits = [for (final f in page.rows) f.message.id];
      _hitTotal = page.total ?? _hits.length;
      _hit = 0;
    });
    if (_hits.isNotEmpty) await _jumpTo(_hits.first);
  }

  Future<void> _jumpTo(int id) async {
    await _list.openAt(id);
    if (mounted) setState(() => _highlight = id);
  }

  Future<void> _step(int by) async {
    final next = _hit + by;
    if (next < 0 || next >= _hits.length) return;
    setState(() => _hit = next);
    await _jumpTo(_hits[next]);
  }

  // ── Chat menu ──

  /// Category of the newest received message.
  Chip? get _chip => _list.all.where((n) => n.value.incoming).firstOrNull?.value.chip;

  Future<void> _menu(ChatMenu choice) async {
    final i = _list.info;
    if (i == null) return;
    switch (choice) {
      case ChatMenu.search:
        _openSearch();
      case ChatMenu.starred:
        _openSearch(starred: true);
      case ChatMenu.media:
        final id = await Navigator.of(context).push(msgRoute<int>(MediaLinksPage(chatId: i.chatId, title: i.title)));
        if (id != null) await _jumpTo(id);
      case ChatMenu.details:
        final pick = await Navigator.of(context).push(msgRoute<DetailsChoice>(ChatDetailsPage(info: i, category: _chip)));
        if (pick != null && mounted) await _details(pick);
      case ChatMenu.move:
        await moveTo(context, ref, chatIds: [i.chatId], mobile: i.kind == SenderKind.number, current: _chip);
      case ChatMenu.pin:
        await _chats.setPinned([i.chatId], !i.pinned);
      case ChatMenu.mute:
        await _chats.setMuted([i.chatId], i.mutedUntilMs != 0 ? 0 : -1);
      case ChatMenu.archive:
        await _chats.setArchived([i.chatId], !i.archived);
      case ChatMenu.addContact:
        _media.addContact(i.address);
      case ChatMenu.block:
        _report(await _chats.setBlocked([i.chatId], !i.blocked));
        await _list.loadInfo();
      case ChatMenu.report:
        context.push(Routes.reportFrom(widget.chatId));
      case ChatMenu.delete:
        final yes = await showMsgSheet<bool>(
          context,
          builder: (_) => const ConfirmSheet(title: 'Delete this chat?', text: 'Its messages go to the recycle bin.', action: 'Delete'),
        );
        if (yes != true || !mounted) return;
        final r = await _chats.deleteChats([i.chatId], Chip.all);
        if (!r.ok) return _report(r);
        _undoable('Chat deleted', r.id, (id) => _chats.undoDelete(id));
        if (mounted) context.canPop() ? context.pop() : context.go(Routes.home);
    }
  }

  Future<void> _details(DetailsChoice choice) async {
    final i = _list.info!;
    switch (choice) {
      case DetailsChoice.call:
        _system.dial(i.address);
      case DetailsChoice.contact:
        _media.addContact(i.address);
      case DetailsChoice.search:
        _openSearch();
      case DetailsChoice.pin:
        await _menu(ChatMenu.pin);
      case DetailsChoice.notifications:
        _system.openPage(SystemPage.notifications, null);
      case DetailsChoice.sim:
        await _chooseSim();
      case DetailsChoice.move:
        await _menu(ChatMenu.move);
      case DetailsChoice.media:
        await _menu(ChatMenu.media);
      case DetailsChoice.starred:
        _openSearch(starred: true);
      case DetailsChoice.block:
        await _menu(ChatMenu.block);
      case DetailsChoice.delete:
        await _menu(ChatMenu.delete);
    }
  }

  // ── Scam ──

  Future<void> _scam(MessageRow row, {ScamChoice? choice}) async {
    if (choice == null) {
      final reasons = await _thread.scamReasons(row.id);
      if (!mounted) return;
      choice = await showMsgSheet<ScamChoice>(context, builder: (_) => ScamWhySheet(reasons: reasons));
    }
    if (choice == null) return;
    final r = choice == ScamChoice.block ? await _chats.setBlocked([widget.chatId], true) : await _chats.setNotScam(widget.chatId);
    if (!r.ok) return _report(r);
    await _list.loadInfo();
    await _list.changed([]);
  }

  // ── Attach, voice, dictation, schedule ──

  Future<void> _attach() async {
    final limits = await _media.limits(_subId ?? -1);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    final pick = await showMsgSheet<Attach>(
      context,
      builder: (_) => AttachSheet(maxWords: limits.allowed ? formatBytes(limits.maxBytes) : null, hasFiles: _compose.files.isNotEmpty),
    );
    if (pick == null || !mounted) return;
    if (pick == Attach.schedule) return _schedule();
    if (pick == Attach.contact) return _shareContact(card: limits.allowed);
    await _compose.take(() => _media.pick(ComposeSource.values.byName(pick.name), _subId ?? -1));
  }

  /// Without [card] the network takes no MMS, and only text is offered.
  Future<void> _shareContact({required bool card}) async {
    final contact = await _media.pickContact();
    if (contact == null || !mounted) return;
    if (contact.errorId != null) return _compose.take(() async => ComposePick(files: [], errorId: contact.errorId));
    final choice = await showMsgSheet<ShareContact>(context, builder: (_) => ShareContactSheet(contact: contact, card: card));
    if (choice == null || !mounted) return;
    final text = choice.text;
    if (text == null) return _compose.take(() => _media.contactCard(contact.uri, _subId ?? -1));
    _field.value = insertLines(_field.value, text);
    // After the frame: the closing sheet gives the focus back to where it was, which is nowhere.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fieldFocus.requestFocus();
    });
  }

  Future<void> _dictate() async {
    final kind = await _media.dictationKind();
    if (!mounted) return;
    if (kind == ComposeDictation.none) {
      return showMsgSnackBar(context, 'This phone has no speech service.', isError: true);
    }
    final prefs = ref.read(prefsProvider);
    if (kind == ComposeDictation.system && prefs.getBool('compose.dictationNotice') != true) {
      final yes = await showMsgSheet<bool>(
        context,
        builder: (_) => const ConfirmSheet(
          title: 'Dictate with your speech service?',
          text: "Your phone's speech service may use the internet to turn speech into text. Messages itself never goes online.",
          action: 'Continue',
        ),
      );
      if (yes != true || !mounted) return;
      await prefs.setBool('compose.dictationNotice', true);
    }
    final heard = await _compose.dictate();
    if (heard == null || !mounted) return;
    final before = _field.text;
    _field.text = before.isEmpty || before.endsWith(' ') ? '$before$heard' : '$before $heard';
    _field.selection = TextSelection.collapsed(offset: _field.text.length);
  }

  Future<void> _schedule() async {
    final info = _list.info;
    final text = _field.text;
    if (info == null) return;
    if (_compose.files.isNotEmpty) return showMsgSnackBar(context, 'Only text can be scheduled.', isError: true);
    if (text.trim().isEmpty) return showMsgSnackBar(context, 'Write the message first.');
    final sub = _subId ?? await _chooseSim();
    if (sub == null || !mounted) return;
    final status = await _system.status();
    if (!mounted) return;
    final slot = _slotOf(sub);
    final at = await showScheduleSheet(
      context,
      text: text,
      to: 'To ${info.title}${slot == null || _sims.length < 2 ? '' : ', from SIM $slot'}',
      now: now,
      h24: _h24,
      exactAllowed: status.exactAlarms,
      allowAlarms: () => _system.openPage(SystemPage.exactAlarms, null),
    );
    if (at == null || !mounted) return;
    final r = await _media.schedule(0, widget.chatId, text, at.millisecondsSinceEpoch, sub);
    if (!mounted) return;
    if (!r.ok) return showMsgSnackBar(context, errorFor(r.errorId, r.args).message, isError: true);
    _draft?.cancel();
    _field.clear();
    _saveDraft();
    showMsgSnackBar(
      context,
      'Scheduled for ${formatScheduled(at.millisecondsSinceEpoch, h24: _h24)}',
      actionLabel: 'Undo',
      onAction: () async {
        await _media.deleteScheduled(r.id!);
        if (mounted) _restore(text);
      },
    );
    await _loadScheduled();
  }

  Widget? _scamBox(MessageRow row, bool blocked) => _ScamBox(
    reason: _scamLines[row.id] ??= _thread.scamReasons(row.id).then(scamLine, onError: (Object _) => ''),
    onWhy: () => _scam(row),
    onNotSpam: () => _scam(row, choice: ScamChoice.notSpam),
    onBlock: blocked ? null : () => _scam(row, choice: ScamChoice.block),
  );

  /// The no SIM card was closed. It is back the next time a chat is opened.
  bool _noSimClosed = false;

  /// The card's one line, read once for each message.
  final _scamLines = <int, Future<String>>{};

  Widget? _scheduledRows() {
    if (_scheduled.isEmpty || _list.newerCursor != null) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in _scheduled)
          Padding(
            padding: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.sm, MsgSpace.lg, 0),
            child: MergeSemantics(
              child: Semantics(
              button: true,
              onTapHint: 'Scheduled messages',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.push(Routes.scheduled),
                child: AbsorbPointer(
                  child: MessageBubble(
                    key: ValueKey(s.id),
                    row: MessageRow(
                      id: -s.id, incoming: false, text: s.text, timeMs: s.atMs, sentMs: 0, chip: Chip.personal, //
                      state: MessageState.queued, simSlot: s.simSlot, starred: false, scam: false, mms: false,
                      picture: PictureState.none, attachments: [], sendAtMs: s.atMs,
                    ),
                    layout: (joinsAbove: false, showMeta: true, sender: null, h24: _h24, scam: false),
                    actions: this,
                  ),
                ),
              ),
            ),
            ),
          ),
      ],
    );
  }

  // ── Build ──

  bool get _h24 => switch (ref.read(settingProvider('ui.timeFormat'))) {
    'h24' => true,
    'h12' => false,
    _ => MediaQuery.alwaysUse24HourFormatOf(context),
  };

  bool get _canSend =>
      (ref.read(statusProvider).valueOrNull?.isDefault ?? true) &&
      _list.info?.sim.errorId != 'E-12' &&
      _list.info?.sim.errorId != 'E-13';

  void _pointer(PointerEvent e) {
    if (e is PointerUpEvent || e is PointerCancelEvent) {
      final two = _pointers.length == 2;
      _pointers.remove(e.pointer);
      if (two) setState(() {});
      return;
    }
    if (ref.read(settingProvider('ui.pinchZoom')) != true) return;
    _pointers[e.pointer] = e.position;
    if (_pointers.length != 2) return;
    final p = _pointers.values.toList();
    final apart = (p[0] - p[1]).distance;
    if (e is PointerDownEvent) {
      _pinchFrom = apart;
      _sizeFrom = ref.read(settingProvider('ui.textSize')) as int;
      setState(() {});
    } else if (_pinchFrom > 0) {
      final def = ref.read(catalogProvider)['ui.textSize'];
      final size = ((_sizeFrom * apart / _pinchFrom / def.step!).round() * def.step!).clamp(def.min!, def.max!).toInt();
      if (size != ref.read(settingProvider('ui.textSize'))) {
        ref.read(settingsProvider.notifier).setSetting('ui.textSize', size);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    ref.watch(settingProvider('ui.timeFormat'));
    final status = ref.watch(statusProvider).valueOrNull;
    final info = _list.info;
    final size = ref.watch(settingProvider('ui.textSize')) as int;
    final banner = status != null && !status.isDefault
        ? errorFor('E-02')
        : switch (info?.sim.errorId) {
            'E-12' when _noSimClosed => null,
            final id? => errorFor(id, id == 'E-17' ? ['SIM ${info!.sim.slot ?? _slotOf(info.sim.subId) ?? 2}'] : null),
            _ => null,
          };

    // Off hides the warning only: the message stays flagged, and its links are still confirmed.
    final scam = ref.watch(settingProvider('sorting.scamWarnings')) == true
        ? [..._list.newer.reversed, ..._list.older].where((n) => n.value.scam).firstOrNull?.value
        : null;
    final selecting = _selected != null;
    final banned = banner != null && info?.canReply != false;

    return PopScope(
      canPop: !selecting && _search == null,
      onPopInvokedWithResult: (done, _) {
        if (done) return;
        if (selecting) {
          setState(() => _selected = null);
        } else {
          _closeSearch();
        }
      },
      child: Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) => Column(
            children: [
              Expanded(
                child: MsgHeaderPage(
                  header: MsgCustomHeader(
                    // A pill over the messages, at rest at the oldest one. With the pill off it stays where it is.
                    floating: !selecting && HeaderSettings.of(context) != FloatingHeaderMode.off,
                    background: cs.surface,
                    child: MsgReveal(
                      child: KeyedSubtree(
                        key: ValueKey(selecting ? 'select' : _search != null ? 'search' : info == null ? 'loading' : 'chat'),
                        child: selecting
                            ? _SelectionHeader(
                                count: _selected!.length,
                                starred: _chosen.every((m) => m.starred),
                                onClose: () => setState(() => _selected = null),
                                onStar: () => _selection(MessageChoice.star),
                                onDelete: () => _selection(MessageChoice.delete),
                              )
                            : _search != null
                            ? _SearchHeader(field: _search!, starred: _starredOnly, onChanged: _runSearch, onClose: _closeSearch)
                            : ChatHeader(controller: _list, photo: contactPhoto(ref, info?.photoUri, ChatSize.avatar), chip: _chip, scam: scam != null, onDial: () => _system.dial(info!.address), onMenu: _menu),
                      ),
                    ),
                  ),
                  body: Builder(
                    builder: (context) => Column(
                      children: [
                      MsgReveal(
                        child: !banned
                            ? null
                            // It lies between the header and the list, which then starts under it.
                            : Container(
                                key: ValueKey(banner.message),
                                margin: EdgeInsets.only(top: MsgHeaderPage.insetOf(context)),
                                constraints: BoxConstraints(maxHeight: box.maxHeight / 4),
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(20, 0, 20, MsgSpace.sm),
                                  child: ProblemCard(
                                    error: banner,
                                    onAction: () => _fix(banner.fix),
                                    onDismiss: status?.isDefault != false && info?.sim.errorId == 'E-12' ? () => setState(() => _noSimClosed = true) : null,
                                  ),
                                ),
                              ),
                      ),
                      Expanded(
                        child: Stack(
                          children: [
                            Listener(
                              onPointerDown: _pointer,
                              onPointerMove: _pointer,
                              onPointerUp: _pointer,
                              onPointerCancel: _pointer,
                              // Its own context: only the list follows the keyboard's frames.
                              child: SearchWords(words: _search?.text.trim() ?? '', child: Builder(builder: (context) => MediaQuery(
                                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(MediaQuery.textScalerOf(context).scale(16) / 16 * size / 100)),
                                child: !_list.loaded
                                    ? const SizedBox.expand()
                                    : MessageList(
                                        key: ValueKey(_highlight),
                                        controller: _list,
                                        topInset: banned ? 0 : MsgHeaderPage.insetOf(context),
                                        actions: this,
                                        scroll: _scroll,
                                        h24: _h24,
                                        highlightId: _highlight ?? widget.messageId,
                                        selected: _selected,
                                        onToggle: _toggle,
                                        footer: MsgReveal(child: _scheduledRows()),
                                        lift: _lift,
                                        liftFrom: () {
                                          final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
                                          return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
                                        },
                                        scrollable: _pointers.length < 2,
                                        header: MsgReveal(
                                          child: scam == null ? null : _scamBox(scam, info?.blocked == true),
                                        ),
                                      ),
                              ))),
                            ),
                            // The first page, and a jump to a hit, fade in from the page's colour.
                            if (_list.loaded) Positioned.fill(key: ValueKey(('veil', _highlight)), child: const _Veil()),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: MsgSpace.sm,
                              child: MsgReveal(
                                alignment: Alignment.bottomCenter,
                                child: !_jump
                                    ? null
                                    : Center(
                                        heightFactor: 1,
                                        child: FilledButton.tonalIcon(
                                          onPressed: _showNewest,
                                          icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                                          label: const Text('New messages'),
                                          style: FilledButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget)),
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      ],
                    ),
                  ),
                ),
              ),
              MsgReveal(
                alignment: Alignment.bottomCenter,
                child: selecting
                    ? _SelectionBar(key: const ValueKey('select'), onPick: _selection)
                    : _search != null
                    ? _SearchBar(key: const ValueKey('search'), at: _hit, shown: _hits.length, total: _hitTotal, starred: _starredOnly, onStep: _step)
                    : null,
              ),
              // The composer only folds away, so that its field and its key are never built twice. It is not animated
              // in with the page: that would move the list under a message it was opened at.
              if (info != null && info.canReply)
                ExpandCollapse(
                  key: const ValueKey('composer'),
                  expanded: !selecting && _search == null,
                  child: _composer(info, box.maxHeight),
                )
              else if (info != null && !selecting && _search == null)
                const _NoReply(),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _composer(ChatInfo info, double height) {
    final slot = _slotOf(_subId);
    final last = info.sim.lastReceivedSlot;
    final differs = last != null && slot != null && last != slot && ref.watch(settingProvider('send.warnSim')) == true;
    final lead = info.kind == SenderKind.group
        ? 'Group MMS, sending from'
        : differs
        ? 'Received on SIM $last, sending from'
        : 'Sending from';
    return Composer(
      controller: _field,
      fieldKey: _fieldKey,
      focusNode: _fieldFocus,
      enterSends: ref.watch(settingProvider('send.enterSends')) == true,
      canSend: _canSend,
      onSend: _sendText,
      maxFieldHeight: height / 3,
      counter: _counter,
      // A SIM still to be chosen wins: sending needs it.
      simLine: _draftAsSaved != null && (_sims.length < 2 || slot != null)
          ? _draftLine(_draftAsSaved!)
          : _sims.length < 2
          ? null
          : SimLine(lead: lead, slot: slot, onTap: _chooseSim),
      hasFiles: _compose.files.isNotEmpty,
      onAttach: _attach,
      onSchedule: _compose.files.isEmpty ? _schedule : null,
      // Stays while recording: the held finger is on it.
      onMic: _dictate,
      onHoldMic: () => _compose.startRecording(),
      onSlideMic: _compose.slide,
      onReleaseMic: _compose.releaseRecording,
      replace: _compose.recordingSince == null ? null : RecordingBar(compose: _compose),
      panel: _compose.voice == null ? null : ReviewBar(compose: _compose, onSend: () => _sendPictures('', voice: _compose.voice)),
      above: _compose.dictating
          ? DictatingBar(onDone: _media.stopDictation)
          : _compose.files.isNotEmpty || _compose.error != null
          ? AttachTray(compose: _compose, onChooseAgain: _attach)
          : null,
    );
  }
}

/// Lies over the list and fades away: the list itself gets no opacity layer.
class _Veil extends StatelessWidget {
  const _Veil();

  @override
  Widget build(BuildContext context) {
    if (MsgMotion.levelOf(context) == MotionLevel.off) return const SizedBox.shrink();
    final surface = Theme.of(context).colorScheme.surface;
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: MsgMotion.fxDefault,
        curve: MsgMotion.curveEffects,
        builder: (context, v, _) => v == 0 ? const SizedBox.shrink() : ColoredBox(key: const ValueKey('veil'), color: surface.withValues(alpha: v)),
      ),
    );
  }
}

/// Board ChatScam.
class _ScamBox extends StatelessWidget {
  const _ScamBox({required this.reason, required this.onWhy, required this.onNotSpam, required this.onBlock});
  final Future<String> reason;
  final VoidCallback onWhy;
  final VoidCallback onNotSpam;

  /// Null once blocked.
  final VoidCallback? onBlock;

  @override
  Widget build(BuildContext context) {
    final t = context.msg;
    final theme = Theme.of(context);
    final button = TextButton.styleFrom(foregroundColor: t.onScamContainer, minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget));
    return Container(
      margin: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.sm, MsgSpace.lg, MsgSpace.xs),
      padding: const EdgeInsets.fromLTRB(MsgSpace.lg, ChatSize.padH, MsgSpace.sm, MsgSpace.xs),
      decoration: BoxDecoration(color: t.scamContainer, borderRadius: MsgShape.cardR),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: ChatSize.padV,
        children: [
          Icon(Icons.gpp_maybe_rounded, color: t.onScamContainer),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Looks like a scam', style: theme.textTheme.titleMedium!.copyWith(color: t.onScamContainer, fontWeight: FontWeight.w700)),
                FutureBuilder(
                  future: reason,
                  builder: (context, snap) => MsgReveal(
                    alignment: Alignment.topLeft,
                    child: (snap.data ?? '').isEmpty
                        ? null
                        : Text(snap.data!, style: theme.textTheme.bodyMedium!.copyWith(color: t.onScamContainer)),
                  ),
                ),
                // The first button's words line up with the title.
                Transform.translate(
                  offset: const Offset(-MsgSpace.md, 0),
                  child: Wrap(
                    children: [
                      TextButton(onPressed: onWhy, style: button, child: const Text('Why')),
                      TextButton(onPressed: onNotSpam, style: button, child: const Text('Not spam')),
                      MsgReveal(
                        axis: Axis.horizontal,
                        alignment: Alignment.centerLeft,
                        child: onBlock == null ? null : TextButton(onPressed: onBlock, style: button, child: const Text('Block')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Board SelectMessages.
class _SelectionHeader extends StatelessWidget {
  const _SelectionHeader({required this.count, required this.starred, required this.onClose, required this.onStar, required this.onDelete});
  final int count;

  /// Every ticked message is starred, so the menu takes the stars off.
  final bool starred;
  final VoidCallback onClose;
  final VoidCallback onStar;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surfaceContainer,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md, vertical: MsgSpace.sm),
          child: Row(
            spacing: MsgSpace.sm,
            children: [
              AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Stop selecting', onPressed: onClose),
              Expanded(
                child: MsgReveal(
                  alignment: Alignment.centerLeft,
                  child: Text('$count selected', key: ValueKey(count), style: theme.textTheme.titleLarge),
                ),
              ),
              AppIconButton(icon: Icons.delete_outlined, semanticLabel: 'Delete', kind: AppIconButtonKind.danger, onPressed: onDelete),
              Builder(
                builder: (anchor) => AppIconButton(
                  icon: Icons.more_vert_rounded,
                  semanticLabel: 'More',
                  onPressed: () async {
                    final star = await showMsgMenu<bool>(
                      context: anchor,
                      buttonIcon: Icons.more_vert_rounded,
                      entries: [
                        MsgMenuEntry(value: true, label: starred ? 'Unstar' : 'Star', icon: starred ? Icons.star_rounded : Icons.star_border_rounded),
                      ],
                    );
                    if (star == true) onStar();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({super.key, required this.onPick});
  final void Function(MessageChoice) onPick;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: MsgSpace.lg),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg),
        child: Center(
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: MsgShape.fullR, boxShadow: MsgElevation.float(cs)),
            child: Material(
              color: cs.inverseSurface,
              borderRadius: MsgShape.fullR,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: MsgSpace.sm, vertical: MsgSpace.xs),
                // Wraps at a large font instead of running off the side.
                child: Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (icon, label, c) in const [
                      (Icons.content_copy_rounded, 'Copy', MessageChoice.copy),
                      (Icons.shortcut_rounded, 'Forward', MessageChoice.forward),
                      (Icons.share_outlined, 'Share', MessageChoice.share),
                    ])
                      TextButton.icon(
                        onPressed: () => onPick(c),
                        icon: Icon(icon, size: 20),
                        label: Text(label),
                        style: TextButton.styleFrom(foregroundColor: cs.onInverseSurface, minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _pill = OutlineInputBorder(borderRadius: MsgShape.fullR, borderSide: BorderSide.none);

/// Board ChatSearch.
class _SearchHeader extends StatelessWidget {
  const _SearchHeader({required this.field, required this.starred, required this.onChanged, required this.onClose});
  final TextEditingController field;
  final bool starred;
  final void Function(String) onChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: MsgSpace.md, vertical: MsgSpace.sm),
    child: Row(
      spacing: MsgSpace.sm,
      children: [
        AppIconButton(icon: Icons.arrow_back_rounded, semanticLabel: 'Close search', onPressed: onClose),
        Expanded(
          child: starred
              ? Text('Starred', style: Theme.of(context).textTheme.titleLarge)
              : TextField(
                  controller: field,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: onChanged,
                  decoration: InputDecoration(
                    hintText: 'Search in chat',
                    // A pill, as on the board.
                    border: _pill,
                    enabledBorder: _pill,
                    focusedBorder: _pill,
                    suffixIcon: ValueListenableBuilder(
                      valueListenable: field,
                      builder: (context, value, _) => value.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              tooltip: 'Clear',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                field.clear();
                                onChanged('');
                              },
                            ),
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({super.key, required this.at, required this.shown, required this.total, required this.starred, required this.onStep});
  final int at;
  final int shown;
  final int total;
  final bool starred;
  final void Function(int by) onStep;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant))),
    padding: const EdgeInsets.only(top: MsgSpace.md),
    child: SafeArea(
    top: false,
    minimum: const EdgeInsets.only(bottom: MsgSpace.lg),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg),
      child: Row(
        children: [
          Expanded(
            child: Builder(
              builder: (context) {
                final line = shown == 0 ? (starred ? 'Nothing starred here' : 'No matches') : '${at + 1} of $total in this chat';
                return MsgReveal(
                  alignment: Alignment.centerLeft,
                  child: Text(line, key: ValueKey(line), style: Theme.of(context).textTheme.bodyMedium),
                );
              },
            ),
          ),
          // Newest first, so up is older.
          AppIconButton(icon: Icons.keyboard_arrow_up_rounded, semanticLabel: 'Older match', onPressed: () => onStep(1)),
          AppIconButton(icon: Icons.keyboard_arrow_down_rounded, semanticLabel: 'Newer match', onPressed: () => onStep(-1)),
        ],
      ),
    ),
    ),
  );
}

class _NoReply extends StatelessWidget {
  const _NoReply();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(20, MsgSpace.lg, 20, max(MsgSpace.sectionGap, MediaQuery.paddingOf(context).bottom)),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.outlineVariant))),
      child: Text(
        "You can't reply to this sender.",
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant),
      ),
    );
  }
}
