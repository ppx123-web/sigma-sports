import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart';

import '../../core/core.dart';
import '../module.dart';
import 'badminton.dart';

class BadmintonModule extends SportModule {
  const BadmintonModule(this.session);
  final BadmintonSession session;
  @override
  SportType get type => SportType.badminton;
  @override
  Color accent(BuildContext context) => context.sky;
  @override
  String get description => '球路追踪 · 骨架标注 · 逐拍建议';
  @override
  String get viewLabel => '复盘与报告';
  @override
  String get createLabel => '分析视频';
  @override
  Future<void> view(BuildContext context, SportContext sports) =>
      library(context);
  @override
  Future<void> create(BuildContext context, SportContext sports) =>
      library(context, create: true);

  Future<void> library(
    BuildContext context, {
    bool create = false,
    bool tasks = false,
    Json? job,
  }) async {
    await push<void>(
      context,
      Library(create: create, section: tasks ? 1 : 0, job: job),
    );
    await session.reload();
  }
}
