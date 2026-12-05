import { createElement } from 'react';
import type { PlotBlock } from '../engine/types';
import { PAL_LIGHT, PlotSvg, plotSize, type TitleMode } from './plots';

/** Dışa aktarma başlığı: SPSS = kalın ortalanmış başlık (görüntünün içinde); APA = "Şekil n" + italik başlık; none = başlıksız (Word'de yazı olarak eklenir). */
export type PlotExportStyle = TitleMode;

/** Grafiği bağımsız SVG metnine çevirir (React metni kaçışlar; elle dize birleştirme yok). Boyut: standart türlerde 720x450. */
export async function plotToSvgString(block: PlotBlock, number?: number, style: PlotExportStyle = 'spss'): Promise<string> {
  const { renderToStaticMarkup } = await import('react-dom/server');
  const s = renderToStaticMarkup(createElement(PlotSvg, { block, pal: PAL_LIGHT, number, titleMode: style }));
  const { w, h } = plotSize(block, { title: style, number });
  return s.replace('width="100%"', `width="${w}" height="${h}"`);
}

/** SVG metninin kendi width/height değerinden (ya da viewBox'tan) boyutu okur. */
function svgDims(svg: string): { w: number; h: number } {
  const m = /<svg[^>]*\swidth="(\d+(?:\.\d+)?)"[^>]*\sheight="(\d+(?:\.\d+)?)"/.exec(svg);
  return m ? { w: Number(m[1]), h: Number(m[2]) } : { w: 720, h: 450 };
}

export async function svgToPngBlob(svg: string, scale = 2): Promise<Blob> {
  const { w: W, h: H } = svgDims(svg);
  const url = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(svg)}`;
  const img = new Image();
  await new Promise<void>((res, rej) => { img.onload = () => res(); img.onerror = () => rej(new Error('Grafik görüntüye çevrilemedi.')); img.src = url; });
  const c = document.createElement('canvas'); c.width = W * scale; c.height = H * scale;
  const ctx = c.getContext('2d')!;
  ctx.fillStyle = '#fff'; ctx.fillRect(0, 0, c.width, c.height);
  ctx.drawImage(img, 0, 0, c.width, c.height);
  return new Promise((res, rej) => c.toBlob((b) => (b ? res(b) : rej(new Error('PNG üretilemedi.'))), 'image/png'));
}
export const plotPixelSize = (block: PlotBlock, style: PlotExportStyle = 'spss', number?: number) => { const { w, h } = plotSize(block, { title: style, number }); return { width: w, height: h }; };
