// Veri menüsü diyalogları: Olguları Ağırlıklandır, Dosyayı Böl, Yeniden Yapılandır, Toplulaştır, Devrik, Yinelenen Olgular.
import { useMemo, useState } from 'react';
import { Button } from '../components/Button';
import type { Dataset } from '../engine/types';
import { AGG_FNS, aggregateData, findDuplicates, transposeData, type AggFn, type AggSummary } from '../data/aggregate';
import { MAX_SPLIT_VARS, previewSplit, setSplit, setWeight, splitCode, weightCode } from '../data/prep';
import { restructureToLong, restructureToWide } from '../data/restructure';
import { validateVarName } from '../data/names';
import { getState, useStore } from '../state/store';
import { input, OpModal, TextField, useVars, VarChecks, VarSelect } from './dataui';

// ---------- Olguları Ağırlıklandır ----------
export function WeightDialog() {
  const all = useVars();
  const cur = useStore((s) => s.dataset)!.weightVar;
  const nums = all.filter((v) => v.type === 'numeric');
  const [on, setOn] = useState(!!cur);
  const [name, setName] = useState(cur ?? nums[0]?.name ?? '');
  return (
    <OpModal title="Olguları Ağırlıklandır" label="Olguları Ağırlıklandır" width={520} ready={!on || !!name}
      description="Tüm analizler seçilen değişkenin değeri kadar çoğaltılmış gözlemlerle çalışır (frekans tabloları, ki-kare tabloları için). Ağırlıklar tamsayıya yuvarlanır; eksik, 0 ve negatif ağırlıklı gözlemler analize girmez."
      build={(ds) => (on
        ? { dataset: setWeight(ds, name), code: weightCode(name), note: `"${name}" ağırlık değişkeni oldu (toplam N = ${Math.round(ds.rows.reduce((a, r) => { const j = ds.variables.findIndex((v) => v.name === name); const x = r[j]; return a + (typeof x === 'number' && x > 0 ? Math.round(x) : 0); }, 0))}).` }
        : { dataset: setWeight(ds, null), code: '# Ağırlıklandırma kapalı: analizler her gözlemi bir kez sayar', note: 'ağırlıklandırma kapatıldı.' })}>
      <label className="flex items-center gap-2 text-sm"><input type="radio" name="w" className="accent-[var(--accent)]" checked={!on} onChange={() => setOn(false)} />Olguları ağırlıklandırma</label>
      <label className="flex items-center gap-2 text-sm"><input type="radio" name="w" className="accent-[var(--accent)]" checked={on} onChange={() => setOn(true)} />Olguları şu değişkene göre ağırlıklandır:</label>
      <div className="pl-6"><VarSelect label="Frekans (ağırlık) değişkeni" vars={nums} value={name} onChange={(v) => { setName(v); setOn(true); }} /></div>
      {!nums.length && <p className="text-sm text-warn">Sayısal değişken yok.</p>}
    </OpModal>
  );
}

