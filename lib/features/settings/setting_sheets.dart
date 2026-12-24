import '../library/actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/motion/motion.dart';
import '../../core/settings/setting_def.dart';
import '../../core/settings/settings_store.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/animated_amount.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/msg_bottom_sheet.dart';
import '../../shared/widgets/msg_ink_well.dart';
import '../../shared/widgets/msg_list.dart';
import '../safety/about_page.dart' show AppIcon;
import 'floating_header_sheet.dart';
import 'settings_model.dart';
import 'swipe_picture.dart';

/// What a level of motion does (board MotionSet).
const _motionLines = {
  'auto': 'Fits your phone',
  'expressive': 'Springs and shape changes',
  'subtle': 'No bounce',
  'off': 'Short fades only',
};

/// Rows that delete on their own: with the bin off that is for good.
const _autoDeletes = {'otp.autoDelete', 'cleanup.oldPromo', 'cleanup.oldBlocked'};

/// The radio list for a choice row, in the form its board gives it.
Future<void> chooseSetting(BuildContext context, WidgetRef ref, SettingDef d, void Function(Object) write) async {
  final container = ProviderScope.containerOf(context);
  if (d.key == 'ui.floatingHeader') {
    return showMsgSheet<void>(
      context,
      builder: (_) => Consumer(
        builder: (_, ref, _) => FloatingHeaderSheet(def: d, now: ref.watch(settingProvider(d.key)) as String, write: write),
      ),
    );
  }
  var options = d.options;
  if (d.key == 'home.openChip') {
    final chips = (ref.read(settingProvider('home.chips')) as List).cast<String>();
    options = [for (final o in options) if (!chips.contains('-${o.value}')) o];
  }
  final picked = await showMsgSheet<Object>(
    context,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final now = ref.watch(settingProvider(d.key));
        final sims = ref.watch(simsProvider) ?? const [];
        final systemOff = d.key == 'ui.motion' && MediaQuery.disableAnimationsOf(context);
        void pick(Object v) => Navigator.of(context).pop(v);
        final swipe = d.key == 'home.swipeRight' || d.key == 'home.swipeLeft';
        return MsgBottomSheet(
          title: d.label,
          showClose: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: MsgSpace.md,
            children: [
              if (d.key == 'ui.header')
                _HeaderPicker(selected: now as String, options: options, onPick: pick)
              else ...[
                if (swipe) SwipePicture(action: now as String, right: d.key == 'home.swipeRight'),
                MsgGroup(
                  children: [
                    for (final o in options)
                      _RadioRow(
                        label: o.label,
                        line: switch (d.key) {
                          'ui.motion' => _motionLines[o.value],
                          'send.simNewChats' => switch (o.value) {
                            'sim1' when sims.isNotEmpty && sims[0].isNotEmpty => sims[0],
                            'sim2' when sims.length > 1 && sims[1].isNotEmpty => sims[1],
                            _ => null,
                          },
                          _ => null,
                        },
                        selected: o.value == (systemOff ? 'off' : now),
                        onTap: () => pick(o.value),
                      ),
                  ],
                ),
              ],
              if (switch (d.key) {
                    'ui.header' =>
                      'Tall keeps the buttons and the first chats within reach of your thumb. '
                          'It shrinks to the normal header as soon as you scroll.',
                    'ui.motion' => 'If your phone\'s Remove animations is on, Messages is always Off.',
                    'send.simNewChats' => 'Existing chats use the SIM of the last message you received.',
                    _ => null,
                  }
                  case final note?)
                MsgInfoLine(text: note),
            ],
          ),
        );
      },
    ),
  );
  if (picked == null || !context.mounted) return;
  if (d.key == 'cleanup.binDays' && picked == 0 && container.read(settingProvider(d.key)) != 0) {
    if (!await confirmBinOff(context)) return;
  } else if (_autoDeletes.contains(d.key) && picked != 0 && !await confirmForGood(context, container)) {
    return;
  }
  write(picked);
}

/// True unless the bin is off and the user declines a delete that cannot be undone.
Future<bool> confirmForGood(BuildContext context, ProviderContainer container) async =>
    container.read(settingProvider('cleanup.binDays')) != 0 ||
    await _ask(context, 'The recycle bin is off', 'Cancel', 'Turn on');

/// Words from board BinOffAsk. The main button is the lowest.
Future<bool> _ask(BuildContext context, String title, String no, String yes) async =>
    await showMsgSheet<bool>(
      context,
      builder: (context) => MsgBottomSheet(
        title: title,
        showClose: false,
        actions: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: MsgSpace.sm,
          children: [
            AppButton(label: yes, type: AppButtonType.outline, fullWidth: true, onPressed: () => Navigator.of(context).pop(true)),
            AppButton(label: no, type: AppButtonType.primary, fullWidth: true, onPressed: () => Navigator.of(context).pop(false)),
          ],
        ),
        child: const Text('Deleted messages will be gone for good, including the ones Messages deletes for you.'),
      ),
    ) ??
    false;

