import { useState } from 'react';
import type { Assumption, AssumptionsBlock, PlotBlock, RError, TableBlock, TextBlock } from '../engine/types';
import { Button } from '../components/Button';
import { IconCheck, IconCopy, IconDownload, IconWarn } from '../components/Icons';
import { buildTableModel, formatNumber, formatP, modelToCsv, safeFileName } from '../lib/apa';
import { copyTableToClipboard, copyText } from '../lib/clipboard';
import { downloadBlob, downloadText } from '../lib/download';
import { isDarkNow, toast } from '../state/actions';
import { useStore } from '../state/store';
import { ApaTable } from './ApaTable';
import { plotToSvgString, svgToPngBlob } from './exportPlot';
import { PAL_SCREEN_DARK, PAL_SCREEN_LIGHT, ResponsivePlot } from './plots';

export function TableBlockView({ block, number, anchor, pTip = false }: { block: TableBlock; number: number; anchor: string; pTip?: boolean }) {
  const style = useStore((s) => s.outputStyle);
  const model = buildTableModel(block, number);
  const guard = async (fn: () => Promise<unknown> | unknown, ok: string) => { try { if ((await fn()) !== false) toast(ok, 'ok', 2500); } catch (e) { toast(`İşlem başarısız: ${e instanceof Error ? e.message : String(e)}`, 'error'); } };
  return (
    <figure id={anchor} className="output-block group relative m-0 rounded-md border border-transparent px-3 py-2 hover:border-line">
      <div className="block-actions absolute right-2 top-2 flex gap-1 rounded-md bg-panel/90 opacity-0 transition-none focus-within:opacity-100 group-hover:opacity-100">
        <Button onClick={() => void guard(() => copyTableToClipboard(model), 'Tablo panoya kopyalandı; Word\'e yapıştırabilirsiniz.')}><IconCopy />Word'e kopyala</Button>
        <Button onClick={() => void guard(() => downloadText(modelToCsv(model), `${safeFileName(block.title, 'tablo')}.csv`, 'text/csv', true), 'CSV indirildi.')}><IconDownload />CSV indir</Button>
      </div>
      <ApaTable model={model} style={style} interactive pTip={pTip} />
    </figure>
  );
}

export function PlotBlockView({ block, number, anchor }: { block: PlotBlock; number: number; anchor: string }) {
  useStore((s) => s.theme);
  const style = useStore((s) => s.outputStyle);
  const pal = isDarkNow() ? PAL_SCREEN_DARK : PAL_SCREEN_LIGHT;
  const name = safeFileName(block.title, 'grafik');
  const guard = async (fn: () => Promise<unknown>, ok: string) => { try { if ((await fn()) !== false) toast(ok, 'ok', 2500); } catch (e) { toast(`İşlem başarısız: ${e instanceof Error ? e.message : String(e)}`, 'error'); } };
  return (
    <figure id={anchor} className="output-block group relative m-0 rounded-md border border-transparent px-3 py-2 hover:border-line">
      <div className="block-actions absolute right-2 top-2 z-[1] flex gap-1 rounded-md bg-panel/90 opacity-0 focus-within:opacity-100 group-hover:opacity-100">
        <Button onClick={() => void guard(async () => downloadBlob(new Blob([await plotToSvgString(block, number, style)], { type: 'image/svg+xml' }), `${name}.svg`), 'SVG indirildi.')}><IconDownload />SVG indir</Button>
        <Button onClick={() => void guard(async () => downloadBlob(await svgToPngBlob(await plotToSvgString(block, number, style), 2), `${name}.png`), 'PNG indirildi.')}><IconDownload />PNG indir</Button>
      </div>
      {style === 'apa' && <figcaption className="apa-wrap mb-1"><div style={{ fontWeight: 'bold' }}>Şekil {number}</div><div style={{ fontStyle: 'italic' }}>{block.title}</div></figcaption>}
      <div className="overflow-x-auto"><ResponsivePlot block={block} pal={pal} number={number} titleMode={style === 'apa' ? 'none' : 'spss'} /></div>
    </figure>
  );
}

