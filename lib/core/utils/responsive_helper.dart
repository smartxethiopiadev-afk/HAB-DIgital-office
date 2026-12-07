import 'package:flutter/widgets.dart';

class ResponsiveHelper {
  ResponsiveHelper._();

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= 800;

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < 800;
}