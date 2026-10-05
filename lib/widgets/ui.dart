import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/theme.dart';

/// 화면을 조립하는 공용 부품.
///
/// 화면마다 `Container + BoxDecoration`을 새로 쓰면 패딩 16/18/20/22, 모서리
/// 14/16/18/20이 뒤섞인다. 카드는 [AppCard], 섹션 제목은 [SectionHeader],
/// 눌리는 줄은 [EntryTile], 고르는 칩은 [SegmentChip] — 이 넷으로 대부분의
/// 화면이 만들어지고, 그래서 모든 화면이 같은 리듬으로 보인다.

/// 카드. 기본은 어두운 면(`inkSoft`), [accent]면 금색 테두리,
/// [gradient]면 강조 그라데이션. [onTap]이 있으면 눌리는 카드가 된다.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Sp.xl),
    this.accent = false,
    this.gradient = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool accent;
  final bool gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Rad.card);
    final box = Container(
      width: double.infinity,
      constraints: onTap == null ? null : const BoxConstraints(minHeight: 48),
      padding: padding,
      decoration: BoxDecoration(
        color: gradient ? null : AppTheme.inkSoft,
        gradient: gradient ? AppTheme.accentGradient : null,
        borderRadius: radius,
        border: accent ? Border.all(color: AppTheme.accentBorder) : null,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Semantics(
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(onTap: onTap, borderRadius: radius, child: box),
        ));
  }
}

/// 섹션 제목. 아래 내용과의 간격(12)까지 포함한다.
/// 섹션과 섹션 사이는 호출하는 쪽이 `Sp.section`(32)으로 띄운다.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleMedium),
                if (subtitle != null) ...[
                  const SizedBox(height: Sp.xs),
                  Text(subtitle!, style: t.bodySmall),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 카드 안의 작은 제목("오늘의 조언", "점수의 근거"). 금색 13pt.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = AppTheme.gold});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
    );
  }
}

/// 각주. 계산 기준·면책·저장 위치 같은 작은 글.
class Footnote extends StatelessWidget {
  const Footnote(this.text, {super.key, this.center = false});

  final String text;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: center ? TextAlign.center : TextAlign.start,
      style: Theme.of(context).textTheme.labelSmall,
    );
  }
}

/// 눌리는 목록 줄. 홈의 '더 보기', 순위 목록, 최근 상대, 오늘의 관계가 다 이걸 쓴다.
///
/// 높이는 한 줄이면 64, 두 줄이면 72 안팎으로 손가락에 넉넉하다.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.highlight = false,
    this.accent = false,
    this.subtitleMaxLines = 2,
  });

  final String title;
  final String? subtitle;

  /// 왼쪽 아이콘·이모지·아바타. 폭 40에 맞춘다.
  final Widget? leading;

  /// 오른쪽. 없으면 화살표.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// 지금 할 수 있는 일이면 부제를 금색으로.
  final bool highlight;

  /// 금색 테두리('내 것' 표시).
  final bool accent;
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AppCard(
      onTap: onTap,
      accent: accent,
      padding: const EdgeInsets.symmetric(horizontal: Sp.xl, vertical: Sp.lg),
      child: Row(
        children: [
          if (leading != null) ...[
            SizedBox(width: 40, child: Center(child: leading)),
            const SizedBox(width: Sp.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleSmall),
                if (subtitle != null) ...[
                  const SizedBox(height: Sp.xs),
                  Text(
                    subtitle!,
                    maxLines: subtitleMaxLines,
                    overflow: TextOverflow.ellipsis,
                    style: t.bodySmall?.copyWith(
                      color: highlight ? AppTheme.gold : AppTheme.textDim,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: Sp.md),
          trailing ??
              const Icon(Icons.chevron_right_rounded,
                  color: AppTheme.textDim, size: 22),
        ],
      ),
    );
  }
}

/// 이모지 하나를 [EntryTile.leading]에 넣을 때. 원 배경으로 무게를 준다.
class EmojiBadge extends StatelessWidget {
  const EmojiBadge(this.emoji, {super.key});

  final String emoji;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppTheme.inkLift,
        shape: BoxShape.circle,
      ),
      child: Text(emoji, style: const TextStyle(fontSize: 20)),
    );
  }
}

