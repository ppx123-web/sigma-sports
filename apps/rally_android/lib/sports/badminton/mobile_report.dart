part of 'badminton.dart';

Future<void> exportReport(BuildContext context, String path) async {
  try {
    final ok = await device.invokeMethod<bool>('export', '$path/review.pdf');
    if (context.mounted && ok == true) toast(context, 'PDF 已导出');
  } catch (e) {
    if (context.mounted) toast(context, explain(e));
  }
}

class MobileReport extends StatefulWidget {
  final String path, name;
  final List<Json> shots;
  const MobileReport(this.path, this.shots, this.name, {super.key});
  @override
  State<MobileReport> createState() => _MobileReport();
}

class _MobileReport extends State<MobileReport> {
  String? athlete;
  int cursor = 0, phase = 1;
  final scroll = ScrollController();
  final chips = ScrollController();
  List<Json> get selected => widget.shots
      .where((j) => athlete == null || j['athlete'] == athlete)
      .toList();
  @override
  void dispose() {
    scroll.dispose();
    chips.dispose();
    super.dispose();
  }

  void select(int i) {
    setState(() {
      cursor = i;
      phase = 1;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
    if (chips.hasClients) {
      chips.animateTo(
        (i * 90.0 - 92).clamp(0.0, chips.position.maxScrollExtent),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  Widget note(IconData icon, String title, String detail, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: context.panel([
        Row(
          children: [
            Icon(icon, color: color, size: 21),
            const SizedBox(width: 8),
            Text(title, style: context.face(16, color, FontWeight.w700)),
          ],
        ),
        g8,
        SelectableText(detail, style: context.face(16).copyWith(height: 1.65)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = selected;
    final shot = rows[cursor], ordinal = widget.shots.indexOf(shot) + 1;
    final stages = (shot['phases'] as List).cast<Json>();
    final wide = phase == 3, chosen = stages[wide ? 1 : phase];
    final image = File(
      '${widget.path}/shot-$ordinal-${wide ? "wide" : phase}.jpg',
    );
    final people = widget.shots.map((s) => s['athlete'] as String).toSet();
    final names = <String?>[null, ...people];
    final ai = shot['ai'] == true;
    final ids = widget.shots.map((s) => s['n'] as int).toList();
    final props = shot['caption'].toString().split('   /   ');
    return Scaffold(
      appBar: AppBar(
        title: Text(
          ai ? 'AI 技术点评' : '图文点评',
          style: context.face(19, context.ink, FontWeight.bold),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => push(context, Preview(widget.path, ids)),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
            label: const Text('预览 PDF'),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text(
              widget.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.face(13, context.grey),
            ),
            if (people.length > 1) ...[
              g8,
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final name in names)
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: ChoiceChip(
                          showCheckmark: false,
                          label: Text(name ?? '全部球员'),
                          selected: athlete == name,
                          onSelected: (_) {
                            athlete = name;
                            select(0);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
            g8,
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    controller: chips,
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (int i = 0; i < rows.length; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor: cursor == i
                                    ? context.tint
                                    : context.well,
                                foregroundColor: cursor == i
                                    ? context.onAccent
                                    : context.ink,
                                minimumSize: const Size(75, 38),
                              ),
                              onPressed: () => select(i),
                              child: Text('第 ${rows[i]['n']} 拍'),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                context.sub('${cursor + 1} / ${rows.length}'),
              ],
            ),
            g16,
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                context.badge(shot['athlete']),
                context.badge(shot['source'], color: context.sky),
              ],
            ),
            g8,
            Text(
              shot['label'],
              style: context.face(22, context.ink, FontWeight.bold),
            ),
            if ((shot['focus'] ?? '').isNotEmpty) ...[
              g8,
              Text(
                shot['focus'],
                style: context.face(16, context.tint, FontWeight.w700),
              ),
            ],
            g16,
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: AspectRatio(
                aspectRatio: wide ? 16 / 9 : 4 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    InteractiveViewer(
                      key: ValueKey(image.path),
                      maxScale: 5,
                      child: Image.file(image, fit: BoxFit.contain),
                    ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 5,
                          horizontal: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .72),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${wide ? "全场" : chosen["title"]}   ${chosen["stamp"]}',
                          style: context.face(
                            12,
                            Colors.white,
                            FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            g8,
            Row(
              children: [
                for (int i = 0; i < 4; i++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(right: i == 3 ? 0 : 5),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: i == phase
                              ? context.sky
                              : context.well,
                          foregroundColor: i == phase
                              ? context.onAccent
                              : context.ink,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => setState(() => phase = i),
                        child: Text(
                          i == 3 ? '全场' : stages[i]['title'],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            g8,
            Text(chosen['stat'], style: context.face(14, context.sky)),
            g8,
            context.sub('双指放大  ·  绿色为骨架，蓝圈为球位，角度为二维估计'),
            if (phase == 1 || wide) ...[
              g8,
              Text(
                '${props.skip(1).join("  ·  ")}${shot['joint'] >= 0 ? "（橙圈）" : ""}',
                style: context.face(14, context.warn),
              ),
            ],
            if ((shot['warning'] ?? '').isNotEmpty) ...[
              g8,
              Text(shot['warning'], style: context.face(14, context.warn)),
            ],
            g16,
            note(Icons.visibility_outlined, '画面依据', shot['basis'], context.sky),
            note(
              Icons.troubleshoot_rounded,
              '问题与影响',
              shot['issue'],
              context.warn,
            ),
            note(
              Icons.tips_and_updates_outlined,
              '怎么改',
              shot['fix'],
              context.tint,
            ),
            note(Icons.sports_tennis, '专项练习', shot['drill'], context.tint),
            note(
              Icons.check_circle_outline,
              '下次怎么检查',
              shot['check'],
              context.sky,
            ),
            if ((shot['tactic'] ?? '').isNotEmpty)
              note(Icons.route_outlined, '战术选择', shot['tactic'], context.sky),
            if ((shot['evidence'] ?? '').isNotEmpty)
              context.sub(shot['evidence']),
            if (ai) ...[g8, context.sub('AI 建议仅供复盘参考，请对照视频确认。')],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            IconButton(
              onPressed: cursor > 0 ? () => select(cursor - 1) : null,
              tooltip: '上一拍',
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: FilledButton.tonal(
                onPressed: cursor + 1 < rows.length
                    ? () => select(cursor + 1)
                    : () => select(0),
                child: Text(cursor + 1 < rows.length ? '下一拍' : '回到开头'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => exportReport(context, widget.path),
                icon: const Icon(Icons.download_rounded, size: 20),
                label: const Text('导出 PDF'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
