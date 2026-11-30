import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline/sync.dart';
import '../core/theme.dart';

Palette get pal => AppTheme.p;

TextStyle get tCaption => TextStyle(fontSize: 12, height: 16 / 12, color: pal.inkMuted);
TextStyle get tStrong => TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: pal.ink);
TextStyle get tSection => TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: pal.ink);

// ------------------------------------------------------------------ page
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.title, this.actions = const [], required this.child, this.scroll = true});
  final String title;
  final List<Widget> actions;
  final Widget child;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        runSpacing: 8,
        spacing: 12,
        children: [
          Text(title, style: TextStyle(fontSize: 28, height: 34 / 28, fontWeight: FontWeight.w600, color: pal.ink)),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
        ],
      ),
    );
    return ColoredBox(
      color: pal.bg,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        header,
        Expanded(
          child: scroll
              ? SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), child: child)
              : Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), child: child),
        ),
      ]),
    );
  }
}

class CardBox extends StatelessWidget {
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.title, this.trailing});
  final Widget child;
  final EdgeInsets padding;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: pal.line),
        boxShadow: pal.brightness == Brightness.light
            ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 4, offset: Offset(0, 2))]
            : null,
      ),
      padding: padding,
      child: title == null
          ? child
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [Expanded(child: Text(title!, style: tSection)), ?trailing]),
              const SizedBox(height: 12),
              child,
            ]),
    );
  }
}

class Section extends StatelessWidget {
  const Section(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 8, bottom: 10), child: Text(text, style: tSection));
}

// ------------------------------------------------------------- stat tile
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.caption, required this.icon, this.tone = 'accent'});
  final String label, value;
  final String? caption;
  final IconData icon;
  final String tone;

  @override
  Widget build(BuildContext context) {
    final (fg, bgc) = pal.tone(tone);
    return CardBox(
      padding: const EdgeInsets.all(20),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: tCaption),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 26, height: 32 / 26, fontWeight: FontWeight.w700, color: pal.ink)),
            if (caption != null) ...[const SizedBox(height: 4), Text(caption!, style: tCaption)],
          ]),
        ),
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(color: bgc, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, size: 16, color: fg),
        ),
      ]),
    );
  }
}

/// Four tiles across, two under 1000 px, one under 560 px.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final per = c.maxWidth >= 1000 ? 4 : (c.maxWidth >= 560 ? 2 : 1);
      final w = (c.maxWidth - (per - 1) * 16) / per;
      return Wrap(spacing: 16, runSpacing: 16, children: [for (final t in children) SizedBox(width: w, child: t)]);
    });
  }
}

/// Two columns on wide screens, one on narrow.
class TwoCols extends StatelessWidget {
  const TwoCols({super.key, required this.left, required this.right, this.leftFlex = 3, this.rightFlex = 2});
  final Widget left, right;
  final int leftFlex, rightFlex;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 1000) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, const SizedBox(height: 16), right]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: leftFlex, child: left),
        const SizedBox(width: 16),
        Expanded(flex: rightFlex, child: right),
      ]);
    });
  }
}

