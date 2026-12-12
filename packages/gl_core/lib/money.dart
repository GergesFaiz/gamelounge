/// An amount of Egyptian pounds held as whole piasters (1 EGP = 100 piasters). Never a double.
class Money implements Comparable<Money> {
  const Money(this.piasters);

  static const zero = Money(0);

  final int piasters;

  /// The API sends EGP as a JSON number with at most two decimals.
  factory Money.fromJson(num egp) => Money((egp * 100).round());

  num toJson() => piasters % 100 == 0 ? piasters ~/ 100 : piasters / 100;

  Money operator +(Money o) => Money(piasters + o.piasters);
  Money operator -(Money o) => Money(piasters - o.piasters);
  bool operator <(Money o) => piasters < o.piasters;
  bool operator <=(Money o) => piasters <= o.piasters;
  bool operator >(Money o) => piasters > o.piasters;
  bool operator >=(Money o) => piasters >= o.piasters;

  bool get isZero => piasters == 0;
  bool get isNegative => piasters < 0;

  /// `35.50 EGP` for `en`, `٣٥٫٥٠ ج.م` for `ar` (Arabic-Indic digits and separators).
  String format(String languageCode) {
    final ar = languageCode == 'ar';
    final abs = piasters.abs();
    final pounds = (abs ~/ 100).toString();
    final grouped = StringBuffer();
    for (var i = 0; i < pounds.length; i++) {
      if (i > 0 && (pounds.length - i) % 3 == 0) grouped.write(ar ? '٬' : ',');
      grouped.write(pounds[i]);
    }
    final number = '$grouped${ar ? '٫' : '.'}${(abs % 100).toString().padLeft(2, '0')}';
    final sign = piasters < 0 ? '-' : '';
    return ar ? '$sign${_toArabicIndic(number)} ج.م' : '$sign$number EGP';
  }

  static String _toArabicIndic(String s) =>
      String.fromCharCodes(s.codeUnits.map((c) => c >= 0x30 && c <= 0x39 ? 0x0660 + c - 0x30 : c));

  @override
  int compareTo(Money other) => piasters.compareTo(other.piasters);

  @override
  bool operator ==(Object other) => other is Money && other.piasters == piasters;

  @override
  int get hashCode => piasters.hashCode;

  @override
  String toString() => format('en');
}
