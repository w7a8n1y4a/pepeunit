import 'package:flutter/material.dart';

import '../../locale/languages.dart';
import '../../navigation/sections.dart';

Color get dashboardsColor => sectionById('dashboards')!.color;

/// Words for the page window's order cell: `desc` is newest first.
String dashboardOrderLabel(String language, String order) {
  if (order == 'asc') return localized(language, 'Старые', 'Old');
  return localized(language, 'Новые', 'New');
}

/// Name and title of a dashboard or a panel: `4..20` of letters, digits, `_`,
/// `.` and `-`. The backend refuses any other text.
final dashboardNamePattern = RegExp(r'^[A-Za-z0-9_.-]{4,20}$');

bool dashboardNameOk(String name) => dashboardNamePattern.hasMatch(name.trim());

String dashboardNameIssue(String language) => localized(
  language,
  'От 4 до 20: буквы, цифры, _ . -',
  '4 to 20: letters, digits, _ . -',
);

/// Menu of the section: add a dashboard, then search.
const dashboardsMenuIds = ['add', 'search'];
