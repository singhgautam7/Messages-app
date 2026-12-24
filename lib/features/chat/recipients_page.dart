import 'package:flutter/material.dart' hide Chip;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart' hide ChatPage;
import '../../core/data/apis.dart';
import '../../core/data/contact_photo.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_list.dart';
import '../../shared/widgets/person_avatar.dart';
import 'widgets/chat_tokens.dart';
import 'widgets/favourites.dart';
import 'widgets/grow.dart';
import 'widgets/sheets.dart';

/// New message, and the chat picker of a share: favourites and all contacts, or what was typed
/// (boards NewMessage, NewMessagePicked, Recipients).
class RecipientsPage extends ConsumerStatefulWidget {
  const RecipientsPage({this.text, super.key});

  /// From a share or a link: goes into the composer.
  final String? text;

  @override
  ConsumerState<RecipientsPage> createState() => _RecipientsPageState();
}

/// Digits with the usual marks, three digits or more: something a text can go to.
String? phoneNumberFrom(String typed) {
  final t = typed.trim();
  if (!RegExp(r'^\+?[\d ()-]+$').hasMatch(t)) return null;
  final digits = t.replaceAll(RegExp(r'[^\d+]'), '');
  return digits.replaceAll('+', '').length >= 3 ? digits : null;
}

class _RecipientsPageState extends ConsumerState<RecipientsPage> {
  final _field = TextEditingController();
  final _numbers = <String>[];

  /// The chips drawn: the picked numbers, and those still shrinking away.
  final _chips = <String>[];

  /// Names of the picked numbers that are contacts.
  final _names = <String, String>{};
  List<ContactHit> _hits = [];
  List<ChatRow> _recent = [];

  /// The phone book, null until it has come in; empty without the permission.
  List<ContactHit>? _all;
  List<ContactHit> _favourites = [];
  final _focus = FocusNode();
  bool _keypad = false;

