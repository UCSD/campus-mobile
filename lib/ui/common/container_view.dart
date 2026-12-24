import 'package:campus_mobile_experimental/ui/navigator/top.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ContainerView extends StatelessWidget {
  const ContainerView({Key? key, required this.child, this.title}) : super(key: key);

  final Widget child;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(50),
        child: title == null ? Provider.of<CustomAppBar>(context).appBar : CMAppBar(title: title),
      ),
      body: child,
    );
  }
}
