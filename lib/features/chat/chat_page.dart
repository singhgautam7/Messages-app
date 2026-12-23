import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/data/events.dart';
import '../../core/errors/error_table.dart';
import '../../core/format/format.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/error_banner.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/timed_snackbar.dart';
import 'widgets/chat_header.dart';
import 'widgets/chat_tokens.dart';
import 'widgets/composer.dart';
import 'widgets/links.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_list.dart';
import 'widgets/select_text_page.dart';
import 'widgets/sheets.dart';
import 'widgets/thread_controller.dart';

/// Typing must stop this long before the draft is saved.
const draftDelay = Duration(milliseconds: 500);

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
  final _opened = Stopwatch()..start();
  late final ThreadApi _thread = ref.read(threadApiProvider);
  late final SendApi _send = ref.read(sendApiProvider);
  late final SystemApi _system = ref.read(systemApiProvider);
  late final ChatsApi _chats = ref.read(chatsApiProvider);
  late final _list = ThreadController(_thread, widget.chatId, widget.messageId);

  final _field = TextEditingController();
  final _scroll = ScrollController();
  final _fieldKey = GlobalKey();
  final _random = Random.secure();
  StreamSubscription<EngineEvent>? _events;
  Timer? _draft, _count;

  /// The draft the engine has.
  String _saved = '';
  bool _draftLoaded = false;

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
    _list.open();
    _loadSims();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveDraft();
    _events?.cancel();
    _draft?.cancel();
    _count?.cancel();
    _field.dispose();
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
        if (bottom) _toBottom();
      case ChatsEvent() when e.chatIds.isEmpty || e.chatIds.contains(widget.chatId):
        await _list.loadInfo();
      case StatusEvent():
        await _loadSims();
        await _list.loadInfo();
      default:
    }
  }

  bool get _atBottom =>
      _list.newerCursor == null &&
      (!_scroll.hasClients || _scroll.position.pixels - _scroll.position.minScrollExtent < MsgSpace.navClearance);

  void _scrolled() {
    if (_jump && _atBottom) setState(() => _jump = false);
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.minScrollExtent);
  });

  Future<void> _showNewest() async {
    setState(() => _jump = false);
    if (_list.newerCursor != null) await _list.openNewest();
    _toBottom();
  }

  // ── Draft and counter ──

  void _typed() {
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

  String? get _counter {
    final p = _parts;
    if (p == null || _field.text.isEmpty) return null;
    final show = switch (ref.watch(settingProvider('send.counter'))) {
      'always' => true,
      'never' => false,
      _ => p.parts > 1 || p.left <= ChatSize.nearLimit,
    };
    if (!show) return null;
    return p.parts > 1 ? '${p.left} left, ${p.parts} parts' : '${p.left} left';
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

  Future<void> _sendText() async {
    if (_clientId != null || !_canSend) return;
    final text = _field.text;
    if (text.trim().isEmpty) return;
    // Taken before the first await: the second tap of a double tap stops here.
    _clientId = '${now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}';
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
            _list.remove(stand.value.id);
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
    final r = await _send.cancel(row.id);
    if (!mounted) return;
    if (!r.ok) return _report(r);
    _list.remove(row.id);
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
      case ErrorFix.edit || ErrorFix.editNumber:
        _restore(row.text);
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
  Future<void> hold(MessageRow row) async {
    final info = _list.info;
    final who = row.incoming ? (row.senderName ?? info?.title ?? '') : 'You';
    final choice = await showMsgSheet<MessageChoice>(
      context,
      builder: (_) => MessageSheet(row: row, who: who, time: formatClock(row.timeMs, h24: _h24)),
    );
    if (choice == null || !mounted) return;
    final sensitive = row.otpCode != null;
    switch (choice) {
      case MessageChoice.copy:
        _system.copy(row.text, sensitive);
      case MessageChoice.copyCode:
        _system.copy(row.otpCode!, true);
      case MessageChoice.selectText:
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SelectTextPage(text: row.text, onCopy: (part) => _system.copy(part, sensitive)),
          ),
        );
      case MessageChoice.star:
        final r = await _thread.setStarred([row.id], !row.starred);
        if (!r.ok) return _report(r);
        await _list.changed([row.id]);
      case MessageChoice.info:
        final parts = row.mms || row.text.isEmpty ? null : (await _send.count(row.text)).parts;
        if (!mounted || info == null) return;
        final other = info.title == info.address ? info.address : '${row.senderName ?? info.title}, ${info.address}';
        await showMsgSheet<void>(context, builder: (_) => MessageInfoSheet(row: row, from: other, parts: parts, h24: _h24));
      case MessageChoice.retry:
        await _retry(row);
      case MessageChoice.delete:
        final r = await _send.deleteUnsent(row.id);
        if (!r.ok) return _report(r);
        await _list.changed([row.id]);
    }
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
    final media = MediaQuery.of(context);
    final size = ref.watch(settingProvider('ui.textSize')) as int;
    final banner = status != null && !status.isDefault
        ? errorFor('E-02')
        : switch (info?.sim.errorId) {
            final id? => errorFor(id, id == 'E-17' ? ['SIM ${info!.sim.slot ?? _slotOf(info.sim.subId) ?? 2}'] : null),
            _ => null,
          };

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) => Column(
            children: [
              ChatHeader(info: info, onDial: () => _system.dial(info!.address), chats: _chats),
              if (banner != null && info?.canReply != false)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight / 4),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, MsgSpace.sm),
                    child: ErrorBanner(
                      message: banner.message,
                      tone: ErrorBannerTone.warning,
                      actions: [if (banner.button != null) ErrorBannerAction(banner.button!, () => _fix(banner.fix))],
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
                      child: MediaQuery(
                        data: media.copyWith(textScaler: TextScaler.linear(media.textScaler.scale(16) / 16 * size / 100)),
                        child: !_list.loaded
                            ? const SizedBox.expand()
                            : MessageList(
                                controller: _list,
                                actions: this,
                                scroll: _scroll,
                                h24: _h24,
                                highlightId: widget.messageId,
                                lift: _lift,
                                liftFrom: () {
                                  final box = _fieldKey.currentContext?.findRenderObject() as RenderBox?;
                                  return box == null ? null : box.localToGlobal(Offset.zero) & box.size;
                                },
                                scrollable: _pointers.length < 2,
                                header: _list.older.any((n) => n.value.scam) || _list.newer.any((n) => n.value.scam)
                                    ? const _ScamBox()
                                    : null,
                              ),
                      ),
                    ),
                    if (_jump)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: MsgSpace.sm,
                        child: Center(
                          child: FilledButton.tonalIcon(
                            onPressed: _showNewest,
                            icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                            label: const Text('New messages'),
                            style: FilledButton.styleFrom(minimumSize: const Size(MsgSpace.tapTarget, MsgSpace.tapTarget)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (info != null) info.canReply ? _composer(info, box.maxHeight) : const _NoReply(),
            ],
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
      enterSends: ref.watch(settingProvider('send.enterSends')) == true,
      canSend: _canSend,
      onSend: _sendText,
      maxFieldHeight: height * 0.3,
      counter: _counter,
      simLine: _sims.length < 2 ? null : SimLine(lead: lead, slot: slot, onTap: _chooseSim),
    );
  }
}

/// Board ChatScam, without the buttons: Why, Not spam and Block need commands that come later.
class _ScamBox extends StatelessWidget {
  const _ScamBox();

  @override
  Widget build(BuildContext context) {
    final t = context.msg;
    return Container(
      margin: const EdgeInsets.fromLTRB(MsgSpace.lg, MsgSpace.sm, MsgSpace.lg, MsgSpace.xs),
      padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: ChatSize.padH),
      decoration: BoxDecoration(color: t.scamContainer, borderRadius: MsgShape.cardR),
      child: Row(
        spacing: ChatSize.padV,
        children: [
          Icon(Icons.gpp_maybe_outlined, color: t.onScamContainer),
          Expanded(
            child: Text(
              'Looks like a scam',
              style: Theme.of(context).textTheme.titleMedium!.copyWith(color: t.onScamContainer, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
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