/// 여럿 중 하나를 고르는 칩(양력/음력, 성별, 적중 여부). 가로로 늘어난다.
class SegmentChip extends StatelessWidget {
  const SegmentChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.idleColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// 카드 위에 놓이면 `inkLift`, 배경 위에 바로 놓이면 `inkSoft`.
  final Color? idleColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final colors = theme.colorScheme;
    return Expanded(
      child: Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(Rad.inner),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                constraints: const BoxConstraints(minHeight: 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: light
                      ? (selected ? colors.primary : colors.surfaceContainer)
                      : (selected
                          ? AppTheme.gold
                          : idleColor ?? AppTheme.inkLift),
                  borderRadius: BorderRadius.circular(Rad.inner),
                ),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: light
                            ? (selected
                                ? colors.onPrimary
                                : colors.onSurfaceVariant)
                            : (selected ? AppTheme.ink : AppTheme.textDim),
                      ),
                ),
              ),
            ),
          )),
    );
  }
}

/// 작은 알약 태그("삼합", "오행 보완 2", "내 것").
class Pill extends StatelessWidget {
  const Pill(this.text,
      {super.key, this.color = AppTheme.gold, this.filled = false});

  final String text;
  final Color color;

  /// true면 배경이 진하고 글자가 어둡다(1~3위 같은 자랑거리).
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: 6),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(Rad.pill),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: filled ? AppTheme.ink : color,
            ),
      ),
    );
  }
}

/// 눌러서 펼쳐 보는 줄("항목별로 보기"). 처음엔 접혀 있다.
/// 카드를 그리지 않으므로 [AppCard] 안에 넣어 쓴다.
class Disclosure extends StatefulWidget {
  const Disclosure({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  static const duration = Duration(milliseconds: 220);

  @override
  State<Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<Disclosure> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            borderRadius: BorderRadius.circular(Rad.inner),
            onTap: () => setState(() => _open = !_open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  Expanded(
                    child: Text(widget.label,
                        style: t.titleSmall?.copyWith(color: AppTheme.gold)),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: Disclosure.duration,
                    child: const Icon(Icons.expand_more_rounded,
                        color: AppTheme.gold),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: Disclosure.duration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.only(top: Sp.sm),
                  child: widget.child,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

/// 입력 폼의 항목 이름. 필수면 금색 별, 선택이면 '선택'.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false});

  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Sp.xs,
        children: [
          Text(text, style: t.titleSmall),
          if (required)
            Text('*',
                style: t.titleSmall
                    ?.copyWith(color: Theme.of(context).colorScheme.primary))
          else
            Text(tr('선택'), style: t.labelMedium),
        ],
      ),
    );
  }
}

/// 눌러서 고르는 입력칸(생년월일, 태어난 시간). TextField와 같은 높이·모양.
class TappableField extends StatelessWidget {
  const TappableField({
    super.key,
    required this.text,
    required this.onTap,
    this.icon = Icons.expand_more_rounded,
    this.placeholder = false,
    this.fill,
  });

  final String text;
  final VoidCallback onTap;
  final IconData icon;

  /// 아직 고르지 않은 상태(회색 글자).
  final bool placeholder;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final light = Theme.of(context).brightness == Brightness.light;
    return Semantics(
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(Rad.inner),
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding:
                  const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 14),
              decoration: BoxDecoration(
                color:
                    light ? colors.surfaceContainer : fill ?? AppTheme.inkSoft,
                borderRadius: BorderRadius.circular(Rad.inner),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      style: placeholder
                          ? t.bodyLarge?.copyWith(
                              color: light
                                  ? colors.onSurfaceVariant
                                  : AppTheme.textDim)
                          : t.titleSmall,
                    ),
                  ),
                  Icon(icon,
                      size: 20,
                      color:
                          light ? colors.onSurfaceVariant : AppTheme.textDim),
                ],
              ),
            ),
          ),
        ));
  }
}

/// 바텀시트 안쪽 공용 여백. 위는 드래그 핸들이 있으니 작게.
const sheetInsets = EdgeInsets.fromLTRB(Sp.xxl, Sp.sm, Sp.xxl, Sp.xxl);

/// 버튼 안에서 로딩을 보여줄 때 아이콘 자리에 넣는 작은 스피너.
class ButtonSpinner extends StatelessWidget {
  const ButtonSpinner({super.key, this.color = AppTheme.ink});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: CircularProgressIndicator(strokeWidth: 2, color: color),
    );
  }
}