// ------------------------------------------------------------ status chip
String toneFor(String status) => switch (status) {
      'completed' || 'paid' || 'present' || 'active' || 'approved' || 'sent' || 'delivered' || 'trial' => 'success',
      'booked' || 'confirmed' || 'open' || 'queued' || 'arrived' => 'info',
      'in_progress' || 'draft' || 'pending' => 'violet',
      'late' || 'low' || 'leave' || 'half_day' || 'expiring' || 'waiting' => 'warning',
      'cancelled' || 'no_show' || 'failed' || 'absent' || 'void' || 'reversed' || 'blocked' || 'expired' || 'inactive' => 'error',
      _ => 'accent',
    };

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key, this.label});
  final String status;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final (fg, bgc) = pal.tone(toneFor(status));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bgc, borderRadius: BorderRadius.circular(12)),
      child: Text(label ?? title(status), style: TextStyle(fontSize: 12, height: 16 / 12, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}

// ------------------------------------------------------------------ table
class Col {
  const Col(this.label, {this.flex = 1, this.numeric = false, this.width});
  final String label;
  final int flex;
  final bool numeric;
  final double? width;
}

/// Light table. Uses a lazy list when it has its own height ([expand]).
class SimpleTable extends StatelessWidget {
  const SimpleTable({super.key, required this.columns, required this.rows, this.onTap, this.footer, this.empty = 'Nothing here yet.', this.expand = false, this.selected});
  final List<Col> columns;
  final List<List<Widget>> rows;
  final void Function(int index)? onTap;
  final List<Widget>? footer;
  final String empty;
  final bool expand;
  final int? selected;

  Widget _row(List<Widget> cells, {bool header = false, bool total = false, int? index}) {
    final r = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(children: [
        for (var i = 0; i < columns.length; i++)
          _cell(columns[i], i < cells.length ? cells[i] : const SizedBox()),
      ]),
    );
    final bg = header || total ? pal.subtle : (index != null && index == selected ? pal.primarySoft : null);
    final box = DecoratedBox(
      decoration: BoxDecoration(color: bg, border: Border(bottom: BorderSide(color: pal.line))),
      child: DefaultTextStyle.merge(
        style: header || total ? tStrong : TextStyle(fontSize: 14, color: pal.ink),
        child: r,
      ),
    );
    if (index == null || onTap == null) return box;
    return HoverButton(
      onPressed: () => onTap!(index),
      builder: (context, states) => ColoredBox(
        color: states.isHovered && index != selected ? pal.subtle : const Color(0x00000000),
        child: box,
      ),
    );
  }

  Widget _cell(Col c, Widget w) {
    final aligned = Align(alignment: c.numeric ? Alignment.centerRight : Alignment.centerLeft, child: w);
    if (c.width != null) return SizedBox(width: c.width, child: aligned);
    return Expanded(flex: c.flex, child: Padding(padding: const EdgeInsets.only(right: 8), child: aligned));
  }

  @override
  Widget build(BuildContext context) {
    final head = _row([for (final c in columns) Text(c.label)], header: true);
    final Widget body;
    if (rows.isEmpty) {
      body = Padding(padding: const EdgeInsets.all(16), child: Text(empty, style: tCaption));
    } else if (expand) {
      body = Expanded(
        child: ListView.builder(itemCount: rows.length, itemBuilder: (_, i) => _row(rows[i], index: i)),
      );
    } else {
      body = Column(children: [for (var i = 0; i < rows.length; i++) _row(rows[i], index: i)]);
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: pal.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: pal.line),
      ),
      child: Column(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head,
        body,
        if (footer != null && rows.isNotEmpty) _row(footer!, total: true),
      ]),
    );
  }
}

// ------------------------------------------------------------ async view
/// Loads data once, shows a spinner, an error with Try again, or the content.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;
  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _f = widget.load();
  T? _last;

  /// True while refreshing because newer data arrived: errors then keep the
  /// content on screen instead of replacing it.
  bool _quiet = false;

  /// The spinner only appears if loading takes noticeably long, so a screen
  /// that opens from the saved copy never flashes it.
  bool _slow = false;
  Timer? _slowTimer;

  @override
  void initState() {
    super.initState();
    _startSlowTimer();
    Sync.instance.dataVersion.addListener(_onNewData);
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    Sync.instance.dataVersion.removeListener(_onNewData);
    super.dispose();
  }

  void _startSlowTimer() {
    _slow = false;
    _slowTimer?.cancel();
    _slowTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  void _onNewData() {
    if (!mounted || _last == null) return;
    setState(() {
      _quiet = true;
      _f = widget.load();
    });
  }

  void _reload() => setState(() {
        _quiet = false;
        _f = widget.load();
      });

  @override
  void didUpdateWidget(covariant Loader<T> old) {
    super.didUpdateWidget(old);
    if (old.key != widget.key) {
      _quiet = false;
      _f = widget.load();
      if (_last == null) _startSlowTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _f,
      builder: (context, snap) {
        if (snap.hasError) {
          if (_quiet && _last != null) return widget.builder(context, _last as T, _reload);
          return ErrorBox(toAppError(snap.error!).message, onRetry: _reload);
        }
        if (snap.connectionState != ConnectionState.done) {
          // Keep the old content on screen while refreshing, so nothing flickers.
          if (_last != null) return widget.builder(context, _last as T, _reload);
          if (!_slow) return const SizedBox(height: 120);
          return const Padding(padding: EdgeInsets.all(40), child: Center(child: ProgressRing()));
        }
        _last = snap.data;
        return widget.builder(context, snap.data as T, _reload);
      },
    );
  }
}

