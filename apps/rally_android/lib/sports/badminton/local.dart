part of 'badminton.dart';

late Directory root;
Directory folder(String id) {
  if (!RegExp(r'^(?:[a-f0-9]{32}|phone[0-9]+)$').hasMatch(id)) {
    throw const Problem('复盘编号无效');
  }
  return Directory('${root.path}/$id');
}

File localFile(String id, String name) => File('${folder(id).path}/$name');
Future<Json> readData(File f) async =>
    await compute(parseBytes, await f.readAsBytes()) as Json;
Future<void> saveData(File file, Json data) async {
  final tmp = File('${file.path}.part');
  await tmp.writeAsString(await compute(jsonEncode, data), flush: true);
  await tmp.rename(file.path);
}

Future<List<Json>> phoneLibrary() async {
  final items = <Json>[];
  await for (final d in root.list(followLinks: false)) {
    if (d is! Directory) continue;
    try {
      final f = File('${d.path}/job.json');
      if (!await f.exists()) continue;
      final job = jsonDecode(await f.readAsString()) as Json;
      if (folder(job['id']).path == d.path && job['local'] == true) {
        items.add(job);
      }
    } catch (_) {}
  }
  return items..sort((a, b) => b['saved'].compareTo(a['saved']));
}

List<Json> bodies(Json r, int f) => (r['poses'][f] as List).cast<Json>();
Json? poseAt(Json r, int f, dynamic player) =>
    bodies(r, f).where((p) => p['id'] == player).firstOrNull;
double dist(List a, List b) =>
    math.sqrt(math.pow(a[0] - b[0], 2) + math.pow(a[1] - b[1], 2));
List<num> center(Json p) {
  final b = p['box'];
  return [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2];
}

double tall(Json p) => (p['box'][3] - p['box'][1]).toDouble();
const joints = {
  'left_elbow': [5, 7, 9],
  'right_elbow': [6, 8, 10],
  'left_knee': [11, 13, 15],
  'right_knee': [12, 14, 16],
};
const jointNames = {
  'left_elbow': '左肘',
  'right_elbow': '右肘',
  'left_knee': '左膝',
  'right_knee': '右膝',
  'left_wrist': '左腕',
  'right_wrist': '右腕',
};
const jointIndices = {
  'left_elbow': 7,
  'right_elbow': 8,
  'left_knee': 13,
  'right_knee': 14,
  'left_wrist': 9,
  'right_wrist': 10,
};
Json angles(List kp) {
  final out = <String, dynamic>{};
  for (final e in joints.entries) {
    if (e.value.any((i) => kp[i][2] < .4)) continue;
    final [a, b, c] = e.value.map((i) => kp[i] as List).toList();
    final ab = dist(a, b), bc = dist(b, c);
    if (ab < 3 || bc < 3) continue;
    out[e.key] =
        (math.acos(
                  ((ab * ab + bc * bc - math.pow(dist(a, c), 2)) /
                          (2 * ab * bc))
                      .clamp(-1, 1),
                ) *
                180 /
                math.pi)
            .round();
  }
  return out;
}

String metrics(Json? p) {
  final a = p?['angles'] as Map? ?? {};
  return [
    for (final e in jointNames.entries)
      if (a[e.key] is num) '${e.value} ${a[e.key]}°',
  ].join('   ');
}

int clampFrame(Json r, int f) => f.clamp(0, r['poses'].length - 1 as int);
List<num>? bird(Json r, int f) {
  if (f < 0 || f >= r['shuttle'].length) return null;
  final b = r['shuttle'][f];
  if (b == null) return null;
  return [b['x'], b['y']];
}

