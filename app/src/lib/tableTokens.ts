/** SPSS tarzı tablo renkleri: index.css'teki --t-* değişkenleriyle BİREBİR aynı (tableTokens.test.ts doğrular + WCAG AA). */
export const TABLE_LIGHT = {
  head: '#EEF1F5', headFg: '#2B3037', cell: '#FFFFFF', cellFg: '#22262B', line: '#D5DAE1', frame: '#AEB6C1',
} as const;
export const TABLE_DARK = {
  head: '#343A41', headFg: '#E3E1DC', cell: '#1F2327', cellFg: '#E3E1DC', line: '#434A52', frame: '#5B646E',
} as const;
