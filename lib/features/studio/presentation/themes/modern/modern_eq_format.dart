String _decimal(double value, int digits) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');

/// "64 Hz" or "1,2 kHz".
String modernHzLabel(double hz) => hz >= 1000
    ? '${_decimal(hz / 1000, hz % 1000 == 0 ? 0 : 1)} kHz'
    : '${hz.round()} Hz';

/// "+3,5 dB", "−1,0 dB" or "0,0 dB".
String modernDbLabel(double db) {
  final text = _decimal(db.abs(), 1);
  if (text == '0,0') return '0,0 dB';
  return '${db > 0 ? '+' : '−'}$text dB';
}

String modernQLabel(double q) => _decimal(q, 1);
