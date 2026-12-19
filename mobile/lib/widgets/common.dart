import 'dart:math';

import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme.dart';

// ---------------------------------------------------------------- format --
String timeAgo(DateTime t) {
  final s = DateTime.now().difference(t).inSeconds;
  if (s < 45) return 'now';
  if (s < 3600) return '${(s / 60).round()}m';
  if (s < 86400) return '${(s / 3600).round()}h';
  if (s < 604800) return '${(s / 86400).round()}d';
  return fmtDate(t, short: true);
}

/// "5m ago", "just now", or "on Nov 27" for older dates.
String agoText(DateTime t) {
  final a = timeAgo(t);
  if (a == 'now') return 'just now';
  return a.contains(' ') ? 'on $a' : '$a ago';
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String fmtDate(DateTime d, {bool short = false}) => short ? '${_months[d.month - 1]} ${d.day}' : '${_months[d.month - 1]} ${d.day}, ${d.year}';
String fmtDob(DateTime d) => '${d.day} ${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][d.month - 1]} ${d.year}';
String fmtMin(int m) {
  final h = m ~/ 60, mm = m % 60;
  return '${(h + 11) % 12 + 1}:${mm.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
}

String fmtClock(DateTime d) => fmtMin(d.hour * 60 + d.minute);
String money(num n) => '\$${n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')}';
String dueText(DateTime due) {
  final now = DateTime.now();
  final d = DateTime(due.year, due.month, due.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (d < 0) return 'Overdue by ${-d}d';
  if (d == 0) return 'Due today';
  if (d == 1) return 'Due tomorrow';
  return 'Due in $d days';
}

int get nowMin => DateTime.now().hour * 60 + DateTime.now().minute;
bool get isWeekend => DateTime.now().weekday > 5;
int get schoolDay => isWeekend ? 1 : DateTime.now().weekday;

String greeting() {
  final h = DateTime.now().hour;
  return h < 12 ? 'Good Morning,' : (h < 17 ? 'Good Afternoon,' : 'Good Evening,');
}

Future<T?> push<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

// --------------------------------------------------------------- widgets --
class Av extends StatelessWidget {
  const Av(this.name, {super.key, this.size = 40, this.online = false, this.square = false});
  final String name;
  final double size;
  final bool online, square;

  static const _hues = [217.0, 262.0, 152.0, 24.0, 340.0, 190.0, 45.0, 290.0];

  @override
  Widget build(BuildContext context) {
    var h = 0;
    for (final c in name.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final hue = _hues[h % _hues.length];
    final ini = name.replaceAll(RegExp(r'^(Mr\.|Ms\.|Mrs\.|Dr\.)\s*'), '').split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0]).join().toUpperCase();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: square ? BoxShape.rectangle : BoxShape.circle,
            borderRadius: square ? BorderRadius.circular(size * .28) : null,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
              HSLColor.fromAHSL(1, hue, .7, .55).toColor(),
              HSLColor.fromAHSL(1, (hue + 30) % 360, .65, .40).toColor(),
            ]),
          ),
          child: Text(ini, style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w700, color: Colors.white)),
        ),
        if (online)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(width: size * .28, height: size * .28, decoration: BoxDecoration(color: C.green, shape: BoxShape.circle, border: Border.all(color: C.surface, width: 2))),
          ),
      ]),
    );
  }
}

class IconBox extends StatelessWidget {
  const IconBox(this.icon, this.color, {super.key, this.size = 38, this.radius = 11});
  final IconData icon;
  final Color color;
  final double size, radius;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: C.soft(color), borderRadius: BorderRadius.circular(radius)),
        child: Icon(icon, color: color, size: size * .52),
      );
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(14), this.color, this.borderColor, this.gradient, this.margin});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final Color? color, borderColor;
  final Gradient? gradient;
  @override
  Widget build(BuildContext context) => Padding(
        padding: margin ?? EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              color: gradient == null ? (color ?? C.surface) : null,
              gradient: gradient,
              borderRadius: BorderRadius.circular(14),
              border: gradient == null ? Border.all(color: borderColor ?? C.border) : null,
            ),
            child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: Padding(padding: padding, child: child)),
          ),
        ),
      );
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.icon, required this.color, required this.label, required this.value, this.trend, this.trendUp = true, this.onTap});
  final IconData icon;
  final Color color;
  final String label, value;
  final String? trend;
  final bool trendUp;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            IconBox(icon, color, size: 34, radius: 10),
            const Spacer(),
            if (trend != null) Pill(trend!, trendUp ? C.green : C.red),
          ]),
          const SizedBox(height: 14),
          Text(label, style: const TextStyle(fontSize: 12, color: C.muted)),
          const SizedBox(height: 2),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a), child: c)),
            child: Text(value, key: ValueKey(value), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, this.color, {super.key});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: C.soft(color), borderRadius: BorderRadius.circular(20)),
        child: Text(text.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: .4, color: color)),
      );
}

Widget statusPill(String s) => switch (s) {
      'active' => const Pill('Active', C.green),
      'suspended' => const Pill('Suspended', C.red),
      'leave' => const Pill('On leave', C.amber),
      _ => Pill(s, C.muted),
    };