class ErrorBox extends StatelessWidget {
  const ErrorBox(this.message, {super.key, this.onRetry});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: InfoBar(
        title: const Text('Could not load'),
        content: Text(message),
        severity: InfoBarSeverity.error,
        isLong: true,
        action: onRetry == null ? null : Button(onPressed: onRetry, child: const Text('Try again')),
      ),
    );
  }
}

// --------------------------------------------------------------- feedback
/// True when a change made after [t] was kept on this computer for later.
bool queuedSince(DateTime t) {
  final q = Sync.instance.lastQueuedAt;
  return q != null && !q.isBefore(t);
}

void toastQueued(BuildContext context) {
  final sync = Sync.instance;
  final when = !sync.online ? 'when the internet is back' : (sync.every == SyncEvery.instant ? 'in a moment' : sync.every.label.toLowerCase());
  displayInfoBar(context, duration: const Duration(seconds: 4), builder: (context, close) {
    return InfoBar(
      title: const Text('Saved on this computer'),
      content: Text('It will be sent to the server $when.'),
      severity: InfoBarSeverity.info,
      action: IconButton(icon: const Icon(FluentIcons.clear), onPressed: close),
    );
  });
}

void toast(BuildContext context, String message, {bool error = false}) {
  displayInfoBar(context, duration: Duration(seconds: error ? 6 : 3), builder: (context, close) {
    return InfoBar(
      title: Text(error ? 'Not saved' : 'Done'),
      content: Text(message),
      severity: error ? InfoBarSeverity.error : InfoBarSeverity.success,
      action: IconButton(icon: const Icon(FluentIcons.clear), onPressed: close),
    );
  });
}

/// Runs an action with error handling. Returns true when it succeeded.
Future<bool> attempt(BuildContext context, Future<void> Function() body, {String? success}) async {
  final started = DateTime.now();
  try {
    await body();
    if (context.mounted) {
      if (queuedSince(started)) {
        toastQueued(context);
      } else if (success != null) {
        toast(context, success);
      }
    }
    return true;
  } catch (e) {
    if (context.mounted) toast(context, toAppError(e).message, error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String message, {String action = 'Continue', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => ContentDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        Button(onPressed: () => Navigator.pop(c, false), child: const Text('Go back')),
        FilledButton(
          style: danger ? ButtonStyle(backgroundColor: WidgetStatePropertyAll(pal.error)) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return r == true;
}

Future<String?> askText(BuildContext context, String title, String label, {String action = 'Save', String initial = '', bool required = true}) async {
  final ctl = TextEditingController(text: initial);
  final r = await showDialog<String>(
    context: context,
    builder: (c) => ContentDialog(
      title: Text(title),
      content: InfoLabel(label: label, child: TextBox(controller: ctl, autofocus: true, maxLines: 3, minLines: 1)),
      actions: [
        Button(onPressed: () => Navigator.pop(c), child: const Text('Go back')),
        FilledButton(
          onPressed: () {
            if (required && ctl.text.trim().isEmpty) return;
            Navigator.pop(c, ctl.text.trim());
          },
          child: Text(action),
        ),
      ],
    ),
  );
  ctl.dispose();
  return r;
}

// ---------------------------------------------------------------- inputs
final moneyInput = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];
final signedInput = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))];

class Field extends StatelessWidget {
  const Field(this.label, this.controller, {super.key, this.number = false, this.hint, this.lines = 1, this.obscure = false, this.enabled = true, this.onChanged, this.signed = false, this.autofocus = false});
  final String label;
  final TextEditingController controller;
  final bool number, obscure, enabled, signed, autofocus;
  final String? hint;
  final int lines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InfoLabel(
      label: label,
      child: TextBox(
        controller: controller,
        placeholder: hint,
        maxLines: lines,
        minLines: 1,
        obscureText: obscure,
        enabled: enabled,
        autofocus: autofocus,
        onChanged: onChanged,
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
        inputFormatters: number ? (signed ? signedInput : moneyInput) : null,
      ),
    );
  }
}

