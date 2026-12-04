/** "Değişken hesapla" işlev listesi. Veri/ifade ayrıştırıcısının (src/data) desteklediği işlevlerle aynı olmalı. */
export interface FnDoc { name: string; sig: string; help: string; group: string }
export const FUNCTIONS: FnDoc[] = [
  { group: 'Aritmetik', name: 'abs', sig: 'abs(x)', help: 'Mutlak değer' },
  { group: 'Aritmetik', name: 'sqrt', sig: 'sqrt(x)', help: 'Karekök' },
  { group: 'Aritmetik', name: 'exp', sig: 'exp(x)', help: 'e üzeri x' },
  { group: 'Aritmetik', name: 'ln', sig: 'ln(x)', help: 'Doğal logaritma' },
  { group: 'Aritmetik', name: 'log10', sig: 'log10(x)', help: '10 tabanında logaritma' },
  { group: 'Aritmetik', name: 'round', sig: 'round(x, 1)', help: 'Yuvarlar (ikinci bağımsız değişken: ondalık sayısı)' },
  { group: 'Aritmetik', name: 'trunc', sig: 'trunc(x)', help: 'Ondalık kısmı atar' },
  { group: 'İstatistik (satır içi)', name: 'mean', sig: 'mean(a, b, c)', help: 'Değişkenlerin satır ortalaması' },
  { group: 'İstatistik (satır içi)', name: 'sum', sig: 'sum(a, b, c)', help: 'Satır toplamı' },
  { group: 'İstatistik (satır içi)', name: 'sd', sig: 'sd(a, b, c)', help: 'Satır standart sapması (en az 2 değişken)' },
  { group: 'İstatistik (satır içi)', name: 'min', sig: 'min(a, b)', help: 'En küçük' },
  { group: 'İstatistik (satır içi)', name: 'max', sig: 'max(a, b)', help: 'En büyük' },
  { group: 'Koşul', name: 'ifelse', sig: 'ifelse(koşul, evet, hayır)', help: 'Koşula göre değer seçer' },
  { group: 'Koşul', name: 'missing', sig: 'missing(x)', help: 'Değer eksikse 1, değilse 0' },
];
