import 'package:flutter/material.dart';

import 'package:mp_agency/core/widgets/app_loading_screen.dart';
import 'package:mp_agency/features/auth/models/app_user.dart';
import 'package:mp_agency/features/sync/services/data_sync.dart';

/// 로그인 후 첫 데이터를 받을 때까지 로딩 화면을 보여주고, 다 받으면 [builder]를 그림
class SyncGate extends StatefulWidget {
  const SyncGate({super.key, required this.user, required this.builder});

  final AppUser user;
  final WidgetBuilder builder;

  @override
  State<SyncGate> createState() => _SyncGateState();
}

class _SyncGateState extends State<SyncGate> {
  late final Future<void> _ready = DataSync.instance.start(widget.user);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.done) {
          return widget.builder(context);
        }
        return const AppLoadingScreen();
      },
    );
  }
}