// ---------- Dosyayı Böl ----------
export function SplitDialog() {
  const ds = useStore((s) => s.dataset)!;
  const all = useVars();
  const cur = ds.splitBy;
  const [mode, setMode] = useState<'off' | 'compare' | 'organize'>(cur ? cur.mode : 'off');
  const [vars, setVars] = useState<string[]>(cur?.vars ?? []);
  const prev = useMemo(() => (mode !== 'off' && vars.length ? previewSplit(ds, vars) : null), [ds, mode, vars]);
  return (
    <OpModal title="Dosyayı Böl" label="Dosyayı Böl" width={640} ready={mode === 'off' || vars.length > 0}
      description="Analizler seçilen değişkenlerin her değer birleşimi için ayrı çalıştırılır. Bölme açıkken Veri Görünümü'nde bir uyarı çubuğu görünür."
      build={(d) => (mode === 'off'
        ? { dataset: setSplit(d, null), code: '# Dosya bölme kapalı', note: 'bölme kapatıldı.' }
        : { dataset: setSplit(d, { vars, mode }), code: splitCode(vars, mode), note: `${vars.join(', ')} değişkenine göre ${previewSplit(d, vars).groups.length} grup.` })}>
      <div role="radiogroup" aria-label="Bölme kipi" className="flex flex-col gap-1.5 text-sm">
        <label className="flex items-center gap-2"><input type="radio" name="sp" className="accent-[var(--accent)]" checked={mode === 'off'} onChange={() => setMode('off')} />Tüm olguları analiz et, grup oluşturma</label>
        <label className="flex items-center gap-2"><input type="radio" name="sp" className="accent-[var(--accent)]" checked={mode === 'compare'} onChange={() => setMode('compare')} />Grupları karşılaştır (aynı tablolar art arda)</label>
        <label className="flex items-center gap-2"><input type="radio" name="sp" className="accent-[var(--accent)]" checked={mode === 'organize'} onChange={() => setMode('organize')} />Çıktıyı gruplara göre düzenle (her grubun çıktısı bir arada)</label>
      </div>
      <VarChecks label="Grupları şu değişkenlere göre oluştur" vars={all} selected={vars} max={MAX_SPLIT_VARS} onChange={(v) => { setVars(v); if (mode === 'off' && v.length) setMode('organize'); }} height="h-36" />
      {prev && (
        <div className="rounded-md border border-line bg-panel2 p-2 text-sm" role="status">
          <div className="font-medium">{prev.groups.length}{prev.truncated ? '+' : ''} grup{prev.missing ? `; ${prev.missing} gözlem bölme değerinin eksik olması nedeniyle dışarıda kalır` : ''}</div>
          <ul className="mt-1 max-h-24 overflow-auto text-xs text-muted">{prev.groups.map((g) => <li key={g.label} className="tnum">{g.label} (n = {g.n})</li>)}</ul>
        </div>
      )}
    </OpModal>
  );
}

