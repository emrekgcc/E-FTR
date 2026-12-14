import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/workspace.dart';

class CareDialogGuard extends StatefulWidget {
  const CareDialogGuard({super.key, required this.careId, required this.child});

  final String careId;
  final Widget child;

  @override
  State<CareDialogGuard> createState() => _CareDialogGuardState();
}

class _CareDialogGuardState extends State<CareDialogGuard> {
  late final String? _accountId;
  late final bool _wasListed;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    final state = context.read<Workspace>();
    _accountId = state.account?.id;
    _wasListed = state.relationships.any((care) => care.id == widget.careId);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<Workspace>();
    if (!_closing &&
        state.account?.id == _accountId &&
        (!_wasListed ||
            state.relationships.any(
              (care) => care.id == widget.careId && care.canOpen,
            ))) {
      return widget.child;
    }
    if (!_closing) {
      _closing = true;
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route != null && route.isActive) {
          route.navigator?.removeRoute(route);
        }
      });
    }
    return const SizedBox.shrink();
  }
}
