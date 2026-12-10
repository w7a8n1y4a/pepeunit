import 'package:flutter/material.dart';

import '../../locale/languages.dart';
import '../../navigation/sections.dart';

Color get dashboardsColor => sectionById('dashboards')!.color;

/// Words for the page window's order cell: `desc` is newest first.
String dashboardOrderLabel(String language, String order) {
  if (order == 'asc') return localized(language, 'Старые', 'Old');
  return localized(language, 'Новые', 'New');
}

bool dashboardNameOk(String name) {
  final length = name.trim().runes.length;
  return length > 0 && length <= 120;
}

String dashboardNameIssue(String language) => localized(
  language,
  'Введите от 1 до 120 символов',
  'Enter 1 to 120 characters',
);

/// Menu of the section: add a dashboard, then search.
const dashboardsMenuIds = ['add', 'search'];
