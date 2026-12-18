import 'dart:convert';

import 'dashboard.dart';
import 'dashboard_formula.dart';
import 'dashboard_units.dart';

/// Applies tile settings to chart data and leaves the fetched samples intact.
class DashboardChartTransforms {
  DashboardChartTransforms(
    DashboardValueTransform? x,
    DashboardValueTransform? y,
  ) : _x = _AxisTransform(x),
      _y = _AxisTransform(y);

  final _AxisTransform _x;
  final _AxisTransform _y;

  bool get convertsUnits => _x.targetUnit != null || _y.targetUnit != null;

  ({List<DashboardSeries> series, bool incompatibleUnits}) project(
    List<DashboardSeries> series, {
    required bool xy,
    DashboardUnits? units,
  }) {
    if (!_x.active && !_y.active) {
      return (series: series, incompatibleUnits: false);
    }
    final objectPairs =
        xy &&
        series.any(
          (source) =>
              source.dataType == 'object' ||
              source.points.any((point) => point.value is Map),
        );
    var incompatibleUnits = false;

    DashboardSeries projectSeries(DashboardSeries source, int index) {
      if (objectPairs &&
          source.dataType != 'object' &&
          !source.points.any((point) => point.value is Map)) {
        return source;
      }
      final axis = xy && !objectPairs && index == 1 ? _y : _x;
      final xUnit = objectPairs ? source.fieldUnits['x'] : source.unit;
      final x = axis.resolve(xUnit, units);
      final y = objectPairs ? _y.resolve(source.fieldUnits['y'], units) : null;
      final projectsFields = !objectPairs && x.usesFields;
      incompatibleUnits |=
          source.error == null && (x.unavailable || y?.unavailable == true);
      if (!axis.active && !(objectPairs && _y.active)) return source;

      Object? transform(Object? value) {
        if (objectPairs) {
          if (value is! Map) return value;
          return {
            ...value,
            if (axis.active)
              'x': x.evaluate(
                value['x'],
                source.fieldTypes['x'],
                fields: value,
              ),
            if (_y.active)
              'y': y!.evaluate(
                value['y'],
                source.fieldTypes['y'],
                fields: value,
              ),
          };
        }
        if (projectsFields) {
          final fields = _objectValue(value);
          return fields == null ? null : x.evaluate(null, null, fields: fields);
        }
        if (value is List && !xy && _acceptsArray(source)) {
          return [
            for (final item in value) x.evaluate(item, source.itemDataType),
          ];
        }
        return x.evaluate(value, source.dataType);
      }

      var min = x.conversion?.evaluate(source.min ?? double.nan);
      var max = x.conversion?.evaluate(source.max ?? double.nan);
      if (min != null && max != null && min > max) (min, max) = (max, min);
      return DashboardSeries(
        unitIoUuid: source.unitIoUuid,
        name: source.name,
        dataType: projectsFields ? 'number' : source.dataType,
        itemDataType: projectsFields ? null : source.itemDataType,
        unit: objectPairs ? source.unit : axis.targetUnit ?? source.unit,
        min: objectPairs ? source.min : min,
        max: objectPairs ? source.max : max,
        points: [
          for (final point in source.points)
            DashboardPoint(time: point.time, value: transform(point.value)),
        ],
        error: source.error,
        sampleCount: source.sampleCount,
        truncated: source.truncated,
        fixedUnit: !objectPairs && axis.targetUnit != null,
        fieldTypes: projectsFields ? const {} : source.fieldTypes,
        fieldUnits: projectsFields
            ? const {}
            : {
                ...source.fieldUnits,
                if (objectPairs) 'x': ?axis.targetUnit,
                if (objectPairs) 'y': ?_y.targetUnit,
              },
      );
    }

    final projected = [
      for (final (index, source) in series.indexed)
        projectSeries(source, index),
    ];
    return (series: projected, incompatibleUnits: incompatibleUnits);
  }
}

class _AxisTransform {
  _AxisTransform(DashboardValueTransform? value)
    : targetUnit = value?.unit,
      formula = value?.formula == null
          ? null
          : DashboardFormula.parse(value!.formula!);

  final String? targetUnit;
  final DashboardFormula? formula;

  bool get active => targetUnit != null || formula != null;

  _ResolvedTransform resolve(String? sourceUnit, DashboardUnits? units) {
    final target = targetUnit;
    final conversion = sourceUnit == null || target == null
        ? null
        : units?.conversion(sourceUnit, target);
    return _ResolvedTransform(
      formula: formula,
      conversion: conversion,
      unavailable: target != null && conversion == null,
    );
  }
}

class _ResolvedTransform {
  const _ResolvedTransform({
    this.formula,
    this.conversion,
    required this.unavailable,
  });

  final DashboardFormula? formula;
  final DashboardUnitConversion? conversion;
  final bool unavailable;

  bool get usesFields => formula?.usesFields == true;

  double? evaluate(Object? value, String? type, {Map? fields}) {
    final number = _number(value, type);
    if (formula case final expression?) {
      if (fields != null && expression.usesFields) {
        return expression.evaluateFields(fields, value: number);
      }
      return number == null ? null : expression.evaluate(number);
    }
    return number == null ? null : conversion?.evaluate(number);
  }

  num? _number(Object? value, String? type) {
    final numeric = _numericTypes.contains(type);
    if (type != null && !numeric && type != 'unknown' && type != 'any') {
      return null;
    }
    final number = switch (value) {
      final num number => number,
      final String string when numeric => num.tryParse(string),
      _ => null,
    };
    return number != null && number.isFinite ? number : null;
  }
}

const _numericTypes = {'int', 'float', 'number'};

Map? _objectValue(Object? value) {
  if (value is Map) return value;
  if (value is! String || !value.trimLeft().startsWith('{')) return null;
  try {
    final decoded = jsonDecode(value);
    return decoded is Map ? decoded : null;
  } on FormatException {
    return null;
  }
}

bool _acceptsArray(DashboardSeries source) =>
    (source.dataType == 'array' ||
        source.dataType == 'any' ||
        source.dataType == null) &&
    (source.itemDataType == null ||
        source.itemDataType == 'any' ||
        _numericTypes.contains(source.itemDataType));
