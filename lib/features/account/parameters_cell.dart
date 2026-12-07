import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app_scope.dart';
import '../../desktop/desktop_channel.dart';
import '../../hive/hex_scene.dart';
import '../../hive/hint.dart';
import '../../hive/marks.dart';
import '../../locale/languages.dart';
import '../../locale/time_zones.dart';

/// Language and UTC offset. Both apply only inside the client and are stored
/// as soon as they change.
class ParametersCell extends StatelessWidget {
  const ParametersCell({super.key});

  @override
  Widget build(BuildContext context) {
    final model = AppScope.of(context);
    final language = model.vault.language;
    final timeZone = model.vault.timeZone;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.maxWidth;
        final style = TextStyle(
          fontFamily: 'OpenGost Type B',
          fontSize: cellFont(side),
          decoration: TextDecoration.none,
          height: 1.05,
        );
        final languages = [
          for (final item in appLanguages)
            _LanguageChoice(
              name: item.nativeName,
              selected: item.code == language,
              style: style,
              onTap: () => model.setLanguage(item.code),
            ),
        ];
        return Padding(
          padding: EdgeInsets.fromLTRB(
            side * 0.14,
            side * 0.30,
            side * 0.14,
            side * 0.12,
          ),
          child: Column(
            children: [
              Expanded(
                child: appLanguages.length <= 4
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: languages,
                        ),
                      )
                    : ListView(padding: EdgeInsets.zero, children: languages),
              ),
              Container(
                height: max(1, side * 0.006),
                margin: EdgeInsets.symmetric(horizontal: side * 0.06),
                color: const Color(0xFFA1A1AA),
              ),
              SizedBox(
                height: side * 0.24,
                child: Row(
                  children: [
                    _ZoneStep(
                      left: true,
                      extent: side * 0.18,
                      label: localized(
                        language,
                        'Предыдущий пояс',
                        'Previous zone',
                      ),
                      onTap: () => model.setTimeZone(stepZone(timeZone, -1)),
                    ),
                    Expanded(
                      child: Semantics(
                        label: zoneLabel(timeZone, language),
                        excludeSemantics: true,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            zoneLabel(timeZone, language),
                            style: style.copyWith(
                              color: const Color(0xFFFFFFFF),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _ZoneStep(
                      left: false,
                      extent: side * 0.18,
                      label: localized(language, 'Следующий пояс', 'Next zone'),
                      onTap: () => model.setTimeZone(stepZone(timeZone, 1)),
                    ),
                  ],
                ),
              ),
              if (isNativeDesktop)
                _LanguageChoice(
                  id: 'desktop',
                  name: localized(language, 'Хоткеи', 'Shortcuts'),
                  style: style,
                  onTap: () => context.push('/people/settings/desktop'),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _LanguageChoice extends StatelessWidget {
  const _LanguageChoice({
    this.id = 'language-choice',
    required this.name,
    this.selected,
    required this.style,
    required this.onTap,
  });

  final String name;
  final String id;
  final bool? selected;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HintTarget(
      id: id,
      title: name,
      color: const Color(0xFFFFFFFF),
      child: Semantics(
        button: true,
        selected: selected == true ? true : null,
        label: name,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: HoverPop(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                name,
                textAlign: TextAlign.center,
                style: style.copyWith(
                  color: selected == false
                      ? const Color(0xFFA1A1AA)
                      : const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ZoneStep extends StatelessWidget {
  const _ZoneStep({
    required this.left,
    required this.extent,
    required this.label,
    required this.onTap,
  });

  final bool left;
  final double extent;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HintTarget(
      id: left ? 'zone-previous' : 'zone-next',
      title: label,
      color: const Color(0xFFFFFFFF),
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: HoverPop(
            child: SizedBox(
              width: extent,
              height: extent,
              child: CustomPaint(
                painter: ChevronMarkPainter(
                  left: left,
                  color: const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