export function TextBlockView({ block }: { block: TextBlock }) {
  const [copied, setCopied] = useState(false);
  if (block.style === 'apa') {
    return (
      <div className="output-block relative rounded-md border border-accent/50 bg-accentsoft px-3 py-2.5">
        <div className="mb-1 flex items-center gap-2"><span className="rounded bg-accent px-1.5 py-0.5 text-[0.6875rem] font-bold tracking-wide text-accentfg">APA</span><span className="text-xs text-muted">Raporlama cümlesi</span>
          <span className="flex-1" />
          <Button className="!py-0.5 text-xs" aria-label="APA cümlesini kopyala" onClick={() => void copyText(block.text).then(() => { setCopied(true); setTimeout(() => setCopied(false), 1800); }).catch(() => toast('Kopyalanamadı.', 'error'))}>{copied ? <><IconCheck />Kopyalandı</> : <><IconCopy />Kopyala</>}</Button></div>
        <p className="m-0 font-apa text-base">{block.text}</p>
      </div>
    );
  }
  if (block.style === 'interpretation') {
    return (
      <div className="output-block rounded-md border border-line bg-panel2/60 px-3 py-2.5">
        <div className="mb-1 text-xs font-semibold uppercase tracking-wide text-muted">Yorum</div>
        <p className="m-0 text-sm">{block.text}</p>
      </div>
    );
  }
  if (block.style === 'console') return <pre className="output-block m-0 overflow-auto rounded-md border border-line bg-panel2/60 p-3 font-mono text-[0.8125rem] whitespace-pre-wrap">{block.text}</pre>;
  return <p className="output-block m-0 px-3 text-sm italic text-muted">{block.text}</p>;
}

function AssumptionRow({ a }: { a: Assumption }) {
  const stats = [a.statistic !== null && a.statistic !== undefined ? `istatistik = ${formatNumber(a.statistic, 3)}` : '', a.p !== null && a.p !== undefined ? `p ${formatP(a.p).startsWith('<') ? formatP(a.p) : `= ${formatP(a.p)}`}` : ''].filter(Boolean).join(', ');
  return (
    <li className="flex items-start gap-2 py-1.5">
      <span className={`mt-0.5 shrink-0 ${a.passed ? 'text-ok' : 'text-warn'}`} role="img" aria-label={a.passed ? 'Geçti' : 'Uyarı'}>{a.passed ? <IconCheck /> : <IconWarn />}</span>
      <span className="text-sm"><b className="font-medium">{a.name}</b>{stats && <span className="ml-2 text-muted tnum">({stats})</span>}<br /><span>{a.message}</span></span>
    </li>
  );
}
export function AssumptionsView({ block }: { block: AssumptionsBlock }) {
  return (
    <div className="output-block rounded-md border border-line px-3 py-2">
      <div className="mb-0.5 text-xs font-semibold uppercase tracking-wide text-muted">Varsayım kontrolleri</div>
      <ul className="m-0 list-none divide-y divide-line p-0">{block.items.map((a, i) => <AssumptionRow key={i} a={a} />)}</ul>
    </div>
  );
}

export function ErrorCard({ error }: { error: RError }) {
  return (
    <div role="alert" className="rounded-md border border-danger bg-dangersoft px-4 py-3">
      <div className="flex items-start gap-2"><span className="mt-0.5 text-danger"><IconWarn /></span>
        <div className="min-w-0 flex-1">
          <p className="m-0 text-sm font-semibold">Bu analiz çalıştırılamadı</p>
          <p className="mt-1 text-sm">{error.trMessage || error.message}</p>
          {error.fix && <div className="mt-2 text-sm"><span className="font-medium">Nasıl düzeltilir: </span><code className="rounded bg-panel px-1.5 py-0.5 font-mono text-[0.8125rem]">{error.fix}</code></div>}
          {error.trMessage && error.message !== error.trMessage && <details className="mt-2 text-xs text-muted"><summary className="cursor-pointer">Teknik ayrıntı ({error.code})</summary><pre className="m-0 mt-1 whitespace-pre-wrap font-mono">{error.message}</pre></details>}
        </div>
      </div>
    </div>
  );
}
