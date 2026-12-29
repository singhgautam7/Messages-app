import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart' hide Chip;
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/channel/api.g.dart';
import '../../core/data/apis.dart';
import '../../core/motion/motion.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_icon_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import '../library/actions.dart';
import '../safety/rate_sheet.dart';
import '../settings/setting_rows.dart' show RowShell;
import 'chip_bar.dart' show chipLabels;
import 'home_providers.dart';

const _iconKey = 'home.profileIcon';

/// `mark`, `initial:G`, `icon:Rocket`, or `emoji:…` chosen before there were icons.
final profileIconProvider = NotifierProvider<ProfileIconNotifier, String>(ProfileIconNotifier.new);

class ProfileIconNotifier extends Notifier<String> {
  @override
  String build() => ref.watch(prefsProvider).getString(_iconKey) ?? 'mark';

  void choose(String icon) {
    ref.read(prefsProvider).setString(_iconKey, icon);
    state = icon;
  }
}

/// What [ProfileIconSheet] offers, by the name that is stored and read aloud: never change a name.
const profileIcons = <String, IconData>{
  'Smile': Icons.mood_rounded,
  'Person': Icons.person_rounded,
  'Heart': Icons.favorite_rounded,
  'Star': Icons.star_rounded,
  'Paw': Icons.pets_rounded,
  'Rabbit': Icons.cruelty_free_rounded,
  'Flower': Icons.local_florist_rounded,
  'Leaf': Icons.eco_rounded,
  'Tree': Icons.park_rounded,
  'Sun': Icons.wb_sunny_rounded,
  'Moon': Icons.bedtime_rounded,
  'Snowflake': Icons.ac_unit_rounded,
  'Flame': Icons.local_fire_department_rounded,
  'Lightning': Icons.bolt_rounded,
  'Waves': Icons.waves_rounded,
  'Mountain': Icons.landscape_rounded,
  'Coffee': Icons.local_cafe_rounded,
  'Pizza': Icons.local_pizza_rounded,
  'Ice cream': Icons.icecream_rounded,
  'Cake': Icons.cake_rounded,
  'Cricket': Icons.sports_cricket_rounded,
  'Football': Icons.sports_soccer_rounded,
  'Game': Icons.sports_esports_rounded,
  'Trophy': Icons.emoji_events_rounded,
  'Music': Icons.music_note_rounded,
  'Headphones': Icons.headphones_rounded,
  'Camera': Icons.photo_camera_rounded,
  'Film': Icons.movie_rounded,
  'Palette': Icons.palette_rounded,
  'Book': Icons.menu_book_rounded,
  'Bicycle': Icons.pedal_bike_rounded,
  'Car': Icons.directions_car_rounded,
  'Plane': Icons.flight_rounded,
  'Rocket': Icons.rocket_launch_rounded,
  'Globe': Icons.public_rounded,
  'Diamond': Icons.diamond_rounded,
};

/// The chosen icon on its disc.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.icon, required this.size});
  final String icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final at = icon.indexOf(':');
    final glyph = icon.startsWith('icon:') ? profileIcons[icon.substring(5)] : null;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
      child: glyph != null
          ? Icon(glyph, size: size * 0.55, color: cs.onPrimaryContainer)
          : at < 0 || icon.startsWith('icon:')
          ? AppMark(size: size * 0.62, color: cs.onPrimaryContainer)
          : Text(
              icon.substring(at + 1),
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w600, color: cs.onPrimaryContainer),
            ),
    );
  }
}

/// The header's way into the profile sheet (board Home).
class ProfileButton extends ConsumerWidget {
  const ProfileButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    button: true,
    label: 'Profile and settings',
    excludeSemantics: true,
    onTap: onPressed,
    child: InkResponse(
      onTap: onPressed,
      radius: MsgSpace.tapTarget / 2,
      child: SizedBox.square(
        dimension: MsgSpace.tapTarget,
        child: Center(child: ProfileAvatar(icon: ref.watch(profileIconProvider), size: 40)),
      ),
    ),
  );
}

/// Boards ProfileSheet and ProfileSheetFull.
Future<void> showProfileSheet(BuildContext context, WidgetRef ref) async {
  // Read before the sheet opens, so that it doesn't change under the finger.
  final counts = await ref.read(chatsApiProvider).libraryCounts().then<LibraryCounts?>((c) => c, onError: (_) => null);
  if (!context.mounted) return;
  // Everything else opens over the sheet, so that Back returns to it.
  final picked = await showMsgSheet<String>(context, bare: true, builder: (_) => _ProfileSheet(counts));
  if (picked == 'read' && context.mounted) await _markAll(context, ref);
}

