import 'dart:convert';
import 'dart:io';

import 'package:pharma_mascot/src/engine.dart';

Map<String, dynamic> readJson(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
Rig loadRig() => Rig.fromJson(readJson('assets/rig.json'));
