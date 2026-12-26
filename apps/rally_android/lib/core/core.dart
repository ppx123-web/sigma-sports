import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:sports_sigma_app/training.dart' show SigmaLight;

part 'services.dart';
part 'settings.dart';

part 'theme.dart';

const g8 = SizedBox(height: 8),
    g16 = SizedBox(height: 16),
    g24 = SizedBox(height: 24);
String stamp(num sec, {bool exact = false}) {
  final n = (sec * 100).round();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(n ~/ 6000)}:${two(n ~/ 100 % 60)}${exact ? '.${two(n % 100)}' : ''}';
}

String titleOf(Json job) =>
    job['name'].toString().replaceFirst(RegExp(r'\.[^.]{1,5}$'), '');
void toast(BuildContext c, String text) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
}

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));