Json refine(String path) {
  final file = File('$path/raw.json');
  final r = jsonDecode(file.readAsStringSync()) as Json;
  r['revision'] = 1;
  r['mode'] = 'phone';
  final n = r['poses'].length as int, fps = r['meta']['fps'] as int;
  final tracks = <int, Json>{}, last = <int, int>{};
  var seq = 0;
  for (int f = 0; f < n; f++) {
    final players = bodies(r, f);
    final matches = <(double, int, Json)>[];
    tracks.removeWhere((id, p) => f - last[id]! > fps);
    for (final p in players) {
      p['angles'] = angles(p['kp']);
      for (final t in tracks.entries) {
        final ratio = tall(t.value) / tall(p);
        final cost =
            dist(center(t.value), center(p)) / tall(p) +
            .35 * (ratio - 1).abs() +
            .035 * (f - last[t.key]!);
        if (cost < .87 && ratio > .5 && ratio < 2) {
          matches.add((cost, t.key, p));
        }
      }
    }
    final assigned = <int>{};
    matches.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (_, id, p) in matches) {
      if (p['id'] == null && assigned.add(id)) p['id'] = id;
    }
    for (final p in players) {
      final id = p['id'] ??= ++seq;
      tracks[id] = p;
      last[id] = f;
    }
  }
  final hits = <Json>[];
  // An isolated jump to a static feature and back is usually a false peak.
  // Leave a gap in the track instead of inventing a measured contact point.
  final width = r['meta']['width'] as num;
  for (final span in [1, 2]) {
    for (int i = 1; i + span < n; i++) {
      final left = bird(r, i - 1), right = bird(r, i + span);
      final a = bird(r, i), b = bird(r, i + span - 1);
      if (left == null || right == null || a == null || b == null) continue;
      final jump = math.min(dist(left, a), dist(b, right));
      if (jump > width * .065 &&
          dist(left, right) < jump * .78 &&
          dist(a, b) < jump * .45) {
        for (int j = i; j < i + span; j++) {
          r['shuttle'][j] = null;
        }
      }
    }
  }
  for (int f = 0; f < n - 1; f++) {
    final point = bird(r, f);
    if (point == null) continue;
    final next = bird(r, f + 1) ?? bird(r, f + 2);
    if (next == null) continue;
    final prev = bird(r, f - 1) ?? bird(r, f - 2);
    final travel = dist(point, next);
    if (travel < r['meta']['width'] * .012 ||
        travel > r['meta']['width'] * .52) {
      continue;
    }
    double turn = 1;
    if (prev != null) {
      final a = dist(prev, point), b = dist(next, prev);
      if (a < 3) continue;
      turn =
          1 -
          ((b * b - a * a - travel * travel) / (2 * a * travel)).clamp(-1, 1);
      // A downward attacking shot can accelerate without reversing altitude.
      if (turn < .27 &&
          !(turn > .09 && travel > a * 1.55 && travel > width * .027)) {
        continue;
      }
    }
    var best = 0.0;
    Json? who;
    for (final p in bodies(r, f)) {
      for (int i = 9; i <= 10; i++) {
        final wrist = p['kp'][i];
        if (wrist[2] < .4) continue;
        final height = tall(p);
        var near = dist(point, wrist) / height;
        // A small distant player's striking wrist often overlaps the head.
        // Account for racket reach only for a raised hand and a ball above it.
        final shoulder = p['kp'][i - 4];
        final rise = (wrist[1] - point[1]) / height;
        if (shoulder[2] >= .4 &&
            wrist[1] < shoulder[1] + height * .16 &&
            rise > .23 &&
            rise < .91 &&
            point[1] < p['box'][1]) {
          final dx = (wrist[0] - point[0]).abs() / height;
          final reach = .13 + dx + (rise - .52).abs() * .4;
          near = math.min(near, reach.toDouble());
        }
        if (near > .61) continue;
        final score =
            (.66 - near) *
            (1 + turn) *
            (prev == null ? 0.62 : 1.0) *
            (1 - (wrist[1] - point[1]).abs() / tall(p) * .4);
        if (score > best) {
          best = score;
          who = p;
        }
      }
    }
    if (who == null || best < .18) continue;
    if (hits.isNotEmpty && f - hits.last['frame'] < 5) {
      if (hits.last['_score'] >= best) continue;
      hits.removeLast();
    }
    hits.add(localHit(r, f, who['id'])..['_score'] = best);
  }
  r['events'] = hits;
  profiles(r);
  File('$path/report.json').writeAsStringSync(jsonEncode(r), flush: true);
  file.deleteSync();
  return {'duration': r['meta']['duration'], 'hits': hits.length};
}

