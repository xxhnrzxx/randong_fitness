import 'package:flutter/material.dart';

import '../coach.dart';
import '../data.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/motivation.dart';
import 'exercise_detail_page.dart';
import 'gym_session_page.dart';
import 'plan_detail_page.dart';
import 'plan_editor_page.dart';
import 'plans_page.dart';

/// 首页：今天练什么
class TodayPage extends StatelessWidget {
  const TodayPage({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return '夜深了';
    if (h < 11) return '早上好';
    if (h < 13) return '中午好';
    if (h < 18) return '下午好';
    return '晚上好';
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();
    final session = store.todaySession;
    final rec = store.recovery;
    final readiness = sessionReadiness(session, rec);
    final doneToday = store.gymRecords.where((r) => sameDay(r.date, now)).firstOrNull;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          // —— 问候 ——
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(formatDateCn(now), style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                      const SizedBox(height: 2),
                      Text(
                        '${_greeting()}，${store.nickname}',
                        style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                StreakBadge(days: store.streak),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: LevelCard(xp: store.totalXp, compact: true, onTap: () => onNavigate(3)),
          ),

          // —— 未完成训练恢复（App 被杀 / 被划掉后，存档还在就能接着练）——
          if (store.sessionDraft != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _ResumeCard(
                draft: store.sessionDraft!,
                onResume: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => GymSessionPage(session: store.sessionDraft!.session, draft: store.sessionDraft),
                  ),
                ),
                onDiscard: () => _discardDraft(context, store),
              ),
            ),

          // —— 教练说 ——
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _CoachBubble(text: _coachMessage(store, session, readiness, doneToday)),
          ),

