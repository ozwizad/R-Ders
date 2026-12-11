// Çıktı kartının üstündeki tek satırlık sonuç: APA cümlesindeki TEK p değerinden okunur.
// Birden çok p varsa (ör. çok etkili modeller) ya da p yoksa özet gösterilmez; yanlış başlık göstermektense hiç göstermemek.
import type { Block } from '../engine/types';

/** Kart yalnızca ana hipotez testi olan analizlerde gösterilir (54 analizin APA cümleleri WebR'da tek tek incelendi, 2026-12-11).
 *  Hariç: explore (p Shapiro-Wilk normallik testidir), factor (Bartlett), ts_acf / ts_arima (artık testi) vb.: "anlamlı" yazmak yanıltır. */
export const P_CARD_ANALYSES: ReadonlySet<string> = new Set([
  'crosstabs', 'ttest_one', 'ttest_ind', 'ttest_paired', 'anova_oneway', 'glm_univariate', 'anova_rm', 'correlation', 'partial_cor',
  'linreg', 'logreg', 'ordreg', 'genlin', 'curvefit', 'manova', 'discrim', 'cancor',
  'np_one_sample', 'chisq_gof', 'binomial', 'runs', 'ks_one', 'np_two_independent', 'np_k_independent', 'np_two_related', 'np_k_related',
]);

export interface PSummary { pText: string; p: number; alpha: number; reject: boolean }

const P_RE = /\bp\s*([<>=≤≥])\s*(\d*\.\d+|\d+)/g;

export function summarizeP(blocks: Block[], alpha = 0.05): PSummary | null {
  const found: { rel: string; raw: string }[] = [];
  for (const b of blocks) {
    if (b.type !== 'text' || b.style !== 'apa') continue;
    for (const m of b.text.matchAll(P_RE)) found.push({ rel: m[1], raw: m[2] });
  }
  if (found.length !== 1) return null;
  const { rel, raw } = found[0];
  const p = parseFloat(raw.startsWith('.') ? `0${raw}` : raw);
  if (!Number.isFinite(p) || p < 0 || p > 1) return null;
  const shown = raw.startsWith('0.') ? raw.slice(1) : raw;
  const pText = `p ${rel} ${shown}`;
  const reject = rel === '<' || rel === '≤' ? p <= alpha : rel === '>' || rel === '≥' ? false : p < alpha;
  return { pText, p, alpha, reject };
}
