import 'dart:io';

import 'package:path/path.dart';
import 'package:sdb_exp1_support/sdb_exp1_support.dart';
import 'package:test/test.dart';

void main() {
  test('variants', () {
    expect(exp1Variants.map((variant) => variant.name), [
      'idb',
      'idb_sqflite',
      'sdb_sembast',
      'merged',
    ]);
    for (var variant in exp1Variants) {
      expect(basename(variant.dir), 'exp1_app');
      // Each entry point exists.
      expect(
        File(join(variant.dir, variant.target ?? 'lib/main.dart')).existsSync(),
        isTrue,
        reason: variant.name,
      );
    }
    // One port per variant.
    expect(exp1Variants.map((variant) => variant.webPort).toSet().length, 4);
    // sqlite on the web: on request.
    expect(exp1ScenarioTool.selectVariants('all', 'web').map((v) => v.name), [
      'idb',
      'sdb_sembast',
      'merged',
    ]);
    expect(
      exp1ScenarioTool.selectVariants('idb_sqflite', 'web').single.webPort,
      8772,
    );
    expect(exp1ScenarioTool.selectVariants('all', 'linux'), exp1Variants);
    expect(exp1ScenarioTool.parser.parse([]).option('variant'), 'merged');
  });
}
