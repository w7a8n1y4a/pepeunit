import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/features/code/code_highlight.dart';
import 'package:pepeunit_client/features/code/code_syntax.dart';

void main() {
  test('dotenv colors entire values and preserves literal strings', () {
    for (final (value, kind) in [
      ('0', CodeKind.number),
      ('-1.25e+03', CodeKind.number),
      ('true', CodeKind.keyword),
      ('false', CodeKind.keyword),
      ('null', CodeKind.keyword),
      ('"true"', CodeKind.string),
      ('"42"', CodeKind.string),
      ('0012', CodeKind.string),
      ('3.5ms', CodeKind.string),
      ("""'{"k":1}'""", CodeKind.string),
      (r'"a\"b # value"', CodeKind.string),
      (r'${HOME}/$FILE#part=2', CodeKind.string),
      ('example==', CodeKind.string),
      ('value # still part of the value', CodeKind.string),
      ('"unfinished', CodeKind.string),
    ]) {
      final tokens = codeTokens('CONFIG=$value', CodeLanguage.dotenv).single;
      expect(tokens.map((token) => (token.text, token.kind)), [
        ('CONFIG', CodeKind.key),
        ('=', CodeKind.punct),
        (value, kind),
      ]);
    }
  });

  test('dotenv preserves whitespace, empty values and unfinished lines', () {
    const text = '  # note = 1\r\n\t_KEY2 \t=  false \r\nEMPTY=\n\nBAD KEY=x\n';
    final lines = codeTokens(text, CodeLanguage.dotenv);
    expect(
      lines.map((line) => line.map((t) => t.text).join()).join('\n'),
      text,
    );
    expect(lines[0].last.kind, CodeKind.comment);
    expect(lines[1].where((t) => t.kind != CodeKind.plain).map((t) => t.text), [
      '_KEY2',
      '=',
      'false',
    ]);
    expect(lines[2].last.kind, CodeKind.punct);
    expect(lines[3], isEmpty);
    expect(lines[4].single.kind, CodeKind.plain);
    expect(lines[5], isEmpty);
  });

  test('env and dotenv fences use the same colors as the editor', () {
    for (final word in ['env', 'dotenv', 'DOTENV']) {
      expect(codeLanguageOfFence(word), CodeLanguage.dotenv);
      final lines = codeTokens(
        '```$word\nKEY=false\n```',
        CodeLanguage.markdown,
      );
      expect(lines[1].map((t) => t.kind), [
        CodeKind.key,
        CodeKind.punct,
        CodeKind.keyword,
      ]);
    }
    expect(codeLanguageOfFence('ini'), CodeLanguage.toml);
  });
}
