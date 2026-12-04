import katalog from '../generated/katalog.json';
import type { Catalog } from '../engine/types';

export type WizardAnswers = Partial<{
  goal: 'describe' | 'compare' | 'relate' | 'predict' | 'scale';
  varType: 'scale' | 'categorical' | 'ordinal';
  groups: 'one' | 'two' | 'many';
  design: 'independent' | 'related';
  normal: 'yes' | 'no' | 'unknown';
  relateType: 'scale' | 'ordinal' | 'categorical';
  outcome: 'scale' | 'binary';
}>;

export interface WizardQuestion { key: keyof WizardAnswers; text: string; hint?: string; options: { value: string; label: string; hint?: string }[] }
export interface Recommendation { analysisId: string; why: string; alternatives: { analysisId: string; why: string }[]; warning?: string }
export type WizardStep = { question: WizardQuestion } | { result: Recommendation };

const Q = {
  goal: {
    key: 'goal', text: 'Ne yapmak istiyorsunuz?',
    options: [
      { value: 'describe', label: 'Verimi özetlemek (ortalama, yüzde, dağılım)' },
      { value: 'compare', label: 'Grupları ya da ölçümleri karşılaştırmak' },
      { value: 'relate', label: 'İki değişken arasındaki ilişkiye bakmak' },
      { value: 'predict', label: 'Bir değişkeni diğerleriyle tahmin etmek' },
      { value: 'scale', label: 'Bir ölçeğin (anketin) güvenirliğini ölçmek' },
    ],
  },
  varDescribe: {
    key: 'varType', text: 'Özetlemek istediğiniz değişken ne tür?',
    options: [
      { value: 'scale', label: 'Sayısal (not, boy, gelir...)', hint: 'Ortalama almak anlamlıdır' },
      { value: 'categorical', label: 'Kategorik (cinsiyet, bölüm...)', hint: 'Yüzde ve sayı verilir' },
    ],
  },
  varCompare: {
    key: 'varType', text: 'Karşılaştırmak istediğiniz sonuç değişkeni ne tür?',
    options: [
      { value: 'scale', label: 'Sayısal (not, süre, puan...)' },
      { value: 'ordinal', label: 'Sıralı (memnuniyet 1-5, sıralama...)' },
      { value: 'categorical', label: 'Kategorik (geçti/kaldı, bölüm...)' },
    ],
  },
  groups: {
    key: 'groups', text: 'Kaç grup ya da ölçüm karşılaştırılıyor?',
    options: [
      { value: 'one', label: 'Tek grup (bilinen bir değerle kıyas)' },
      { value: 'two', label: 'İki grup / iki ölçüm' },
      { value: 'many', label: 'Üç ya da daha fazla grup / ölçüm' },
    ],
  },
  design: {
    key: 'design', text: 'Gruplar birbirinden bağımsız mı?',
    options: [
      { value: 'independent', label: 'Bağımsız (farklı kişiler)', hint: 'Örn. kadınlar ve erkekler' },
      { value: 'related', label: 'İlişkili (aynı kişiler tekrar ölçüldü)', hint: 'Örn. ön test ve son test' },
    ],
  },
  normal: {
    key: 'normal', text: 'Veri yaklaşık normal dağılıyor mu?',
    options: [
      { value: 'yes', label: 'Evet (Shapiro-Wilk p > .05 ya da n büyük)' },
      { value: 'no', label: 'Hayır / küçük örneklem / aykırı değerler var' },
      { value: 'unknown', label: 'Bilmiyorum', hint: 'Önce Keşfet ile bakmanızı öneririz' },
    ],
  },
  relate: {
    key: 'relateType', text: 'İki değişken ne tür?',
    options: [
      { value: 'scale', label: 'İkisi de sayısal' },
      { value: 'ordinal', label: 'Sıralı ya da normal dağılmayan sayısal' },
      { value: 'categorical', label: 'İkisi de kategorik' },
    ],
  },
  outcome: {
    key: 'outcome', text: 'Tahmin etmek istediğiniz değişken ne tür?',
    options: [
      { value: 'scale', label: 'Sayısal (not, puan...)' },
      { value: 'binary', label: 'İki sonuçlu (geçti/kaldı, evet/hayır)' },
    ],
  },
} satisfies Record<string, WizardQuestion>;

const rec = (analysisId: string, why: string, alternatives: Recommendation['alternatives'] = [], warning?: string): WizardStep => ({
  result: { analysisId, why, alternatives, warning },
});