  /// "New group" was tapped: two or more are wanted.
  bool _group = false;
  bool _busy = false;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _loadRecent();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    var all = const <ContactHit>[];
    try {
      all = await ref.read(threadApiProvider).contacts();
    } catch (_) {
      // Recent chats and typing still work.
    }
    if (!mounted) return;
    final seen = <String>{};
    setState(() {
      _all = all;
      // A starred person with two numbers is one picture.
      _favourites = [for (final h in all) if (h.favourite && seen.add(h.name)) h];
    });
  }

  void _toggle(ContactHit hit) {
    if (_numbers.contains(hit.number)) return _unpick(hit.number);
    setState(() {
      _take(hit.number);
      _names[hit.number] = hit.name;
    });
  }

  /// Android reads the keyboard type only when the field connects again.
  void _switchKeyboard() {
    setState(() => _keypad = !_keypad);
    _focus.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  /// What Next would send to: the picked, and a full number still in the field.
  int get _count {
    final typed = phoneNumberFrom(_field.text);
    return _numbers.length + (typed == null || _numbers.contains(typed) ? 0 : 1);
  }

  Future<void> _loadRecent() async {
    try {
      final page = await ref.read(chatsApiProvider).page(Chip.all, false, null, 20);
      if (mounted) setState(() => _recent = [for (final r in page.rows) if (r.kind != SenderKind.letters) r]);
    } catch (_) {
      // Typing a number still works.
    }
  }

  Future<void> _find(String typed) async {
    final asked = ++_asked;
    var hits = const <ContactHit>[];
    if (typed.trim().isNotEmpty) {
      try {
        hits = await ref.read(threadApiProvider).searchContacts(typed.trim());
      } catch (_) {}
    }
    if (mounted && asked == _asked) setState(() => _hits = hits);
  }

  void _take(String n) {
    if (!_numbers.contains(n)) _numbers.add(n);
    if (!_chips.contains(n)) _chips.add(n);
  }

  void _unpick(String n) => setState(() {
    _numbers.remove(n);
    if (MsgMotion.levelOf(context) == MotionLevel.off) _chips.remove(n);
  });

  void _pick(ContactHit hit) {
    setState(() {
      _take(hit.number);
      _names[hit.number] = hit.name;
      _hits = [];
      _field.clear();
    });
  }

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final n = phoneNumberFrom(_field.text);
    if (n == null) return;
    setState(() {
      _take(n);
      _field.clear();
    });
  }

  Future<void> _next() async {
    _add();
    if (_numbers.length < (_group ? 2 : 1) || _busy) return;
    _busy = true;
    try {
      final id = await ref.read(threadApiProvider).chatFor(List.of(_numbers));
      if (mounted) context.pushReplacement(Routes.chat(id), extra: widget.text);
    } finally {
      _busy = false;
    }
  }

  Widget _label(String text) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(text, style: theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600)),
    );
  }

  /// One card around a lazy list.
  Widget _card(int count, Widget Function(int) row) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedSliver(
      decoration: BoxDecoration(color: cs.surfaceContainer, borderRadius: MsgShape.cardR, border: Border.all(color: cs.outlineVariant)),
      sliver: SliverPadding(
        padding: const EdgeInsets.all(1),
        sliver: SliverList.separated(
          itemCount: count,
          separatorBuilder: (_, _) => Divider(height: 1, thickness: 1, color: cs.outlineVariant),
          // Its own Material, so the press shows above the card's colour.
          itemBuilder: (_, i) => Material(type: MaterialType.transparency, child: row(i)),
        ),
      ),
    );
  }

  Widget _contact(ContactHit h) {
    final cs = Theme.of(context).colorScheme;
    final picked = _numbers.contains(h.number);
    return MergeSemantics(
      child: Semantics(
        selected: picked,
        child: MsgListRow(
          leading: picked
              ? MsgIconTile(icon: Icons.check_rounded, circle: true, color: cs.primary, iconColor: cs.onPrimary)
              : PersonAvatar(senderKey: h.number, colorIndex: h.colorSeed, name: h.name, size: ChatSize.avatar, photo: contactPhoto(ref, h.photoUri, ChatSize.avatar)),
          title: h.name,
          subtitle: h.number,
          minHeight: 64,
          onTap: () => _toggle(h),
        ),
      ),
    );
  }

  List<Widget> _slivers(String typed) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant);
    const side = EdgeInsets.symmetric(horizontal: MsgSpace.screenMargin);
    Widget box(Widget child) => SliverPadding(padding: side, sliver: SliverToBoxAdapter(child: child));
    final all = _all;
    final browsing = typed.isEmpty && all != null && all.isNotEmpty;
    // The New group row is gone once it was tapped.
    final extra = _group ? 0 : 1;
    return [
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _label('TO'),
            const SizedBox(height: MsgSpace.sm),
            TextField(
              controller: _field,
              focusNode: _focus,
              keyboardType: _keypad ? TextInputType.phone : TextInputType.text,
              textInputAction: TextInputAction.done,
              onChanged: _find,
              onEditingComplete: _add,
              decoration: InputDecoration(
                hintText: 'Name or number',
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: AppIconButton(
                    icon: _keypad ? Icons.keyboard_rounded : Icons.dialpad_rounded,
                    semanticLabel: _keypad ? 'Use the keyboard' : 'Use the number keypad',
                    onPressed: _switchKeyboard,
                  ),
                ),
              ),
            ),
            MsgReveal(
              child: _chips.isEmpty
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: MsgSpace.md),
                      child: Wrap(
                        children: [
                          for (final n in _chips)
                            Grow(
                              key: ValueKey(n),
                              present: _numbers.contains(n),
                              onGone: () => setState(() => _chips.remove(n)),
                              child: Padding(
                                padding: const EdgeInsets.only(right: MsgSpace.sm),
                                child: InputChip(
                                  label: Text(_names[n] ?? n),
                                  backgroundColor: cs.primaryContainer,
                                  side: BorderSide.none,
                                  shape: const RoundedRectangleBorder(borderRadius: MsgShape.mediumR),
                                  labelStyle: theme.textTheme.labelLarge!.copyWith(color: cs.onPrimaryContainer, fontWeight: FontWeight.w600),
                                  deleteIcon: Icon(Icons.close_rounded, size: 16, color: cs.onPrimaryContainer),
                                  deleteButtonTooltipMessage: 'Remove ${_names[n] ?? n}',
                                  materialTapTargetSize: MaterialTapTargetSize.padded,
                                  onDeleted: () => _unpick(n),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
            ),
            // Matches and the typed number in one card (board Recipients).
            MsgReveal(
              child: typed.isEmpty
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: MsgGroup(
                        children: [
                          for (final h in _hits.take(20))
                            MsgListRow(
                              leading: PersonAvatar(senderKey: h.number, colorIndex: h.colorSeed, name: h.name, size: ChatSize.avatar, photo: contactPhoto(ref, h.photoUri, ChatSize.avatar)),
                              title: h.name,
                              subtitle: h.number,
                              minHeight: 64,
                              onTap: () => _pick(h),
                            ),
                          MsgListRow(
                            leading: const MsgIconTile(icon: Icons.dialpad_rounded, tone: MsgTone.primary),
                            title: 'Send to "$typed"',
                            subtitle: 'Type a full number',
                            minHeight: 64,
                            onTap: phoneNumberFrom(typed) == null ? null : _add,
                          ),
                        ],
                      ),
                    ),
            ),
            MsgReveal(
              child: !(_numbers.length > 1)
                  ? null
                  : Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: SheetCard(
                        children: [
                          ListTile(
                            minTileHeight: 64,
                            leading: const MsgIconTile(icon: Icons.group_outlined, tone: MsgTone.primary),
                            title: Text('Send as a group', style: theme.textTheme.titleMedium),
                            subtitle: Text(
                              ref.watch(settingProvider('mms.group')) == 'sms' ? 'A separate SMS to each' : 'Everyone sees each other. Sent as MMS',
                              style: muted,
                            ),
                            // The same switch as Settings, Group messages.
                            trailing: Switch(
                              value: ref.watch(settingProvider('mms.group')) != 'sms',
                              onChanged: (v) => ref.read(settingsProvider.notifier).setSetting('mms.group', v ? 'mms' : 'sms'),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
      if (browsing) ...[
        if (_favourites.isNotEmpty) ...[
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
          box(Align(alignment: AlignmentDirectional.centerStart, child: _label('FAVOURITES'))),
          const SliverToBoxAdapter(child: SizedBox(height: 10)),
          SliverToBoxAdapter(child: FavouriteStrip(people: _favourites, picked: (h) => _numbers.contains(h.number), onTap: _toggle)),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
        box(Align(alignment: AlignmentDirectional.centerStart, child: _label('ALL CONTACTS'))),
        const SliverToBoxAdapter(child: SizedBox(height: MsgSpace.sm)),
        SliverPadding(
          padding: side,
          sliver: _card(
            all.length + extra,
            (i) => i < extra
                ? MsgListRow(
                    leading: const MsgIconTile(icon: Icons.group_add_outlined, tone: MsgTone.primary),
                    title: 'New group',
                    subtitle: 'Pick two or more people',
                    trailing: const MsgChevron(),
                    minHeight: 64,
                    onTap: () {
                      setState(() => _group = true);
                      _focus.requestFocus();
                    },
                  )
                : _contact(all[i - extra]),
          ),
        ),
      ],
      // Without contacts: the recent chats.
      if (typed.isEmpty && _numbers.isEmpty && all != null && all.isEmpty && _recent.isNotEmpty) ...[
        const SliverToBoxAdapter(child: SizedBox(height: 20)),
        box(Align(alignment: AlignmentDirectional.centerStart, child: _label('RECENT'))),
        const SliverToBoxAdapter(child: SizedBox(height: MsgSpace.sm)),
        SliverPadding(
          padding: side,
          sliver: _card(_recent.length, (i) {
            final r = _recent[i];
            return ListTile(
              minTileHeight: 64,
              leading: PersonAvatar.sender(title: r.title, kind: r.kind, colorSeed: r.colorSeed, isContact: r.isContact, size: ChatSize.avatar),
              title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium),
              onTap: () => context.pushReplacement(Routes.chat(r.chatId), extra: widget.text),
            );
          }),
        ),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: MsgSpace.xl)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return PopScope(
      canPop: !_group,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _group = false);
      },
      child: Scaffold(
        backgroundColor: cs.surface,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: 13),
                child: Row(
                  spacing: MsgSpace.sm,
                  children: [
                    AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(header: true, child: Text(_group ? 'New group' : 'New message', style: theme.textTheme.titleLarge)),
                          if (_group) Text('Pick two or more people', style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: _field,
                  builder: (context, _) => CustomScrollView(slivers: _slivers(_field.text.trim())),
                ),
              ),
              ListenableBuilder(
                listenable: _field,
                // Only once there is somebody, or something typed.
                builder: (context, _) => !(_group || _numbers.isNotEmpty || _field.text.trim().isNotEmpty)
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(MsgSpace.screenMargin, 0, MsgSpace.screenMargin, MsgSpace.xl),
                        child: AppButton(
                          label: 'Next',
                          type: AppButtonType.primary,
                          fullWidth: true,
                          onPressed: _count >= (_group ? 2 : 1) ? _next : null,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