class _RadioRow extends StatelessWidget {
  const _RadioRow({required this.label, this.line, required this.selected, required this.onTap});
  final String label;
  final String? line;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: MsgInkWell.row(
        onTap: () {
          MsgHaptics.tick();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: MsgSpace.tapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: MsgSpace.lg, vertical: MsgSpace.sm),
            child: Row(
              spacing: MsgSpace.md,
              children: [
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: selected ? cs.primary : cs.outline,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: tt.titleMedium!.copyWith(color: cs.onSurface)),
                      if (line case final l?) Text(l, style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Board SetHeader: each size drawn small.
class _HeaderPicker extends StatelessWidget {
  const _HeaderPicker({required this.selected, required this.options, required this.onPick});
  final String selected;
  final List<SettingOption> options;
  final void Function(Object) onPick;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    Widget bar() => Container(
      height: MsgSpace.sm,
      margin: const EdgeInsets.only(top: MsgSpace.sm),
      decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: MsgShape.fullR),
    );
    Widget name(TextStyle style) => Text(
      'Messages',
      textScaler: TextScaler.noScaling,
      style: style.copyWith(color: cs.onSurface, fontWeight: FontWeight.w700),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: MsgSpace.md,
        children: [
          for (final o in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: o.value == selected,
                label: '${o.label} header',
                excludeSemantics: true,
                child: MsgInkWell(
                  material: true,
                  borderRadius: MsgShape.cardR,
                  onTap: () {
                    MsgHaptics.tick();
                    onPick(o.value);
                  },
                  child: Ink(
                    padding: const EdgeInsets.all(MsgSpace.md),
                    decoration: BoxDecoration(
                      borderRadius: MsgShape.cardR,
                      border: Border.all(
                        color: o.value == selected ? cs.primary : cs.outlineVariant,
                        width: o.value == selected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          height: 128,
                          padding: const EdgeInsets.all(MsgSpace.sm),
                          decoration: BoxDecoration(color: cs.surface, borderRadius: MsgShape.mediumR),
                          clipBehavior: Clip.hardEdge,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // A picture, so it does not grow with the font.
                              if (o.value == 'tall')
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    spacing: MsgSpace.xs,
                                    children: [const AppIcon(size: 20), name(tt.titleSmall!)],
                                  ),
                                )
                              else
                                name(tt.labelSmall!),
                              for (var i = 0; i < (o.value == 'tall' ? 3 : 5); i++) bar(),
                            ],
                          ),
                        ),
                        const SizedBox(height: MsgSpace.sm),
                        Text(o.label, style: tt.titleMedium!.copyWith(color: cs.onSurface)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> editSlider(BuildContext context, SettingDef d, int now, void Function(Object) write) =>
    showMsgSheet<void>(context, builder: (_) => _SliderSheet(def: d, now: now, write: write));

class _SliderSheet extends StatefulWidget {
  const _SliderSheet({required this.def, required this.now, required this.write});
  final SettingDef def;
  final int now;
  final void Function(Object) write;

  @override
  State<_SliderSheet> createState() => _SliderSheetState();
}

class _SliderSheetState extends State<_SliderSheet> {
  late var _value = widget.now.toDouble();

  @override
  Widget build(BuildContext context) {
    final d = widget.def;
    return MsgBottomSheet(
      title: d.label,
      description: d.sub,
      showClose: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedValueText(value: _value, text: d.display(_value.round()), style: Theme.of(context).textTheme.titleLarge),
          Slider(
            value: _value,
            min: d.min!.toDouble(),
            max: d.max!.toDouble(),
            divisions: (d.max! - d.min!) ~/ d.step!,
            label: d.display(_value.round()),
            semanticFormatterCallback: (x) => d.display(x.round()),
            onChanged: (x) => setState(() => _value = x),
            onChangeEnd: (x) => widget.write(x.round()),
          ),
        ],
      ),
    );
  }
}

Future<void> editText(BuildContext context, SettingDef d, String now, void Function(Object) write) =>
    showMsgSheet<void>(context, builder: (_) => _TextSheet(def: d, now: now, write: write));

class _TextSheet extends StatefulWidget {
  const _TextSheet({required this.def, required this.now, required this.write});
  final SettingDef def;
  final String now;
  final void Function(Object) write;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final _text = TextEditingController(text: widget.now);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    widget.write(_text.text.trim());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => MsgBottomSheet(
    title: widget.def.label,
    description: widget.def.sub,
    showClose: false,
    actions: AppButton(label: 'Save', type: AppButtonType.primary, fullWidth: true, onPressed: _save),
    child: TextField(controller: _text, autofocus: true, maxLength: widget.def.maxLength, onSubmitted: (_) => _save()),
  );
}