// ---------- Yeniden Yapılandır ----------
export function RestructureDialog() {
  const all = useVars();
  const [dir, setDir] = useState<'long' | 'wide'>('long');
  // geniş -> uzun
  const [vars, setVars] = useState<string[]>([]);
  const [idMode, setIdMode] = useState<'rowno' | 'variable'>('rowno');
  const [idVar, setIdVar] = useState('');
  const [idName, setIdName] = useState('kimlik');
  const [fixed, setFixed] = useState<string[]>([]);
  const [indexName, setIndexName] = useState('indeks');
  const [valueName, setValueName] = useState('deger');
  const [labels, setLabels] = useState<Record<string, string>>({});
  // uzun -> geniş
  const [idVars, setIdVars] = useState<string[]>([]);
  const [indexVar, setIndexVar] = useState('');
  const [valueVars, setValueVars] = useState<string[]>([]);
  const ds = useStore((s) => s.dataset)!;
  const nameErr = (n: string, others: string[]) => validateVarName(n, others);
  const longReady = vars.length >= 2 && (idMode === 'rowno' ? !nameErr(idName, []) : !!idVar) && !nameErr(indexName, [idName]) && !nameErr(valueName, [idName, indexName]);
  const wideReady = idVars.length >= 1 && !!indexVar && valueVars.length >= 1;
  return (
    <OpModal title="Yeniden Yapılandır" label="Yeniden Yapılandır" width={760} tall ready={dir === 'long' ? longReady : wideReady}
      description="Geniş biçim (her olgu bir satır, ölçümler ayrı sütunlar) ile uzun biçim (her ölçüm bir satır) arasında dönüştürür. Geri al ile döndürebilirsiniz."
      build={(d: Dataset) => (dir === 'long'
        ? restructureToLong(d, { vars, idMode, idVar: idMode === 'variable' ? idVar : undefined, idName, fixed, indexName, valueName, indexLabels: vars.map((v) => labels[v] ?? '') })
        : restructureToWide(d, { idVars, indexVar, valueVars }))}>
      <div role="radiogroup" aria-label="Yön" className="flex flex-col gap-1.5 text-sm">
        <label className="flex items-center gap-2"><input type="radio" name="dir" className="accent-[var(--accent)]" checked={dir === 'long'} onChange={() => setDir('long')} />Seçilen değişkenleri olgulara çevir (geniş → uzun)</label>
        <label className="flex items-center gap-2"><input type="radio" name="dir" className="accent-[var(--accent)]" checked={dir === 'wide'} onChange={() => setDir('wide')} />Olguları değişkenlere çevir (uzun → geniş)</label>
      </div>
      {dir === 'long' ? (
        <div className="grid gap-3 md:grid-cols-2">
          <VarChecks label="Tek sütuna yığılacak değişkenler (≥ 2, aynı tür)" vars={all} selected={vars} onChange={setVars} height="h-44" disabled={[...fixed, idVar]} />
          <div className="flex flex-col gap-2">
            <div role="radiogroup" aria-label="Kimlik" className="flex flex-col gap-1 text-sm">
              <span className="font-medium">Olgu kimliği</span>
              <label className="flex items-center gap-2"><input type="radio" name="idm" className="accent-[var(--accent)]" checked={idMode === 'rowno'} onChange={() => setIdMode('rowno')} />Satır numarasından yeni değişken</label>
              {idMode === 'rowno' && <div className="pl-6"><TextField label="Kimlik değişkeni adı" value={idName} onChange={setIdName} error={nameErr(idName, [])} /></div>}
              <label className="flex items-center gap-2"><input type="radio" name="idm" className="accent-[var(--accent)]" checked={idMode === 'variable'} onChange={() => { setIdMode('variable'); if (!idVar) setIdVar(all.find((v) => !vars.includes(v.name))?.name ?? ''); }} />Mevcut değişken:</label>
              {idMode === 'variable' && <div className="pl-6"><VarSelect label="Kimlik değişkeni" vars={all.filter((v) => !vars.includes(v.name))} value={idVar} onChange={setIdVar} /></div>}
            </div>
            <TextField label="İndeks değişkeni adı" value={indexName} onChange={setIndexName} error={nameErr(indexName, [idName])} />
            <TextField label="Değer değişkeni adı" value={valueName} onChange={setValueName} error={nameErr(valueName, [idName, indexName])} />
          </div>
          <div className="md:col-span-2"><VarChecks label="Her olgu için kopyalanacak (sabit) değişkenler" vars={all.filter((v) => !vars.includes(v.name) && v.name !== idVar)} selected={fixed} onChange={setFixed} height="h-24" /></div>
          {vars.length >= 2 && (
            <div className="md:col-span-2">
              <div className="mb-1 text-sm font-medium">İndeks değeri etiketleri (1, 2, … sırasıyla)</div>
              <div className="grid gap-1.5 sm:grid-cols-2">
                {vars.map((v, i) => (
                  <label key={v} className="flex items-center gap-2 text-sm"><span className="w-6 text-right text-muted tnum">{i + 1}</span>
                    <input aria-label={`${v} için etiket`} className={`${input} flex-1`} placeholder={ds.variables.find((x) => x.name === v)?.label || v} value={labels[v] ?? ''} onChange={(e) => setLabels({ ...labels, [v]: e.target.value })} /></label>
                ))}
              </div>
            </div>
          )}
        </div>
      ) : (
        <div className="grid gap-3 md:grid-cols-2">
          <VarChecks label="Olguyu tanımlayan kimlik değişkeni(leri)" vars={all} selected={idVars} onChange={setIdVars} height="h-44" disabled={[indexVar, ...valueVars]} />
          <div className="flex flex-col gap-3">
            <VarSelect label="İndeks değişkeni (yeni sütunların adını belirler)" vars={all.filter((v) => !idVars.includes(v.name) && !valueVars.includes(v.name))} value={indexVar} onChange={setIndexVar} none="— seçin —" />
            <VarChecks label="Sütunlara yayılacak değişkenler" vars={all} selected={valueVars} onChange={setValueVars} height="h-28" disabled={[...idVars, indexVar]} />
          </div>
          <p className="text-xs text-muted md:col-span-2">Yeni sütunlar "değişken_indeksdeğeri" adını alır. Seçilmeyen değişkenler yeni veride yer almaz. Aynı kimlik + indeks çiftine ait birden fazla gözlem varsa işlem durdurulur.</p>
        </div>
      )}
    </OpModal>
  );
}