Widget feePill(FeeStatus s) => switch (s) {
      FeeStatus.paid => const Pill('Paid', C.green),
      FeeStatus.due => const Pill('Due', C.amber),
      FeeStatus.overdue => const Pill('Overdue', C.red),
    };
Color attColor(Att a) => switch (a) { Att.present => C.green, Att.absent => C.red, Att.late => C.amber };

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction, this.top = 22});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 10),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          if (action != null)
            GestureDetector(onTap: onAction, child: Text(action!, style: const TextStyle(color: C.primary2, fontWeight: FontWeight.w600, fontSize: 13))),
        ]),
      );
}

class Tile extends StatelessWidget {
  const Tile({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.highlight = false, this.subtitleColor, this.titleWidget});
  final Widget? leading, trailing, titleWidget;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final bool highlight;
  final Color? subtitleColor;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        color: highlight ? Color.alphaBlend(C.primary.withValues(alpha: .07), C.surface) : null,
        borderColor: highlight ? C.primary.withValues(alpha: .45) : null,
        margin: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              titleWidget ?? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: subtitleColor ?? C.muted)),
              ],
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      );
}

class ActivityTile extends StatelessWidget {
  const ActivityTile(this.a, {super.key});
  final Activity a;
  @override
  Widget build(BuildContext context) => Tile(
        leading: IconBox(a.icon, a.color),
        title: a.title,
        subtitle: a.sub,
        trailing: Text(timeAgo(a.at), style: const TextStyle(fontSize: 11, color: C.dim)),
      );
}

class CircleBtn extends StatelessWidget {
  const CircleBtn(this.icon, {super.key, this.onTap, this.badge = 0, this.color, this.bg});
  final IconData icon;
  final VoidCallback? onTap;
  final int badge;
  final Color? color, bg;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Material(
          color: bg ?? C.surface,
          shape: CircleBorder(side: BorderSide(color: bg == null ? C.border : Colors.transparent)),
          child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 20, color: color ?? C.text))),
        ),
        if (badge > 0)
          Positioned(
            right: -3,
            top: -3,
            child: Container(
              constraints: const BoxConstraints(minWidth: 18),
              height: 18,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.red, borderRadius: BorderRadius.circular(9)),
              child: Text(badge > 9 ? '9+' : '$badge', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ),
      ]);
}

/// Page header used by every screen. Shows a back button when the route can pop.
class Header extends StatelessWidget implements PreferredSizeWidget {
  const Header(this.title, {super.key, this.actions = const [], this.subtitle, this.center = false, this.leading});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool center;
  final Widget? leading;
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return SafeArea(
      bottom: false,
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          if (leading != null) leading! else if (canPop) CircleBtn(Icons.arrow_back_ios_new_rounded, onTap: () => Navigator.of(context).maybePop()),
          if (leading != null || canPop) const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                if (subtitle != null) Text(subtitle!, style: const TextStyle(fontSize: 12, color: C.muted)),
              ],
            ),
          ),
          ...actions.expand((a) => [const SizedBox(width: 8), a]),
          if (center && canPop && actions.isEmpty) const SizedBox(width: 40),
        ]),
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.label, {super.key, this.onPressed, this.icon, this.color = C.primary, this.textColor = Colors.white, this.outlined = false, this.loading = false, this.height = 52});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color, textColor;
  final bool outlined, loading;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        width: double.infinity,
        child: FilledButton(
          onPressed: loading ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: outlined ? C.surface : color,
            foregroundColor: outlined ? C.text : textColor,
            disabledBackgroundColor: color.withValues(alpha: .5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: outlined ? const BorderSide(color: C.border) : BorderSide.none),
            textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          child: loading
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                  Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
        ),
      );
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .6, color: C.muted)),
      );
}

class AppField extends StatelessWidget {
  const AppField({super.key, this.label, this.controller, this.hint, this.icon, this.suffix, this.obscure = false, this.keyboard, this.validator, this.maxLines = 1, this.onChanged, this.readOnly = false, this.onTap});
  final String? label, hint;
  final TextEditingController? controller;
  final IconData? icon;
  final Widget? suffix;
  final bool obscure, readOnly;
  final TextInputType? keyboard;
  final String? Function(String?)? validator;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (label != null) FieldLabel(label!),
          TextFormField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboard,
            validator: validator,
            maxLines: maxLines,
            onChanged: onChanged,
            readOnly: readOnly,
            onTap: onTap,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(hintText: hint, prefixIcon: icon == null ? null : Icon(icon, size: 20), suffixIcon: suffix, suffixIconConstraints: readOnly ? const BoxConstraints(minWidth: 38, minHeight: 48) : null),
          ),
        ]),
      );
}