class Pick<T> extends StatelessWidget {
  const Pick({super.key, required this.label, required this.value, required this.items, required this.onChanged, this.placeholder = 'Choose'});
  final String label;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T?>? onChanged;
  final String placeholder;
  @override
  Widget build(BuildContext context) {
    return InfoLabel(
      label: label,
      child: ComboBox<T>(
        isExpanded: true,
        value: items.containsKey(value) ? value : null,
        placeholder: Text(placeholder),
        items: [for (final e in items.entries) ComboBoxItem<T>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
        onChanged: onChanged,
      ),
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.allowClear = false});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool allowClear;
  @override
  Widget build(BuildContext context) {
    return InfoLabel(
      label: label,
      child: Row(children: [
        Expanded(child: DatePicker(selected: value, onChanged: onChanged)),
        if (allowClear && value != null)
          IconButton(icon: const Icon(FluentIcons.clear, size: 12), onPressed: () => onChanged(null)),
      ]),
    );
  }
}

/// Checkbox with a label that wraps onto more lines instead of overflowing.
class CheckLine extends StatelessWidget {
  const CheckLine({super.key, required this.checked, required this.onChanged, required this.label});
  final bool checked;
  final ValueChanged<bool?>? onChanged;
  final String label;
  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Checkbox(checked: checked, onChanged: onChanged, semanticLabel: label),
      const SizedBox(width: 8),
      Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null ? null : () => onChanged!(!checked),
          child: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(label, softWrap: true, style: onChanged == null ? TextStyle(color: pal.inkMuted) : null),
          ),
        ),
      ),
    ]);
  }
}

/// Grid of form fields: 2 per row on wide dialogs.
class FormGrid extends StatelessWidget {
  const FormGrid({super.key, required this.children, this.perRow = 2});
  final List<Widget> children;
  final int perRow;
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final per = c.maxWidth < 420 ? 1 : perRow;
      final w = (c.maxWidth - (per - 1) * 12) / per;
      return Wrap(spacing: 12, runSpacing: 12, children: [for (final f in children) SizedBox(width: w, child: f)]);
    });
  }
}

/// Search box that waits for typing to pause before searching.
class SearchField extends StatefulWidget {
  const SearchField({super.key, required this.onSearch, this.hint = 'Search', this.autofocus = false});
  final ValueChanged<String> onSearch;
  final String hint;
  final bool autofocus;
  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  Timer? _t;
  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextBox(
      placeholder: widget.hint,
      autofocus: widget.autofocus,
      prefix: const Padding(padding: EdgeInsets.only(left: 8), child: Icon(FluentIcons.search, size: 14)),
      onChanged: (v) {
        _t?.cancel();
        _t = Timer(const Duration(milliseconds: 300), () => widget.onSearch(v.trim()));
      },
      onSubmitted: (v) {
        _t?.cancel();
        widget.onSearch(v.trim());
      },
    );
  }
}

class KV extends StatelessWidget {
  const KV(this.k, this.v, {super.key, this.strong = false});
  final String k, v;
  final bool strong;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: strong ? tStrong : tCaption)),
          Text(v, style: strong ? tStrong : TextStyle(color: pal.ink)),
        ]),
      );
}

/// Simple dialog shell with Save/Go back buttons and a busy state.
class FormDialog extends StatefulWidget {
  const FormDialog({super.key, required this.title, required this.child, required this.onSave, this.saveLabel = 'Save', this.width = 560});
  final String title, saveLabel;
  final Widget child;
  final double width;

  /// Return normally to close; throw to show the error and stay open.
  final Future<void> Function() onSave;

  @override
  State<FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<FormDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final started = DateTime.now();
    try {
      await widget.onSave();
      if (mounted && queuedSince(started)) toastQueued(context);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = toAppError(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      constraints: BoxConstraints(maxWidth: widget.width, maxHeight: 760),
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          widget.child,
          if (_error != null) ...[
            const SizedBox(height: 12),
            InfoBar(title: const Text('Not saved'), content: Text(_error!), severity: InfoBarSeverity.error, isLong: true),
          ],
        ]),
      ),
      actions: [
        Button(onPressed: _busy ? null : () => Navigator.pop(context, false), child: const Text('Go back')),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy ? const SizedBox(width: 16, height: 16, child: ProgressRing(strokeWidth: 2)) : Text(widget.saveLabel),
        ),
      ],
    );
  }
}

Future<bool> openForm(BuildContext context, Widget dialog) async =>
    (await showDialog<bool>(context: context, builder: (_) => dialog)) == true;

class Empty extends StatelessWidget {
  const Empty(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.all(12), child: Text(text, style: tCaption));
}

/// Parses a typed amount. Returns null when empty.
double? numOrNull(String v) => v.trim().isEmpty ? null : double.tryParse(v.trim());
double numOr0(String v) => double.tryParse(v.trim()) ?? 0;
String numText(dynamic v) {
  if (v == null) return '';
  final d = n(v);
  return d == d.roundToDouble() ? d.round().toString() : d.toString();
}