// ---------- Toplulaştır ----------
export function AggregateDialog() {
  const all = useVars();
  const [breaks, setBreaks] = useState<string[]>([]);
  const [sources, setSources] = useState<string[]>([]);
  const [fn, setFn] = useState<AggFn>('mean');
  const [items, setItems] = useState<{ source: string; fn: AggFn; name?: string }[]>([]);
  const [target, setTarget] = useState<'add' | 'new'>('new');
  const [countName, setCountName] = useState('N_gozlem');
  const [useCount, setUseCount] = useState(true);
  const suffix = (f: AggFn) => (f === 'mean' ? 'ort' : f === 'sum' ? 'top' : f === 'median' ? 'ortanca' : f);
  const fnLabel = (f: AggFn) => AGG_FNS.find((x) => x.id === f)!.label;
  const summaries: AggSummary[] = items.map((it) => ({ source: it.source, fn: it.fn, name: it.name ?? `${it.source}_${suffix(it.fn)}` }));
  const add = () => {
    setItems([...items, ...sources.filter((s) => !items.some((i) => i.source === s && i.fn === fn)).map((s) => ({ source: s, fn }))]);
    setSources([]);
  };
  return (
    <OpModal title="Toplulaştır" label="Toplulaştır" width={760} tall ready={summaries.length > 0 || useCount}
      description="Gözlemleri kırılma değişkenlerine göre gruplar ve her grup için özet istatistikler hesaplar."
      build={(d) => aggregateData(d, { breaks, summaries, target, countName: useCount ? countName : undefined })}>
      <div className="grid gap-3 md:grid-cols-2">
        <VarChecks label="Kırılma (grup) değişkenleri" vars={all} selected={breaks} onChange={setBreaks} max={5} height="h-32" />
        <div className="flex flex-col gap-2">
          <VarChecks label="Özetlenecek değişkenler" vars={all} selected={sources} onChange={setSources} height="h-32" disabled={breaks} />
          <div className="flex items-center gap-2 text-sm">
            <select aria-label="Özet işlevi" value={fn} onChange={(e) => setFn(e.target.value as AggFn)} className={input}>{AGG_FNS.map((f) => <option key={f.id} value={f.id}>{f.label}</option>)}</select>
            <Button disabled={!sources.length} onClick={add}>Özet ekle</Button>
          </div>
        </div>
      </div>
      {items.length > 0 && (
        <div className="rounded-md border border-line p-2">
          <div className="mb-1 text-sm font-medium">Özetler ve yeni değişken adları</div>
          <ul className="flex flex-col gap-1.5">
            {summaries.map((s, i) => {
              const e = validateVarName(s.name);
              return (
                <li key={`${s.source}|${s.fn}`} className="flex items-center gap-2 text-sm">
                  <span className="w-44 shrink-0 truncate text-muted" title={`${s.source} · ${fnLabel(s.fn)}`}>{s.source} · {fnLabel(s.fn)}</span>
                  <input aria-label={`${s.source} ${fnLabel(s.fn)} yeni ad`} className={`${input} min-w-0 flex-1 ${e ? 'border-danger' : ''}`} value={s.name} onChange={(ev) => setItems(items.map((it, j) => (j === i ? { ...it, name: ev.target.value } : it)))} />
                  <Button variant="ghost" aria-label="Özeti sil" onClick={() => setItems(items.filter((_, j) => j !== i))}>Sil</Button>
                </li>
              );
            })}
          </ul>
        </div>
      )}
      <label className="flex items-center gap-2 text-sm"><input type="checkbox" className="accent-[var(--accent)]" checked={useCount} onChange={(e) => setUseCount(e.target.checked)} />Gruptaki gözlem sayısını ekle:
        <input aria-label="Gözlem sayısı değişkeni adı" className={`${input} w-40`} value={countName} onChange={(e) => setCountName(e.target.value)} disabled={!useCount} /></label>
      <div role="radiogroup" aria-label="Hedef" className="flex flex-col gap-1.5 text-sm">
        <label className="flex items-center gap-2"><input type="radio" name="agt" className="accent-[var(--accent)]" checked={target === 'add'} onChange={() => setTarget('add')} />Özetleri mevcut veriye değişken olarak ekle</label>
        <label className="flex items-center gap-2"><input type="radio" name="agt" className="accent-[var(--accent)]" checked={target === 'new'} onChange={() => setTarget('new')} />Yalnızca özetlerden oluşan yeni bir veri kümesiyle değiştir (Geri al ile döner)</label>
      </div>
    </OpModal>
  );
}

