// relocate_packages.dart PACKAGE_CONFIG PUB_CACHE
//
// Removes from the pub cache the packages that are only needed to compile the
// flutter tool, and makes the package configuration relative.
import 'dart:convert';
import 'dart:io';

const keep = {'flutter_template_images'};

void main(List<String> args) {
  final config = File(args[0]);
  final cache = Directory(args[1]).absolute.path;
  final json = jsonDecode(config.readAsStringSync()) as Map<String, dynamic>;
  final packages = <Object?>[];
  final kept = <String>{};
  for (final p in (json['packages'] as List).cast<Map<String, dynamic>>()) {
    final uri = p['rootUri'] as String;
    if (!uri.startsWith('file:')) {
      packages.add(p);
    } else if (keep.contains(p['name'])) {
      final dir = Uri.parse(uri).toFilePath();
      kept.add(dir);
      packages.add({...p, 'rootUri': '../../../pub-cache${dir.substring(cache.length)}'});
    }
  }
  json['packages'] = packages;
  for (final key in ['generated', 'flutterRoot', 'flutterVersion', 'pubCache']) {
    json.remove(key);
  }
  config.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(json));
  for (final d in Directory('$cache/hosted/pub.dev').listSync()) {
    if (!kept.contains(d.path)) d.deleteSync(recursive: true);
  }
  for (final d in Directory(cache).listSync()) {
    if (!d.path.endsWith('/hosted')) d.deleteSync(recursive: true);
  }
  final hashes = Directory('$cache/hosted/pub.dev/.cache');
  if (hashes.existsSync()) hashes.deleteSync(recursive: true);
}