Json localHit(Json r, int f, int id, {String? label}) {
  final p = poseAt(r, f, id)!;
  final pt = bird(r, f), after = bird(r, f + 1) ?? bird(r, f + 2);
  final kp = p['kp'];
  final upper = pt != null && kp[5][2] >= .4 && kp[6][2] >= .4;
  final high = upper && pt[1] < (kp[5][1] + kp[6][1]) / 2;
  final height = upper ? (high ? '肩上' : '肩部或以下') : '高度待确认';
  final direction = pt == null || after == null
      ? '球路不明'
      : (after[1] - pt[1]).abs() < 6
      ? '画面平飞'
      : after[1] < pt[1]
      ? '画面上扬'
      : '画面下行';
  final fps = r['meta']['fps'] as num;
  final end = clampFrame(r, f + (.34 * fps).round());
  final recover = poseAt(r, end, id);
  final low =
      recover != null &&
      [9, 10].every(
        (i) =>
            recover['kp'][i][2] >= .4 &&
            recover['kp'][i + 2][2] >= .4 &&
            recover['kp'][i][1] > recover['kp'][i + 2][1],
      );
  final focus = low
      ? '检查回拍是否偏慢'
      : high
      ? '检查高点击球与落地衔接'
      : upper
      ? '检查迎球与回位衔接'
      : '先核对触拍时机和击球人';
  final check = low
      ? '对方触拍前，拍头是否已回到身前？'
      : high
      ? '回放击球后两步，是否能跟上下一次来球？'
      : '观察触球后是否及时回到能向两侧启动的位置。';
  return {
    'frame': f,
    'time': f / fps,
    'player': id,
    'athlete': '球员 $id',
    'label':
        label ??
        (high
            ? '肩上击球候选'
            : upper
            ? '中低位击球候选'
            : '击球候选'),
    'height': height,
    'direction': direction,
    'contact': pt,
    'angles': p['angles'],
    'confidence': label == null ? '待复核' : '手动标记',
    'source': label == null ? 'candidate' : 'manual',
    'coaching': {
      'focus': focus,
      'observation':
          '$height · $direction。${low ? "约 0.33 秒后，画面上双腕都低于同侧髋部。" : ""}',
      'analysis': low
          ? '若对手快速回球，垂腕等待可能增加提拍时间。请结合对方触球帧复核。'
          : high
          ? '若来球越过头顶才挥拍，容易被迫后仰，影响下一步启动。请对照准备帧检查。'
          : '若脚步还未到位就勉强伸臂，回位会变慢。结合前后帧检查是否有这个情况。',
      'steps': low
          ? ['随挥后将肘带回身前，把拍头提起。', '对方触球时做小垫步。']
          : high
          ? ['提前侧身举拍，调整到来球后方。', '在身前上方迎球，落地后向回动方向迈步。']
          : ['先用小步调整距离，让手肘和身体留出空间。', '击球后收拍至身前，顺势蹬回准备位。'],
      'check': check,
      'drill': high
          ? '同伴交替喂两个后场点，每次回球后回中，慢速做 6 轮。'
          : '同伴随机喂两侧来球，击球后回位，做 2 组，每组 6 拍。',
      'caution':
          '本机二维估计，需核对人和球。${label == null ? "候选帧可能偏离真实触拍。" : ""}无法从单帧确定握拍或三维关节角。',
      'phases': [
        {'title': '准备', 'frame': clampFrame(r, f - (fps * .25).round())},
        {'title': '触拍', 'frame': f},
        {'title': '还原', 'frame': end},
      ],
    },
  };
}

void profiles(Json r) {
  final people = <int, Json>{};
  for (final row in r['poses']) {
    for (final p in row) {
      final id = p['id'] as int;
      final a = people.putIfAbsent(
        id,
        () => {
          'id': id,
          'name': '球员 $id',
          'shots': <int>[],
          'frames': 0,
          'bent': 0,
        },
      );
      a['frames']++;
      if ((p['angles']['left_knee'] ?? 180) < 145 &&
          (p['angles']['right_knee'] ?? 180) < 145) {
        a['bent']++;
      }
    }
  }
  final shots = r['events'] as List;
  for (int i = 0; i < shots.length; i++) {
    final a = people[shots[i]['player']]!;
    a['shots'].add(i + 1);
    a['priority'] ??= shots[i]['coaching']['focus'];
  }
  for (final a in people.values) {
    final fps = r['meta']['fps'];
    a['motion_summary'] =
        '可见 ${(a["frames"] / fps).toStringAsFixed(1)} 秒 · 双膝投影角均小于 145° 约 ${(a["bent"] / fps).toStringAsFixed(1)} 秒';
  }
  r['athletes'] = people.values
      .where((a) => a['frames'] >= 4 || a['shots'].isNotEmpty)
      .toList();
}
