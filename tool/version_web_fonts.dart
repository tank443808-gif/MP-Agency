// 웹 배포 전에 글꼴 파일 이름에 내용 해시를 붙여 주는 스크립트.
//
// 왜 필요한가: Flutter는 빌드할 때마다 아이콘 글꼴(MaterialIcons)을 "쓰는 아이콘만" 남겨
// 새로 만들지만 파일 이름은 항상 같다. 그래서 브라우저가 예전 글꼴을 저장해 두고 있으면
// 새로 추가한 아이콘이 빈칸으로 보인다. 내용이 바뀌면 이름도 바뀌게 해서 항상 새 파일을 받게 한다.
//
// 실행: flutter build web --release 다음에
//   dart run tool/version_web_fonts.dart
// (firebase deploy 때는 firebase.json의 predeploy가 자동으로 실행)
import 'dart:convert';
import 'dart:io';

void main() {
  const root = 'build/web/assets';
  final manifestFile = File('$root/FontManifest.json');
  if (!manifestFile.existsSync()) {
    stderr.writeln('build/web이 없어요. 먼저 flutter build web --release를 실행하세요.');
    exit(1);
  }
  final manifest = jsonDecode(manifestFile.readAsStringSync()) as List;
  var renamed = 0;
  for (final family in manifest) {
    for (final font in (family as Map)['fonts'] as List) {
      final asset = (font as Map)['asset'] as String;
      final file = File('$root/$asset');
      if (!file.existsSync()) continue;
      final hash = _fnv1a(file.readAsBytesSync());
      final dot = asset.lastIndexOf('.');
      // 이미 해시가 붙어 있으면 건너뜀 (두 번 실행해도 안전)
      if (RegExp(r'\.[0-9a-f]{8}$').hasMatch(asset.substring(0, dot))) continue;
      final versioned =
          '${asset.substring(0, dot)}.$hash${asset.substring(dot)}';
      file.copySync('$root/$versioned');
      font['asset'] = versioned;
      renamed++;
    }
  }
  manifestFile.writeAsStringSync(jsonEncode(manifest));
  stdout.writeln('글꼴 $renamed개에 버전 이름을 붙였어요.');
}

/// 내용이 바뀌면 달라지는 짧은 값 (FNV-1a 32비트, 16진수 8자리)
String _fnv1a(List<int> bytes) {
  var h = 0x811c9dc5;
  for (final b in bytes) {
    h ^= b;
    h = (h * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16).padLeft(8, '0');
}