// ---------- Devrik ----------
export function TransposeDialog() {
  const all = useVars();
  const [vars, setVars] = useState<string[]>([]);
  const [nameVar, setNameVar] = useState('');
  const [labelName, setLabelName] = useState('degisken_adi');
  return (
    <OpModal title="Devrik" label="Devrik" width={600} ready={vars.length > 0 && !validateVarName(labelName)}
      description="Seçilen değişkenler satır, gözlemler sütun olur. Gözlem sayısı en fazla 5.000 olabilir; değer etiketleri taşınmaz."
      build={(d) => transposeData(d, { vars, nameVar: nameVar || undefined, labelName })}>
      <VarChecks label="Devriği alınacak değişkenler (hepsi aynı tür)" vars={all} selected={vars} onChange={setVars} height="h-44" disabled={[nameVar]} />
      <VarSelect label="Yeni sütun adları için değişken (isteğe bağlı)" vars={all.filter((v) => !vars.includes(v.name))} value={nameVar} onChange={setNameVar} none="V1, V2, … (varsayılan)" />
      <TextField label="Özgün değişken adlarının yazılacağı sütun" value={labelName} onChange={setLabelName} error={validateVarName(labelName)} width="w-60" />
    </OpModal>
  );
}

// ---------- Yinelenen olguları bul ----------
export function DuplicatesDialog() {
  const all = useVars();
  const [vars, setVars] = useState<string[]>([]);
  const [primary, setPrimary] = useState<'first' | 'last'>('first');
  const [indicator, setIndicator] = useState('Birincil');
  const [useSeq, setUseSeq] = useState(false);
  const [seq, setSeq] = useState('EslesmeSirasi');
  const existing = getState().dataset?.variables.map((v) => v.name) ?? [];
  const e1 = validateVarName(indicator, existing);
  const e2 = useSeq ? validateVarName(seq, [...existing, indicator]) : null;
  return (
    <OpModal title="Yinelenen Olguları Bul" label="Yinelenen Olgular" width={600} ready={vars.length > 0 && !e1 && !e2}
      description="Eşleşme değişkenlerinin hepsi aynı olan gözlemler yinelenen sayılır (eksik değerler birbiriyle eşleşir). Her kümeden bir olgu 'birincil' olur."
      build={(d) => findDuplicates(d, { vars, primary, indicatorName: indicator, sequenceName: useSeq ? seq : undefined })}>
      <VarChecks label="Eşleşme değişkenleri" vars={all} selected={vars} onChange={setVars} height="h-40" />
      <div role="radiogroup" aria-label="Birincil olgu" className="flex flex-col gap-1.5 text-sm">
        <label className="flex items-center gap-2"><input type="radio" name="pr" className="accent-[var(--accent)]" checked={primary === 'first'} onChange={() => setPrimary('first')} />Her kümenin ilk olgusu birincil</label>
        <label className="flex items-center gap-2"><input type="radio" name="pr" className="accent-[var(--accent)]" checked={primary === 'last'} onChange={() => setPrimary('last')} />Her kümenin son olgusu birincil</label>
      </div>
      <TextField label="Birincil olgu göstergesi değişkeni (1 = birincil, 0 = yinelenen)" value={indicator} onChange={setIndicator} error={e1} width="w-60" />
      <label className="flex items-center gap-2 text-sm"><input type="checkbox" className="accent-[var(--accent)]" checked={useSeq} onChange={(e) => setUseSeq(e.target.checked)} />Eşleşme sırası değişkeni ekle:
        <input aria-label="Eşleşme sırası adı" className={`${input} w-44 ${e2 ? 'border-danger' : ''}`} value={seq} onChange={(e) => setSeq(e.target.value)} disabled={!useSeq} /></label>
    </OpModal>
  );
}
