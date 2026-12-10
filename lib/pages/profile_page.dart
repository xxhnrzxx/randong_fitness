import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../coach.dart';
import '../models.dart';
import '../reminder.dart';
import '../sound.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/motivation.dart';
import 'onboarding_page.dart';
import 'plan_editor_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final totalSeconds = store.records.fold<int>(0, (s, r) => s + r.durationSeconds);
    final recentWeights = store.weights.length > 10 ? store.weights.sublist(store.weights.length - 10) : store.weights;

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          // —— 头像 & 昵称 ——
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Material(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () => _editNickname(context, store),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: cs.primary,
                        child: Text(
                          store.nickname.isEmpty ? '我' : store.nickname.characters.first,
                          style: TextStyle(fontSize: 26, color: cs.onPrimary, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    store.nickname,
                                    style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(Icons.edit, size: 16, color: cs.outline),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '累计训练 ${store.records.length} 次 · ${formatMinutes(totalSeconds)}',
                              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: LevelCard(xp: store.totalXp),
          ),

          // —— 训练计划 ——
          const SectionHeader('我的训练计划'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _PlanCard(store: store),
          ),

          // —— 声音 ——
          const SectionHeader('声音与语音'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Material(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
                    secondary: const Icon(Icons.notifications_active_outlined),
                    title: const Text('提示音'),
                    subtitle: const Text('倒计时滴滴声、休息结束、完成一组'),
                    value: store.soundOn,
                    onChanged: (v) {
                      store.updateSettings(sound: v);
                      if (v) CoachAudio.play(Sfx.go);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
                    secondary: const Icon(Icons.record_voice_over_outlined),
                    title: const Text('语音播报'),
                    subtitle: const Text('播报动作、重量、次数和休息时间'),
                    value: store.voiceOn,
                    onChanged: (v) {
                      store.updateSettings(voice: v);
                      if (v) CoachAudio.say('语音播报已打开');
                    },
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
                    secondary: const Icon(Icons.touch_app_outlined),
                    title: const Text('按键音'),
                    subtitle: const Text('点按钮时轻轻"哒"一声'),
                    value: store.tapOn,
                    onChanged: (v) {
                      store.updateSettings(tap: v);
                      if (v) CoachAudio.tap();
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            CoachAudio.voiceAvailable || !CoachAudio.initialized
                                ? '听不到声音？检查手机媒体音量是否打开'
                                : '这台手机的系统语音不支持中文，可以在系统设置 → 文字转语音 里安装中文语音包',
                            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => CoachAudio.cue(Sfx.go, '开始第 1 组，20 公斤，12 次'),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('试听'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // —— 打卡提醒 ——
          const SectionHeader('打卡提醒'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _ReminderCard(store: store),
          ),

          // —— 成就 ——
          SectionHeader('成就 ${kAchievements.where((a) => a.unlocked(store.records)).length}/${kAchievements.length}'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _AchievementGrid(records: store.records),
          ),

          // —— 身体数据 ——
          const SectionHeader('身体数据'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: _BodyTile(
                    label: '身高',
                    value: store.heightCm.toStringAsFixed(0),
                    unit: 'cm',
                    icon: Icons.height,
                    onTap: () async {
                      final v = await showNumberDialog(
                        context,
                        title: '身高',
                        unit: 'cm',
                        initial: store.heightCm,
                        min: 100,
                        max: 250,
                      );
                      if (v != null) store.updateProfile(heightCm: v);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BodyTile(
                    label: '体重',
                    value: store.latestWeight?.toStringAsFixed(1) ?? '--',
                    unit: 'kg',
                    icon: Icons.monitor_weight_outlined,
                    onTap: () => _recordWeight(context, store),
                  ),
                ),
              ],
            ),
          ),
          if (store.bmi != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: _BmiCard(bmi: store.bmi!),
            ),

          // —— 体重趋势 ——
          SectionHeader('体重趋势', action: '记录体重', onAction: () => _recordWeight(context, store)),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
            decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
            child: recentWeights.isEmpty
                ? const EmptyHint(icon: Icons.show_chart, text: '记录体重，查看变化趋势')
                : Column(
                    children: [
                      LineChart(
                        values: recentWeights.map((e) => e.kg).toList(),
                        labels: recentWeights.map((e) => '${e.date.month}/${e.date.day}').toList(),
                        height: 170,
                      ),
                      if (store.weights.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 4),
                          child: Builder(
                            builder: (context) {
                              final change = store.weights.last.kg - store.weights.first.kg;
                              final sign = change > 0 ? '+' : '';
                              return Text(
                                '共记录 ${store.weights.length} 次，累计变化 $sign${change.toStringAsFixed(1)} kg',
                                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
          ),

          // —— 数据备份 ——
          const SectionHeader('数据备份'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Material(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
                    leading: const Icon(Icons.ios_share_outlined),
                    title: const Text('导出备份'),
                    subtitle: const Text('把全部训练、体重和设置打包成一个文件保存或分享'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _exportBackup(context, store),
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                    leading: const Icon(Icons.file_download_outlined),
                    title: const Text('导入备份'),
                    subtitle: const Text('选择备份文件恢复数据（会覆盖当前数据）'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _importBackup(context, store),
                  ),
                ],
              ),
            ),
          ),

          // —— 其他 ——
          const SectionHeader('其他'),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: const Icon(Icons.info_outline),
            title: const Text('关于燃动健身'),
            onTap: () => showAboutDialog(
              context: context,
              applicationName: '燃动健身',
              applicationVersion: '2.1.0',
              applicationIcon: Icon(Icons.local_fire_department, color: cs.primary, size: 40),
              children: const [
                Text(
                  '健身房新手的私人教练：每天告诉你练什么、动画演示标准动作、自动推荐重量。\n\n'
                  '所有数据仅保存在本机。重量建议和热量均为估算，仅供参考。'
                  '运动前请充分热身，动作以安全为先，如有不适请立即停止。',
                ),
              ],
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: Icon(Icons.delete_forever_outlined, color: cs.error),
            title: Text('清除所有数据', style: TextStyle(color: cs.error)),
            onTap: () => _confirmClear(context, store),
          ),
        ],
      ),
    );
  }

  Future<void> _editNickname(BuildContext context, AppStore store) async {
    final ctrl = TextEditingController(text: store.nickname);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('修改昵称'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 12,
          decoration: const InputDecoration(hintText: '输入昵称'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(context, ctrl.text), child: const Text('保存')),
        ],
      ),
    );
    final v = name?.trim();
    if (v != null && v.isNotEmpty) store.updateProfile(nickname: v);
  }

  Future<void> _recordWeight(BuildContext context, AppStore store) async {
    final v = await showNumberDialog(
      context,
      title: '记录今日体重',
      unit: 'kg',
      initial: store.latestWeight ?? 60,
      min: 20,
      max: 300,
      decimal: true,
    );
    if (v != null) store.addWeight(v);
  }

  Future<void> _confirmClear(BuildContext context, AppStore store) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清除所有数据？'),
        content: const Text('将删除全部训练记录、体重记录和个人设置，且无法恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              minimumSize: const Size(64, 40),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (ok == true) await store.clearAll();
  }

  Future<void> _exportBackup(BuildContext context, AppStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final json = jsonEncode(store.exportData());
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final name = 'randong-backup-${now.year}${two(now.month)}${two(now.day)}.json';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(utf8.encode(json), name: name, mimeType: 'application/json')],
          subject: '燃动健身数据备份',
          text: '燃动健身数据备份（$name），换手机时在「我的 → 数据备份 → 导入备份」里恢复',
        ),
      );
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('导出失败：系统分享不可用')));
    }
  }

  Future<void> _importBackup(BuildContext context, AppStore store) async {
    final messenger = ScaffoldMessenger.of(context);
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('打开文件选择失败')));
      return;
    }
    if (picked == null || picked.files.isEmpty) return; // 用户取消选择
    final bytes = picked.files.first.bytes;
    if (bytes == null) {
      messenger.showSnackBar(const SnackBar(content: Text('无法读取所选文件')));
      return;
    }
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException('root is not a map');
      data = decoded;
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('这个文件不是有效的备份文件')));
      return;
    }
    final err = AppStore.checkBackup(data);
    if (err != null) {
      messenger.showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    final recordCount = (data['records'] as List).length;
    final weightCount = (data['weights'] as List).length;
    final exportedAt = DateTime.tryParse(data['exportedAt'] as String? ?? '');
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入这份备份？'),
        content: Text(
          '将用备份覆盖当前全部数据：共 $recordCount 条训练记录、$weightCount 条体重记录'
          '${exportedAt != null ? '，备份于 ${exportedAt.year} 年 ${exportedAt.month} 月 ${exportedAt.day} 日' : ''}。\n\n'
          '当前数据如果没有另行备份，覆盖后无法恢复。',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('覆盖导入'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final result = await store.importData(data);
    messenger.showSnackBar(SnackBar(content: Text(result ?? '导入成功，数据已恢复')));
  }
}

/// 数字输入弹窗
Future<double?> showNumberDialog(
  BuildContext context, {
  required String title,
  required String unit,
  required double initial,
  required double min,
  required double max,
  bool decimal = false,
}) {
  final ctrl = TextEditingController(text: decimal ? initial.toStringAsFixed(1) : initial.toStringAsFixed(0));
  String? error;
  return showDialog<double>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void submit() {
          final v = double.tryParse(ctrl.text.trim());
          if (v == null || v < min || v > max) {
            setState(() => error = '请输入 ${min.toStringAsFixed(0)} - ${max.toStringAsFixed(0)} 之间的数值');
            return;
          }
          Navigator.pop(context, v);
        }

        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.numberWithOptions(decimal: decimal),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.]' : r'[0-9]'))],
            decoration: InputDecoration(suffixText: unit, errorText: error),
            onSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
              onPressed: submit,
              child: const Text('保存'),
            ),
          ],
        );
      },
    ),
  );
}