/// Boards MarkRead and MarkedRead: at once under All, else asked which.
Future<void> _markAll(BuildContext context, WidgetRef ref) async {
  final state = ref.read(homeProvider);
  var chip = state.chip;
  if (chip != Chip.all) {
    int unread(Chip c) => state.counts[c]?.unreadChats ?? 0;
    String chats(int n) => n == 1 ? '1 chat' : '$n chats';
    final picked = await askSheet<Object>(
      context,
      title: 'Mark as read',
      choices: [
        (value: false, label: 'Cancel', type: AppButtonType.text),
        (value: Chip.all, label: 'All messages across all categories', type: AppButtonType.normal),
        (value: chip, label: '${chipLabels[chip]}, ${chats(unread(chip))}', type: AppButtonType.primary),
      ],
    );
    if (picked is! Chip || !context.mounted) return;
    chip = picked;
  }
  final api = ref.read(chatsApiProvider);
  final result = await api.markAllRead(chip);
  ref.read(homeProvider.notifier).reload();
  if (!context.mounted) return;
  final n = int.tryParse(result.args?.firstOrNull ?? '') ?? 0;
  final token = result.id;
  report(
    context,
    ref,
    result,
    n == 1 ? '1 chat marked as read' : '$n chats marked as read',
    undo: token == null ? null : () async {
      await api.undoMarkRead(token);
      ref.read(homeProvider.notifier).reload();
    },
  );
}

/// How much of the room below the status bar the sheet opens at (board ProfileSheet: 624 of 748).
const _partly = 0.834;

/// A flick: faster than this goes to the next stop in its direction.
const _fling = 500.0;

/// The list under a sheet that opens part way. The finger grows the sheet to the whole screen first and only then
/// scrolls the list; from the top of the list it folds it back, then closes it (board Motion).
class _ProfileSheet extends ConsumerStatefulWidget {
  const _ProfileSheet(this.counts);
  final LibraryCounts? counts;