/** Cevaplara göre sıradaki soru ya da öneri. Saf fonksiyon (test edilir). */
export function wizardStep(a: WizardAnswers): WizardStep {
  if (!a.goal) return { question: Q.goal };
  switch (a.goal) {
    case 'scale':
      return rec('reliability', 'Anket maddelerinin birlikte tutarlı bir ölçek oluşturup oluşturmadığını Cronbach alfa ile gösterir.',
        [{ analysisId: 'factor', why: 'Maddelerin kaç boyuta ayrıldığını görmek için.' }]);
    case 'describe':
      if (!a.varType) return { question: Q.varDescribe };
      return a.varType === 'scale'
        ? rec('descriptives', 'Sayısal değişken için ortalama, standart sapma, en küçük ve en büyük değeri verir.',
          [{ analysisId: 'explore', why: 'Dağılımı, uç değerleri ve normalliği de görmek için.' }, { analysisId: 'graph_histogram', why: 'Dağılımı çizimle görmek için.' }])
        : rec('frequencies', 'Her kategorinin kaç kez görüldüğünü ve yüzdesini gösterir.',
          [{ analysisId: 'crosstabs', why: 'İki kategorik değişkeni birlikte özetlemek için.' }, { analysisId: 'graph_bar', why: 'Çubuk grafiğiyle göstermek için.' }]);
    case 'predict':
      if (!a.outcome) return { question: Q.outcome };
      return a.outcome === 'scale'
        ? rec('linreg', 'Sayısal bir sonucu bir ya da daha fazla değişkenle tahmin eder; katsayılar ve varsayım kontrolleri gelir.',
          [{ analysisId: 'correlation', why: 'Önce ilişkiye bakmak için.' }])
        : rec('logreg', 'İki sonuçlu bir değişkenin (örn. geçti/kaldı) olasılığını tahmin eder.',
          [{ analysisId: 'crosstabs', why: 'Tek bir kategorik açıklayıcı için basit bir başlangıç.' }]);
    case 'relate':
      if (!a.relateType) return { question: Q.relate };
      if (a.relateType === 'categorical') {
        return rec('crosstabs', 'İki kategorik değişkenin ilişkisini ki-kare testi ve Cramér V ile gösterir.', [{ analysisId: 'chisq_gof', why: 'Tek bir değişkenin dağılımını beklenenle kıyaslamak için.' }]);
      }
      return rec('correlation',
        a.relateType === 'scale' ? 'Pearson korelasyonu iki sayısal değişkenin doğrusal ilişkisini ölçer.' : 'Sıralı ya da normal olmayan veri için Spearman (sıra) korelasyonunu seçin.',
        [{ analysisId: 'partial_cor', why: 'Bir üçüncü değişkenin etkisini çıkarmak için.' }, { analysisId: 'graph_scatter', why: 'İlişkiyi dağılım grafiğiyle görmek için.' }]);
    case 'compare': {
      if (!a.varType) return { question: Q.varCompare };
      if (a.varType === 'categorical') {
        return rec('crosstabs', 'Kategorik sonuçlar gruplar arasında ki-kare testiyle karşılaştırılır.', [{ analysisId: 'chisq_gof', why: 'Tek değişkenin dağılımını beklenen oranlarla kıyaslamak için.' }]);
      }
      if (!a.groups) return { question: Q.groups };
      if (a.groups === 'one') {
        return a.varType === 'scale'
          ? rec('ttest_one', 'Grubun ortalamasını bilinen bir değerle karşılaştırır.', [{ analysisId: 'ks_one', why: 'Dağılımın normal olup olmadığına bakmak için.' }])
          : rec('binomial', 'Sıralı/ikili veride tek grubun oranını bilinen bir oranla karşılaştırır.', [{ analysisId: 'chisq_gof', why: 'Kategori dağılımını beklenenle kıyaslamak için.' }]);
      }
      if (!a.design) return { question: Q.design };
      let parametric = false;
      let unsure = false;
      if (a.varType === 'scale') {
        if (!a.normal) return { question: Q.normal };
        parametric = a.normal !== 'no';
        unsure = a.normal === 'unknown';
      }
      const warn = unsure ? 'Normallik varsayımını Keşfet ile kontrol edin; sağlanmıyorsa parametrik olmayan seçeneği kullanın.' : undefined;
      const table: Record<string, [string, string, string, string]> = {
        'two|independent': ['ttest_ind', 'İki bağımsız grubun ortalamasını karşılaştırır (Levene ve Welch dahil).', 'np_two_independent', 'Mann-Whitney U: normal dağılım varsayımı gerekmez.'],
        'two|related': ['ttest_paired', 'Aynı kişilerin iki ölçümünü karşılaştırır.', 'np_two_related', 'Wilcoxon: normal dağılım varsayımı gerekmez.'],
        'many|independent': ['anova_oneway', 'Üç ya da daha fazla bağımsız grubun ortalamasını karşılaştırır; post hoc testlerle hangi grupların farklı olduğunu gösterir.', 'np_k_independent', 'Kruskal-Wallis: normal dağılım varsayımı gerekmez.'],
        'many|related': ['anova_rm', 'Aynı kişilerin üç ya da daha fazla ölçümünü karşılaştırır.', 'np_k_related', 'Friedman: normal dağılım varsayımı gerekmez.'],
      };
      const [par, parWhy, np, npWhy] = table[`${a.groups}|${a.design}`];
      if (parametric) return rec(par, parWhy, [{ analysisId: np, why: npWhy }], warn);
      return rec(np, npWhy, [{ analysisId: par, why: parWhy }]);
    }
  }
}

export function recommendationTitle(id: string): string {
  return (katalog as unknown as Catalog).analyses[id]?.title ?? id;
}
