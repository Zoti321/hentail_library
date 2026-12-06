import 'package:flutter/material.dart';

/// Slot-based chrome and a pane that fills the remaining height.
class ShellContentLayout extends StatelessWidget {
  const ShellContentLayout({
    super.key,
    required this.pane,
    this.titleBar,
    this.feedback = const <Widget>[],
    this.bottomNavigation,
  });

  final Widget pane;
  final Widget? titleBar;
  final List<Widget> feedback;
  final Widget? bottomNavigation;

  @override
  Widget build(BuildContext context) => ScaffoldMessenger(
    // The local Scaffold excludes the rail and owns bottom-navigation avoidance.
    child: Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ?titleBar,
          ...feedback,
          Expanded(child: pane),
        ],
      ),
      bottomNavigationBar: bottomNavigation,
    ),
  );
}