class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({super.key, this.label, required this.value, required this.items, required this.onChanged, this.icon});
  final String? label;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (label != null) FieldLabel(label!),
          DropdownButtonFormField<T>(
            initialValue: value,
            isExpanded: true,
            dropdownColor: C.surface2,
            borderRadius: BorderRadius.circular(12),
            icon: const Icon(Icons.expand_more_rounded, color: C.muted),
            decoration: InputDecoration(prefixIcon: icon == null ? null : Icon(icon, size: 20)),
            items: [for (final i in items) DropdownMenuItem(value: i.$1, child: Text(i.$2, style: const TextStyle(fontSize: 14)))],
            onChanged: (v) => v == null ? null : onChanged(v),
          ),
        ]),
      );
}

class ChipsBar extends StatelessWidget {
  const ChipsBar({super.key, required this.options, required this.selected, required this.onSelect});
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: options.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final on = options[i] == selected;
            return GestureDetector(
              onTap: () => onSelect(options[i]),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: on ? C.primary : C.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: on ? C.primary : C.border)),
                child: Text(options[i], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: on ? Colors.white : C.muted)),
              ),
            );
          },
        ),
      );
}

class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.index, required this.onChanged});
  final List<String> options;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
        child: Row(children: [
          for (var i = 0; i < options.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == index ? C.primary : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                  child: Text(options[i], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: i == index ? Colors.white : C.muted)),
                ),
              ),
            ),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        child: Column(children: [Icon(icon, size: 44, color: C.dim), const SizedBox(height: 8), Text(text, textAlign: TextAlign.center, style: const TextStyle(color: C.muted))]),
      );
}

class Bar extends StatelessWidget {
  const Bar(this.value, {super.key, this.color = C.primary, this.height = 8});
  final double value; // 0..1
  final Color color;
  final double height;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: Container(
          height: height,
          color: C.surface2,
          alignment: Alignment.centerLeft,
          child: AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 500),
            widthFactor: value.clamp(0, 1).toDouble(),
            child: Container(decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height / 2))),
          ),
        ),
      );
}

class Ring extends StatelessWidget {
  const Ring(this.value, {super.key, this.color = C.primary, this.size = 64, this.label});
  final double value; // 0..1
  final Color color;
  final double size;
  final String? label;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, v, _) => Stack(alignment: Alignment.center, children: [
            SizedBox(width: size, height: size, child: CircularProgressIndicator(value: v, strokeWidth: 6, backgroundColor: C.surface2, color: color, strokeCap: StrokeCap.round)),
            Text(label ?? '${(v * 100).round()}%', style: TextStyle(fontSize: size * .2, fontWeight: FontWeight.w800)),
          ]),
        ),
      );
}

class MiniBarChart extends StatelessWidget {
  const MiniBarChart({super.key, required this.values, required this.labels, this.color = C.primary, this.height = 120, this.maxValue = 100});
  final List<num> values;
  final List<String> labels;
  final Color color;
  final double height;
  final num maxValue;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                Text('${values[i]}', style: const TextStyle(fontSize: 10, color: C.muted)),
                const SizedBox(height: 4),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: max(0.02, values[i] / maxValue)),
                  duration: const Duration(milliseconds: 600),
                  builder: (_, v, _) => Container(
                    width: 22,
                    height: (height - 40) * v,
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(3)),
                      gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color, color.withValues(alpha: .55)]),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(labels[i], style: const TextStyle(fontSize: 10, color: C.dim)),
              ]),
            ),
        ]),
      );
}

class KV extends StatelessWidget {
  const KV({super.key, required this.icon, required this.color, required this.label, required this.value, this.trailing});
  final IconData icon;
  final Color color;
  final String label, value;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          IconBox(icon, color, size: 34, radius: 10),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 11, color: C.muted)),
              const SizedBox(height: 2),
              Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            ]),
          ),
          ?trailing,
        ]),
      );
}

class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.color = C.green});
  final Color color;
  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: widget.color.withValues(alpha: (1 - _c.value) * .6), blurRadius: 0, spreadRadius: _c.value * 6)],
          ),
        ),
      );
}

/// Bottom sheet helper with app styling.
Future<T?> showAppSheet<T>(BuildContext context, Widget Function(BuildContext) builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 18 + MediaQuery.of(c).viewInsets.bottom),
        child: SingleChildScrollView(child: builder(c)), // stays reachable above the keyboard on small phones
      ),
    );

Future<bool> confirmSheet(BuildContext context, String title, String body, String ok, {bool danger = false}) async {
  final r = await showAppSheet<bool>(
    context,
    (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Text(body, style: const TextStyle(color: C.muted)),
      const SizedBox(height: 18),
      Row(children: [
        Expanded(child: PrimaryButton('Cancel', outlined: true, onPressed: () => Navigator.pop(c, false))),
        const SizedBox(width: 10),
        Expanded(child: PrimaryButton(ok, color: danger ? C.red : C.primary, onPressed: () => Navigator.pop(c, true))),
      ]),
    ]),
  );
  return r ?? false;
}

void snack(BuildContext context, String msg, {IconData icon = Icons.check_circle_rounded, Color color = C.green}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      content: Row(children: [Icon(icon, color: color, size: 20), const SizedBox(width: 10), Expanded(child: Text(msg))]),
    ));
}
