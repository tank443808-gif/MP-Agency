import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'package:mp_agency/app.dart';
import 'package:mp_agency/core/data/app_data.dart';
import 'package:mp_agency/features/product/data/sample_photos.dart';
import 'package:mp_agency/firebase_options.dart';

/// 테스트 모드: 내 컴퓨터의 Firebase 에뮬레이터(가짜 서버)에 연결
///
/// `flutter run -d chrome --dart-define=USE_FIREBASE_EMULATOR=true`
/// 처럼 켰을 때만 동작. 실제 서버의 회원·데이터를 건드리지 않고
/// 손님·사장님 계정을 만들어 전체 흐름을 시험할 수 있음.
/// (먼저 `firebase emulators:start --only auth,firestore` 실행)
const _useEmulator = bool.fromEnvironment('USE_FIREBASE_EMULATOR');

/// 앱 시작점: Firebase 초기화 → Firestore 저장 모드 → 앱 실행
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  if (_useEmulator) {
    await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
    FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8085);
    debugPrint('⚠️ 테스트 모드: Firebase 에뮬레이터에 연결했어요 (실제 서버 아님)');
  }
  // 실제 앱은 Firestore에 저장 (미리보기·테스트는 메모리)
  AppData.useFirestore = true;
  // 예시 매장 사장님이 등록한 음식 사진 읽어 두기
  await SamplePhotos.preload();
  runApp(const MyApp());
}
