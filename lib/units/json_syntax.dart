final _space = RegExp(r'[ \t\r\n]*');
final _stringContent = RegExp(
  r'(?:[^"\\\x00-\x1f]|\\(?:["\\/bfnrt]|u[0-9A-Fa-f]{4}))*',
);
final _scalar = RegExp(
  r'(?:true|false|null|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)',
);

enum _Expected {
  value,
  firstMember,
  member,
  afterMember,
  firstItem,
  afterItem,
  end,
}

enum JsonSyntaxProblem {
  value,
  string,
  key,
  colon,
  objectSeparator,
  arraySeparator,
  trailingText,
}

/// Locates syntax errors independently of the runtime's JSON decoder.
({int offset, JsonSyntaxProblem problem})? jsonSyntaxIssue(String text) {
  var offset = 0;
  final pending = [_Expected.end, _Expected.value];

  void skipSpace() => offset = _space.matchAsPrefix(text, offset)!.end;

  bool take(String token) {
    if (!text.startsWith(token, offset)) return false;
    offset += token.length;
    return true;
  }

  bool readString() {
    if (!take('"')) return false;
    offset = _stringContent.matchAsPrefix(text, offset)!.end;
    return take('"');
  }

  while (pending.isNotEmpty) {
    final previousEnd = offset;
    skipSpace();
    switch (pending.removeLast()) {
      case _Expected.value:
        if (take('{')) {
          pending.add(_Expected.firstMember);
        } else if (take('[')) {
          pending.add(_Expected.firstItem);
        } else if (text.startsWith('"', offset)) {
          if (!readString()) {
            return (offset: offset, problem: JsonSyntaxProblem.string);
          }
        } else if (_scalar.matchAsPrefix(text, offset) case final scalar?) {
          offset = scalar.end;
        } else {
          return (offset: offset, problem: JsonSyntaxProblem.value);
        }
      case _Expected.firstMember:
        if (!take('}')) {
          pending.addAll([_Expected.afterMember, _Expected.member]);
        }
      case _Expected.member:
        if (!text.startsWith('"', offset)) {
          return (offset: offset, problem: JsonSyntaxProblem.key);
        }
        if (!readString()) {
          return (offset: offset, problem: JsonSyntaxProblem.string);
        }
        final keyEnd = offset;
        skipSpace();
        if (!take(':')) {
          return (offset: keyEnd - 1, problem: JsonSyntaxProblem.colon);
        }
        pending.add(_Expected.value);
      case _Expected.afterMember:
        if (take('}')) continue;
        if (!take(',')) {
          return (
            offset: previousEnd - 1,
            problem: JsonSyntaxProblem.objectSeparator,
          );
        }
        pending.addAll([_Expected.afterMember, _Expected.member]);
      case _Expected.firstItem:
        if (!take(']')) pending.addAll([_Expected.afterItem, _Expected.value]);
      case _Expected.afterItem:
        if (take(']')) continue;
        if (!take(',')) {
          return (
            offset: previousEnd - 1,
            problem: JsonSyntaxProblem.arraySeparator,
          );
        }
        pending.addAll([_Expected.afterItem, _Expected.value]);
      case _Expected.end:
        return offset == text.length
            ? null
            : (offset: offset, problem: JsonSyntaxProblem.trailingText);
    }
  }
  return null;
}
