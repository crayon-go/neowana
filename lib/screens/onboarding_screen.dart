import 'package:flutter/material.dart';

import '../core/lang.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../data/profile.dart';
import '../widgets/birth_input.dart';
import '../widgets/mascot.dart';
import '../widgets/onboarding_sky.dart';
import '../widgets/saju_preview.dart';
import '../widgets/ui.dart';

/// 온보딩.
///
/// 여기서 이탈하면 그 사용자는 영원히 잃는다. 그래서 원칙은 하나다:
/// **최소한만 묻는다.** 필수는 생년월일과 이름(닉네임)이고, 태어난 시간은 선택이다.
/// 회원가입도 로그인도 없다.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.initial,
    this.onSave,
  });

  final VoidCallback onDone;

  /// Completes local/account persistence before onDone. Throw to retain the draft.
  final Future<void> Function(Profile)? onSave;

  /// 설정에서 프로필을 수정할 때 기존 값
  final Profile? initial;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? '',
  );

  late final _birthInput = BirthInputController(initial: widget.initial)
    ..addListener(_changed);
  late Gender _gender = widget.initial?.gender ?? Gender.unspecified;
  bool _saving = false;
  String? _saveError;

  bool get _isEditing => widget.initial != null;

  void _changed() => setState(() => _saveError = null);

  @override
  void dispose() {
    _name.dispose();
    _birthInput.dispose();
    super.dispose();
  }

  /// 사주가 달라지는 값(날짜·달력·시간)을 바꿨는지. 이름·성별만 고쳤으면 확인을 건너뛴다.
  bool _chartChanged(Profile p) {
    final old = widget.initial;
    return old == null ||
        old.birth.dateKey != p.birth.dateKey ||
        old.lunar != p.lunar ||
        old.leapMonth != p.leapMonth ||
        old.birthCountry != p.birthCountry ||
        old.birthHour != p.birthHour ||
        old.birthMinute != p.birthMinute;
  }

  Future<void> _save() async {
    if (_saving) return;
    final profile = _birthInput.profile(
      name: _name.text.trim(),
      gender: _gender,
    );
    if (profile == null || !profile.isValid || profile.name.isEmpty) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      if (_chartChanged(profile)) {
        final ok = await showBirthConfirmSheet(
          context,
          profile: profile,
          editing: _isEditing,
        );
        if (ok != true || !mounted) return;
      }
      if (widget.onSave != null) {
        await widget.onSave!(profile);
      } else {
        await Prefs.instance.saveProfile(profile);
      }
      if (mounted) widget.onDone();
    } catch (_) {
      if (mounted) {
        setState(
          () => _saveError = tr('저장에 실패했어요. 입력한 내용은 유지됩니다. 다시 시도해 주세요.'),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final profile = _birthInput.profile(
      name: _name.text.trim(),
      gender: _gender,
    );
    final named = _name.text.trim().isNotEmpty;

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: _isEditing ? AppBar(title: Text(tr('내 정보 수정'))) : null,
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: _saving,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Sp.page, Sp.xxl, Sp.page, 40),
              children: [
                if (!_isEditing) ...[
                  const SizedBox(height: Sp.xxl),
                  // 달이 떠오르고 다섯 기운의 캐릭터가 차례로 인사한다.
                  const OnboardingSky(),
                  const SizedBox(height: Sp.xl),
                  Text(tr('나의 오늘,\n우리의 궁합은?'), style: t.displaySmall),
                  const SizedBox(height: Sp.md),
                  Text(
                    tr(
                      '생년월일로 오늘의 운세와 나의 사주를 살펴보세요.\n친구와는 궁합을 보고, 하루는 한 줄로 남겨요.',
                    ),
                    style: t.bodyMedium,
                  ),
                  const SizedBox(height: Sp.xxl),
                  MascotSays(
                    pose: MascotPose.chorongPoint,
                    text: tr('태어난 시간은 몰라도 괜찮아요. 이름 대신 닉네임을 써도 돼요.'),
                  ),
                  const SizedBox(height: Sp.xxl),
                ],
                BirthInputFields(controller: _birthInput),
                const SizedBox(height: Sp.xl),
                SajuLivePreview(profile: profile),
                const SizedBox(height: Sp.section),
                FieldLabel(tr('이름 또는 닉네임'), required: true),
                TextField(
                  controller: _name,
                  onChanged: (_) => _changed(),
                  maxLength: 12,
                  textInputAction: TextInputAction.done,
                  style: t.titleSmall,
                  decoration: InputDecoration(
                    hintText: tr('예: 하늘, 김하늘'),
                    counterText: '',
                  ),
                ),
                if (!named)
                  Padding(
                    padding: const EdgeInsets.only(top: Sp.sm),
                    child: Footnote(tr('운세와 인연에서 부를 이름이에요. 적어야 저장할 수 있어요.')),
                  ),
                const SizedBox(height: Sp.xxl),
                FieldLabel(tr('성별')),
                Row(
                  children: [
                    for (final g in Gender.values) ...[
                      SegmentChip(
                        label: g.label,
                        selected: _gender == g,
                        idleColor: AppTheme.inkSoft,
                        onTap: () => setState(() => _gender = g),
                      ),
                      if (g != Gender.values.last) const SizedBox(width: Sp.sm),
                    ],
                  ],
                ),
                const SizedBox(height: 40),
                if (_saveError != null || profile?.validationError != null)
                  Text(
                    _saveError ?? profile!.validationError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: !_saving && named && profile?.isValid == true
                      ? _save
                      : null,
                  child: Text(
                    _saving
                        ? tr('저장 중')
                        : _isEditing
                        ? tr('저장하기')
                        : tr('내 운세 보기'),
                  ),
                ),
                const SizedBox(height: Sp.lg),
                Footnote(
                  Prefs.instance.activeUid == null
                      ? tr('로그인 없이 시작할 수 있어요. 입력한 정보는 이 기기에 저장해요.')
                      : tr('입력한 정보는 내 계정에 저장하고, 이 기기에서도 사용할 수 있어요.'),
                  center: true,
                ),
                const SizedBox(height: Sp.sm),
                Footnote(
                  tr('본 서비스는 엔터테인먼트 목적으로 제공되며, 결과는 어떠한 사실도 보장하지 않습니다.'),
                  center: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