class _BodyTile extends StatelessWidget {
  const _BodyTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final String unit;
  final IconData icon;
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
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: value,
                            style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(
                            text: ' $unit',
                            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: cs.outline),
            ],
          ),
        ),
      ),
    );
  }
}

class _BmiCard extends StatelessWidget {
  const _BmiCard({required this.bmi});

  final double bmi;

  // 中国成人标准
  static const _ranges = [
    (18.5, '偏瘦', Color(0xFF42A5F5)),
    (24.0, '正常', Color(0xFF43A047)),
    (28.0, '超重', Color(0xFFFFA000)),
    (99.0, '肥胖', Color(0xFFE53935)),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final cat = _ranges.firstWhere((r) => bmi < r.$1);
    // 指示器位置：映射 15 ~ 32 区间
    final pos = ((bmi - 15) / 17).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('BMI', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              const SizedBox(width: 8),
              Text(bmi.toStringAsFixed(1), style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: cat.$3.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  cat.$2,
                  style: TextStyle(color: cat.$3, fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Row(
                    children: [
                      // 15-18.5 / 18.5-24 / 24-28 / 28-32
                      _seg(3.5, _ranges[0].$3, left: true),
                      _seg(5.5, _ranges[1].$3),
                      _seg(4.0, _ranges[2].$3),
                      _seg(4.0, _ranges[3].$3, right: true),
                    ],
                  ),
                  Positioned(
                    left: c.maxWidth * pos - 7,
                    top: -4,
                    child: Container(
                      width: 14,
                      height: 16,
                      decoration: BoxDecoration(
                        color: cs.surface,
                        border: Border.all(color: cs.onSurface, width: 2.5),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, r) in _ranges.indexed)
                Expanded(
                  flex: const [35, 55, 40, 40][i],
                  child: Text(
                    r.$2,
                    textAlign: TextAlign.center,
                    style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _seg(double flex, Color c, {bool left = false, bool right = false}) {
    return Expanded(
      flex: (flex * 10).round(),
      child: Container(
        height: 8,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.horizontal(
            left: left ? const Radius.circular(4) : Radius.zero,
            right: right ? const Radius.circular(4) : Radius.zero,
          ),
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.store});

  final AppStore store;

  void _edit(BuildContext context, int i) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlanEditorPage(initialIndex: i)));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final p = store.program;
    final next = store.nextSession % p.sessions.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(store.goal.icon, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    Text(
                      '${store.goal.label} · ${store.experience.label} · 每周 ${store.weeklyGoal} 练'
                      '${store.hasCustomProgram ? ' · 已手动调整' : ''}',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnboardingPage(editing: true))),
                child: const Text('重新定制'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, s) in p.sessions.indexed)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  side: BorderSide.none,
                  backgroundColor: i == next ? cs.primaryContainer : null,
                  label: Text(i == next ? '${s.name}（下次）' : s.name),
                  onPressed: () => _edit(context, i),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => _edit(context, next),
              icon: const Icon(Icons.edit_note),
              label: const Text('编辑计划'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementGrid extends StatelessWidget {
  const _AchievementGrid({required this.records});

  final List<WorkoutRecord> records;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    const gold = Color(0xFFFFB443);
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.9,
      children: [
        for (final a in kAchievements)
          Builder(
            builder: (context) {
              final v = a.measure(records);
              final ok = v >= a.target;
              return Tooltip(
                message: a.desc,
                triggerMode: TooltipTriggerMode.tap,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: ok ? gold.withValues(alpha: 0.16) : cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: ok ? gold : cs.surfaceContainerHighest,
                        child: Icon(a.icon, color: ok ? Colors.white : cs.outline, size: 22),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        a.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.labelMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: ok ? null : cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ok ? '已解锁' : '${v.clamp(0, a.target)}/${a.target}',
                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// 打卡提醒设置卡：开关（打开时申请通知权限）+ 提醒时间
class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final supported = ReminderService.supported;
    final timeText =
        '${store.reminderHour.toString().padLeft(2, '0')}:${store.reminderMinute.toString().padLeft(2, '0')}';
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
            secondary: const Icon(Icons.alarm_outlined),
            title: const Text('每日打卡提醒'),
            subtitle: Text(supported ? '到点还没练时提醒你，当天练过就不打扰' : 'Web 版暂不支持系统通知，请用手机 App 接收提醒'),
            value: supported && store.reminderOn,
            onChanged: supported ? (v) => _toggle(context, v) : null,
          ),
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
            leading: const Icon(Icons.schedule_outlined),
            title: const Text('提醒时间'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  timeText,
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurfaceVariant),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right, color: cs.outline),
              ],
            ),
            enabled: supported && store.reminderOn,
            onTap: () => _pickTime(context),
          ),
        ],
      ),
    );
  }

  Future<void> _toggle(BuildContext context, bool v) async {
    if (!v) {
      store.updateReminder(on: false);
      ReminderService.sync(store);
      return;
    }
    final ok = await ReminderService.requestPermission();
    if (!context.mounted) return;
    if (!ok) {
      // 权限被拒：保持关闭并给出去设置的提示，不反复弹系统权限框
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('通知权限没有开启，去系统设置里允许「燃动健身」发送通知后就能用提醒啦')),
      );
      return;
    }
    store.updateReminder(on: true);
    ReminderService.sync(store);
  }

  Future<void> _pickTime(BuildContext context) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: store.reminderHour, minute: store.reminderMinute),
      helpText: '选择每天的提醒时间',
    );
    if (t == null) return;
    store.updateReminder(hour: t.hour, minute: t.minute);
    ReminderService.sync(store);
  }
}