  @override
  ConsumerState<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends ConsumerState<_ProfileSheet> with SingleTickerProviderStateMixin {
  /// The sheet's height.
  late final _height = AnimationController.unbounded(vsync: this);
  late final _scroll = _SheetScroll(this);
  double _full = 0;

  /// The status bar, which only the full sheet reaches.
  double _top = 0;
  var _closing = false;

  /// What opened over the sheet is still there.
  var _opening = false;
  late LibraryCounts? _counts = widget.counts;

  bool get _off => MsgMotion.levelOf(context) == MotionLevel.off;
  double get _part => _off ? _full : (_full - _top) * _partly;
  double get _h => _height.value.clamp(0, _full);
  bool get _isFull => _h > _full - .5;
  bool get _atRest => _isFull || (_h - _part).abs() < .5;

  /// 0 part way, 1 full.
  double get _t => _off ? 1 : ((_h - _part) / (_full - _part)).clamp(0, 1);

  @override
  void dispose() {
    _height.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The finger moved down by [dy].
  void _drag(double dy) => _height.value = (_h - dy).clamp(0, _full);

  /// The finger let go, growing the sheet at [velocity].
  void _release(double velocity) {
    if (_closing) return;
    final stops = [0.0, if (!_off) _part, _full];
    final h = _h;
    final target = velocity > _fling
        ? stops.firstWhere((s) => s > h, orElse: () => _full)
        : velocity < -_fling
        ? stops.lastWhere((s) => s < h, orElse: () => 0)
        : stops.reduce((a, b) => (a - h).abs() < (b - h).abs() ? a : b);
    if (target == 0) {
      _close();
    } else if (_off) {
      _height.value = target;
    } else {
      final spring = MsgMotion.spatial(MsgMotion.levelOf(context), MsgMotion.springDefault);
      _height.animateWith(SpringSimulation(spring, h, target, velocity)).then((_) => _height.value = target);
    }
  }

  void _close() {
    _closing = true;
    Navigator.of(context).pop();
  }

  Future<void> _pick(String value) async {
    if (value == 'read') return Navigator.of(context).pop(value);
    // A second tap before the first is on screen.
    if (_opening) return;
    _opening = true;
    try {
      switch (value) {
        case 'icon':
          await showMsgSheet<void>(context, builder: (_) => const ProfileIconSheet());
        case 'rate':
          await showRateSheet(context);
        default:
          await context.push<void>(value);
      }
    } finally {
      _opening = false;
    }
    if (!mounted) return;
    try {
      final counts = await ref.read(chatsApiProvider).libraryCounts();
      if (mounted) setState(() => _counts = counts);
    } catch (_) {
      // The old counts stay.
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // The sheet's route takes the inset out of MediaQuery.
    _top = MediaQueryData.fromView(View.of(context)).padding.top;
    final content = Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) => _drag(d.delta.dy),
          onVerticalDragEnd: (d) => _release(-d.velocity.pixelsPerSecond.dy),
          child: _header(context),
        ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
            padding: EdgeInsets.fromLTRB(
              MsgSpace.screenMargin,
              0,
              MsgSpace.screenMargin,
              28 + MediaQuery.paddingOf(context).bottom,
            ),
            child: _list(context),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (_full != box.maxHeight) {
          final was = _full;
          _full = box.maxHeight;
          // Opens part way; with motion off, full.
          _height.value = was == 0 ? _part : _height.value * _full / was;
        }
        return Column(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _close,
                child: const SizedBox.expand(),
              ),
            ),
            AnimatedBuilder(
              animation: _height,
              child: content,
              builder: (context, child) => SizedBox(
                height: _h,
                width: double.infinity,
                child: Material(
                  color: cs.surfaceContainerLow,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(MsgShape.extraLarge * (1 - _t))),
                  // Below its part height the sheet slides out whole.
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: max(_h, _part),
                    maxHeight: max(_h, _part),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final row = Row(
      children: [
        ProfileAvatar(icon: ref.watch(profileIconProvider), size: 48),
        const SizedBox(width: MsgSpace.md),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text('Messages', style: theme.textTheme.titleMedium!.copyWith(fontSize: 18, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(width: MsgSpace.md),
        AppIconButton(icon: Icons.edit_outlined, semanticLabel: 'Change icon', size: 36, onPressed: () => _pick('icon')),
        AnimatedBuilder(
          animation: _height,
          builder: (context, _) => MsgReveal(
            axis: Axis.horizontal,
            alignment: Alignment.centerRight,
            child: !_isFull
                ? null
                : Padding(
                    padding: const EdgeInsets.only(left: MsgSpace.md),
                    child: AppIconButton(icon: Icons.close_rounded, semanticLabel: 'Close', size: 36, onPressed: _close),
                  ),
          ),
        ),
      ],
    );
    return AnimatedBuilder(
      animation: _height,
      child: row,
      builder: (context, child) => Stack(
        children: [
          // The handle goes as the sheet meets the top.
          Positioned(
            top: MsgSpace.md,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(color: cs.outline.withValues(alpha: 1 - _t), borderRadius: MsgShape.fullR),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(MsgSpace.screenMargin, lerpDouble(30, 13 + _top, _t)!, MsgSpace.screenMargin, 10),
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final c = _counts;

    // The groups and rows of the Settings page. A row that opens a page has its chevron.
    Widget block(String? title, List<(IconData, String, String, int?)> rows, {bool last = false}) => Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : MsgSpace.screenMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) MsgSectionHeader(title: title),
          MsgGroup(
            children: [
              for (final (icon, label, value, count) in rows)
                RowShell(
                  icon: icon,
                  label: label,
                  onTap: () => _pick(value),
                  trailing: value == 'read' || value == 'rate'
                      ? null
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: MsgSpace.sm,
                          children: [
                            if (count != null && count > 0)
                              Text('$count', style: theme.textTheme.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                ),
            ],
          ),
        ],
      ),
    );

    // Shrinks rather than overflows at the largest text.
    Widget fit(Widget child) => FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: child);

    Widget tile(IconData icon, String label, String route, int? count) => Expanded(
      child: Semantics(
        button: true,
        label: count == null ? label : '$label, $count',
        excludeSemantics: true,
        onTap: () => _pick(route),
        child: MsgGroup(
          children: [
            MsgInkWell.row(
              onTap: () => _pick(route),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: MsgSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Row(
                      spacing: MsgSpace.xs,
                      children: [
                        MsgIconTile(icon: icon, tone: MsgTone.primary),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: fit(
                              Text(
                                '${count ?? ''}',
                                style: theme.textTheme.titleMedium!.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    fit(Text(label, style: theme.textTheme.labelLarge!.copyWith(fontSize: 14, fontWeight: FontWeight.w600))),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        block('Actions', const [(Icons.done_all_rounded, 'Mark all as read', 'read', null)]),
        // The three tiles and the list under them are one group.
        const MsgSectionHeader(title: 'Folders'),
        Padding(
          padding: const EdgeInsets.only(bottom: MsgSpace.sm),
          // One height for all three, also when the largest text shrinks one label.
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: MsgSpace.sm,
              children: [
                tile(Icons.edit_note_rounded, 'Drafts', Routes.drafts, c?.drafts),
                tile(Icons.schedule_rounded, 'Scheduled', Routes.scheduled, c?.scheduled),
                tile(Icons.star_border_rounded, 'Starred', Routes.starred, c?.starred),
              ],
            ),
          ),
        ),
        block(null, [
          (Icons.archive_outlined, 'Archived', Routes.archived, c?.archived),
          (Icons.report_gmailerrorred_rounded, 'Spam', Routes.spam, c?.spam),
          (Icons.block_rounded, 'Blocked contacts', Routes.blocked, c?.blocked),
          (Icons.delete_outlined, 'Recycle bin', Routes.bin, c?.bin),
        ]),
        block('App', [
          (Icons.settings_outlined, 'Settings', Routes.settings, null),
          (Icons.verified_user_outlined, 'Permissions', Routes.permissions, null),
          (Icons.bar_chart_rounded, 'Analytics', Routes.analytics, null),
          (Icons.save_outlined, 'Backup', Routes.settingsPage('Backup'), null),
        ]),
        block('Help', [
          (Icons.star_border_rounded, 'Rate the app', 'rate', null),
          (Icons.feedback_outlined, 'Feedback', Routes.feedback, null),
          (Icons.slideshow_outlined, 'Welcome tour', Routes.settingsPage('Welcome tour'), null),
          (Icons.help_outline_rounded, 'FAQ', Routes.faq, null),
          (Icons.info_outline_rounded, 'About', Routes.about, null),
        ], last: true),
      ],
    );
  }
}

/// Hands the list's drags to the sheet while the sheet has somewhere to go.
class _SheetScroll extends ScrollController {
  _SheetScroll(this.sheet);
  final _ProfileSheetState sheet;

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _SheetPosition(sheet, physics: physics, context: context, oldPosition: oldPosition);
}

class _SheetPosition extends ScrollPositionWithSingleContext {
  _SheetPosition(this.sheet, {required super.physics, required super.context, super.oldPosition});
  final _ProfileSheetState sheet;

  @override
  void applyUserOffset(double delta) {
    if (pixels <= minScrollExtent && (delta > 0 || !sheet._isFull)) {
      sheet._drag(delta);
    } else {
      super.applyUserOffset(delta);
    }
  }

  @override
  void goBallistic(double velocity) {
    // Also called as the sheet's own spring resizes the list: that one runs on.
    if (sheet._atRest || sheet._height.isAnimating) {
      super.goBallistic(sheet._isFull ? velocity : 0);
      return;
    }
    super.goBallistic(0);
    sheet._release(velocity);
  }
}

/// Board ProfileIcon. In place of its emoji field: a grid of icons, as in Kuber's picker.
class ProfileIconSheet extends ConsumerStatefulWidget {
  const ProfileIconSheet({super.key});

  @override
  ConsumerState<ProfileIconSheet> createState() => _ProfileIconSheetState();
}

class _ProfileIconSheetState extends ConsumerState<ProfileIconSheet> {
  late final String _was = ref.read(profileIconProvider);
  late String _kind = switch (_was.split(':').first) {
    'emoji' => 'icon',
    final kind => kind,
  };
  late final _initial = TextEditingController(text: _was.startsWith('initial:') ? _was.substring(8) : 'M');

  /// Null while an emoji from before stays.
  late String? _icon = _was.startsWith('icon:')
      ? _was.substring(5)
      : _was.startsWith('emoji:')
      ? null
      : profileIcons.keys.first;

  @override
  void dispose() {
    _initial.dispose();
    super.dispose();
  }

  /// The app mark for no letter. One character as it is seen.
  String get _value {
    if (_kind == 'icon') return _icon == null ? _was : 'icon:$_icon';
    final text = _initial.text.trim().characters;
    return _kind == 'mark' || text.isEmpty ? 'mark' : 'initial:${text.first.toUpperCase()}';
  }

  void _show(String kind) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _kind = kind);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    Widget option(String kind, String label, Widget child) =>
        _Choice(size: 56, selected: _kind == kind, label: label, onTap: () => _show(kind), child: child);

    return MsgBottomSheet(
      title: 'Your icon',
      showClose: false,
      description: 'Shown at the top of Home. Only you see it.',
      // MsgReveal below moves the height.
      reflow: false,
      actions: AppButton(
        label: 'Save',
        type: AppButtonType.primary,
        fullWidth: true,
        onPressed: () {
          ref.read(profileIconProvider.notifier).choose(_value);
          Navigator.of(context).pop();
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: MsgSpace.md,
            children: [
              option('mark', 'App mark', Builder(builder: (context) => AppMark(size: 28, color: IconTheme.of(context).color!))),
              option(
                'initial',
                'Initial',
                Text(_initial.text.characters.isEmpty ? 'A' : _initial.text.characters.first.toUpperCase()),
              ),
              option('icon', 'Icon', _icon == null ? Text(_was.substring(6)) : Icon(profileIcons[_icon] ?? profileIcons.values.first)),
            ],
          ),
          MsgReveal(
            child: _kind == 'mark'
                ? null
                : Padding(
                    key: ValueKey(_kind),
                    padding: const EdgeInsets.only(top: MsgSpace.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: MsgSpace.sm,
                      children: [
                        Text(
                          (_kind == 'initial' ? 'Initial' : 'Icon').toUpperCase(),
                          style: theme.textTheme.labelMedium!.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600, letterSpacing: 0.8),
                        ),
                        if (_kind == 'initial')
                          Semantics(
                            label: 'Initial',
                            child: TextField(controller: _initial, onChanged: (_) => setState(() {})),
                          )
                        else
                          _grid(),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Six across on a phone, more on a wide screen, always in full rows. The outer circles stand on the sheet's margins.
  Widget _grid() => LayoutBuilder(
    builder: (context, box) {
      final fit = (box.maxWidth + MsgSpace.xs) ~/ (MsgSpace.tapTarget + MsgSpace.xs);
      final across = const [12, 9, 6].firstWhere((n) => n <= fit, orElse: () => fit);
      final names = profileIcons.keys.toList();
      return Column(
        spacing: MsgSpace.sm,
        children: [
          for (var i = 0; i < names.length; i += across)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var j = i; j < i + across; j++)
                  j < names.length
                      ? _Choice(
                          size: MsgSpace.tapTarget,
                          selected: _icon == names[j],
                          label: names[j],
                          onTap: () => setState(() => _icon = names[j]),
                          child: Icon(profileIcons[names[j]]),
                        )
                      : const SizedBox.square(dimension: MsgSpace.tapTarget),
              ],
            ),
        ],
      );
    },
  );
}

/// A circle to choose; chosen, a filled rounded square.
class _Choice extends StatelessWidget {
  const _Choice({required this.size, required this.selected, required this.label, required this.onTap, required this.child});
  final double size;
  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ink = selected ? cs.onPrimary : cs.onSurface;
    // Half the size is a circle: from "full" the corners would only move at the very end.
    final radius = BorderRadius.circular(selected ? MsgShape.large : size / 2);
    void tap() {
      if (!selected) MsgHaptics.tick();
      onTap();
    }

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: tap,
      child: Pressable(
        kind: PressKind.card,
        child: AnimatedContainer(
          duration: MsgMotion.levelOf(context) == MotionLevel.off ? Duration.zero : MsgMotion.fast,
          curve: MsgMotion.curveEffects,
          width: size,
          height: size,
          decoration: BoxDecoration(color: selected ? cs.primary : cs.surfaceContainerHigh, borderRadius: radius),
          child: MsgInkWell(
            borderRadius: radius,
            material: true,
            onTap: tap,
            child: Center(
              child: IconTheme(
                data: IconThemeData(color: ink, size: size * 0.46),
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: ink),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The app's own mark, an open bubble with a dot (specs/design/Messages-design/app-icon/icon.md).
class AppMark extends StatelessWidget {
  const AppMark({super.key, required this.size, required this.color, this.dot});
  final double size;
  final Color color;

  /// The dot's own colour, if not [color].
  final Color? dot;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _Mark(color, dot ?? color));
}

class _Mark extends CustomPainter {
  const _Mark(this.color, this.dot);
  final Color color, dot;

  @override
  void paint(Canvas canvas, Size size) {
    // On the icon's 108 grid; the boards show the 60 in the middle.
    const curve = Radius.circular(13);
    canvas
      ..scale(size.width / 60)
      ..translate(-24, -24)
      ..drawPath(
        Path()
          ..moveTo(57, 33)
          ..lineTo(47, 33)
          ..arcToPoint(const Offset(34, 46), radius: curve, clockwise: false)
          ..lineTo(34, 74)
          ..lineTo(46, 64.5)
          ..lineTo(61, 64.5)
          ..arcToPoint(const Offset(74, 51.5), radius: curve, clockwise: false)
          ..lineTo(74, 50),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(const Offset(72, 35), 6.5, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_Mark old) => old.color != color || old.dot != dot;
}
