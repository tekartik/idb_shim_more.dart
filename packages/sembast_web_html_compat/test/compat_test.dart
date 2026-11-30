import 'package:sembast_web_html_compat/sembast_web_html.dart';
import 'package:test/test.dart';

Future<void> main() async {
  test('compile on io', () {
    // The library compiles everywhere, the factory is web (dart2js) only.
    try {
      databaseFactoryWeb;
    } catch (e) {
      print(e);
    }
  });
}