          // —— 今日训练 ——
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _SessionCard(
              session: session,
              programName: store.program.name,
              readiness: readiness,
              doneToday: doneToday,
              onStart: () =>
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => GymSessionPage(session: session))),
            ),
          ),

          SectionHeader(
            doneToday != null ? '下次训练的动作' : '今天的动作',
            action: '换训练日',
            onAction: () => _pickSession(context, store),
          ),
          for (final slot in session.slots) _SlotTile(slot: slot, suggestion: store.suggestionFor(slot)),
          if (session.cardio != null)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
                child: Icon(Icons.directions_walk, color: cs.primary),
              ),
              title: const Text('有氧收尾', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(session.cardio!),
            ),

          // —— 本周 ——
          const SectionHeader('本周进度'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: WeekGoalCard(store: store),
          ),

          // —— 肌肉恢复 ——
          const SectionHeader('肌肉恢复状态'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: MuscleRecoveryCard(recovery: rec),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              '练过的肌肉需要 36~72 小时恢复。教练会根据恢复情况提醒你该练哪里。',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),

          // —— 休息日 ——
          const SectionHeader('不去健身房也能打卡'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _MiniAction(
                    icon: Icons.self_improvement,
                    color: const Color(0xFF26A69A),
                    title: '恢复拉伸',
                    sub: '10 分钟 · 放松酸痛',
                    onTap: () =>
                        Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => PlanDetailPage(plan: kPlanById['bedtime_relax']!))),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniAction(
                    icon: Icons.home_outlined,
                    color: const Color(0xFF3D8BFD),
                    title: '居家训练',
                    sub: '${kPlans.length} 套 · 无需器械',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlansPage())),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _discardDraft(BuildContext context, AppStore store) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('放弃这场训练？'),
        content: const Text('已记录的组不会保存。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('再想想')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('放弃'),
          ),
        ],
      ),
    );
    if (ok == true) store.clearSessionDraft();
  }

  String _coachMessage(AppStore store, WorkoutSession session, double readiness, WorkoutRecord? doneToday) {
    if (doneToday != null) {
      final pr = doneToday.prs.isEmpty ? '' : '，还刷新了 ${doneToday.prs.length} 项个人纪录';
      return '今天练完了 ${doneToday.doneSets} 组$pr！吃好睡好，肌肉是在休息的时候长出来的。';
    }
    if (store.gymRecords.isEmpty) {
      return '第一次去健身房？别紧张。按下面的顺序一个个来，每个动作点开都有动画演示，重量我已经帮你估好了。';
    }
    if (readiness < 0.5) {
      final rec = store.recovery;
      final tired = session.muscles.where((m) => rec[m]! < 0.5).map((m) => m.label).take(2).join('、');
      final sessions = store.program.sessions;
      var best = 0;
      for (var i = 1; i < sessions.length; i++) {
        if (sessionReadiness(sessions[i], rec) > sessionReadiness(sessions[best], rec)) best = i;
      }
      if (sessions[best] != session && sessionReadiness(sessions[best], rec) >= 0.8) {
        return '$tired还没恢复好，今天建议换成「${sessions[best].name}」，点下面的"换训练日"就能切换。';
      }
      return '$tired还在恢复，今天可以休息，或者做 10 分钟拉伸，连续打卡不中断。';
    }
    final gap = store.daysSinceLast ?? 0;
    if (gap >= 4) return '已经 $gap 天没练了，回来就好！今天不求重量，把每个动作做标准。';
    if (store.streak >= 2 && !store.trainedToday) return '已经连续 ${store.streak} 天了，今天别断！哪怕只做 10 分钟拉伸也算打卡。';
    final left = store.weeklyGoal - store.activeDaysThisWeek;
    if (left > 0) return '本周还差 $left 天达成目标。今天练「${session.name}」，大约 ${session.estimatedMinutes} 分钟。';
    return '本周目标已经达成！状态好就多练一次，累了就好好休息。';
  }

  void _pickSession(BuildContext context, AppStore store) {
    final rec = store.recovery;
    final nav = Navigator.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final tt = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        final sessions = store.program.sessions;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                  child: Text('今天练哪个？', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text('百分比是这些肌肉的恢复程度，越高越适合今天练', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
                for (final (i, s) in sessions.indexed)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${s.focus} · ${s.slots.length} 个动作'),
                    leading: Icon(
                      i == store.nextSession % sessions.length ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: cs.primary,
                    ),
                    trailing: Text(
                      '${(sessionReadiness(s, rec) * 100).round()}%',
                      style: TextStyle(fontWeight: FontWeight.w800, color: recoveryColor(sessionReadiness(s, rec))),
                    ),
                    onTap: () {
                      store.chooseNextSession(i);
                      Navigator.pop(context);
                    },
                  ),
                const Divider(indent: 24, endIndent: 24),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(Icons.edit_note, color: cs.primary),
                  title: const Text('编辑计划'),
                  subtitle: const Text('照着网上的计划增删动作、改组数次数'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(context);
                    nav.push(
                      MaterialPageRoute(
                        builder: (_) => PlanEditorPage(initialIndex: store.nextSession % sessions.length),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CoachBubble extends StatelessWidget {
  const _CoachBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: cs.primary,
          child: Icon(Icons.sports, size: 20, color: cs.onPrimary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.6),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
                topLeft: Radius.circular(4),
              ),
            ),
            child: Text(text, style: tt.bodyMedium?.copyWith(color: cs.onPrimaryContainer, height: 1.4)),
          ),
        ),
      ],
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.programName,
    required this.readiness,
    required this.doneToday,
    required this.onStart,
  });

  final WorkoutSession session;
  final String programName;
  final double readiness;
  final WorkoutRecord? doneToday;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final totalSets = session.slots.fold<int>(0, (s, e) => s + e.sets);
    final done = doneToday != null;
    const white = Colors.white;
    final dim = white.withValues(alpha: 0.88);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: done ? const [Color(0xFF2EB872), Color(0xFF1E9E8F)] : const [Color(0xFFFF7A45), Color(0xFFFF4D6D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(done ? Icons.check_circle : Icons.today, color: white, size: 18),
              const SizedBox(width: 6),
              Text(
                done ? '今日已完成 · 下次训练' : '今日训练 · $programName',
                style: tt.labelLarge?.copyWith(color: dim, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            session.name,
            style: tt.headlineMedium?.copyWith(color: white, fontWeight: FontWeight.w900),
          ),
          Text(session.focus, style: tt.bodyLarge?.copyWith(color: dim)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pill('${session.slots.length} 个动作'),
              _pill('$totalSets 组'),
              _pill('约 ${session.estimatedMinutes} 分钟'),
              _pill('恢复 ${(readiness * 100).round()}%', dot: recoveryColor(readiness)),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: white,
                foregroundColor: done ? const Color(0xFF1E9E8F) : const Color(0xFFF0491F),
              ),
              onPressed: onStart,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(done ? '提前开始' : '开始训练'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, {Color? dot}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot != null) ...[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: dot,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.2),
            ),
          ),
          const SizedBox(width: 5),
        ],
        Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _SlotTile extends StatelessWidget {
  const _SlotTile({required this.slot, required this.suggestion});

  final PlanSlot slot;
  final Suggestion suggestion;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ex = slot.exercise;
    final trendIcon = switch (suggestion.trend) {
      Trend.up => (Icons.arrow_upward, const Color(0xFF2EB872)),
      Trend.down => (Icons.arrow_downward, const Color(0xFFF5A623)),
      _ => (null, cs.primary),
    };
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      leading: ExerciseThumb(exercise: ex),
      title: Text(ex.name, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      subtitle: Text(
        '${slot.sets} 组 × ${slot.repsLabel} ${ex.unit} · ${ex.primary.map((m) => m.label).join('、')}',
        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trendIcon.$1 != null) Icon(trendIcon.$1, size: 14, color: trendIcon.$2),
          Text(
            ex.isBodyweight ? (ex.timed ? '${suggestion.reps}秒' : '${suggestion.reps}次') : '${fmtKg(suggestion.kg)}kg',
            style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: trendIcon.$2),
          ),
          const SizedBox(width: 2),
          Icon(Icons.chevron_right, color: cs.outline, size: 20),
        ],
      ),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExerciseDetailPage(exercise: ex))),
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.icon,
    required this.color,
    required this.title,
    required this.sub,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title, sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 8),
              Text(title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              Text(sub, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 未完成训练的恢复卡：显示在今日页顶部
class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.draft, required this.onResume, required this.onDiscard});

  final SessionDraft draft;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final elapsed = DateTime.now().difference(draft.start).inSeconds;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
      decoration: BoxDecoration(
        color: cs.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cs.secondary.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history, size: 20, color: cs.onSecondaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '有一场未完成的训练',
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.onSecondaryContainer),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${draft.session.name} · 已完成 ${draft.doneSets} 组 · 已练 ${formatMinutes(elapsed)}',
            style: tt.bodyMedium?.copyWith(color: cs.onSecondaryContainer),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: onDiscard, child: const Text('放弃')),
              const SizedBox(width: 8),
              FilledButton(onPressed: onResume, child: const Text('继续训练')),
            ],
          ),
        ],
      ),
    );
  }
}
