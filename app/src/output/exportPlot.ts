import { createElement } from 'react';
import type { PlotBlock } from '../engine/types';
import { PAL_LIGHT, PlotSvg, plotSize } from './plots';

/** Grafiği bağımsız SVG metnine çevirir (React metni kaçışlar; elle dize birleştirme yok). */
export async function plotToSvgString(block: PlotBlock, number?: number): Promise<string> {
  const { renderToStaticMarkup } = await import('react-dom/server');
  const s = renderToStaticMarkup(createElement(PlotSvg, { block, pal: PAL_LIGHT, number }));
  const { w, h } = plotSize(block);
  return s.replace('width="100%"', `width="${w}" height="${h}"`);
}

/** SVG metninin kendi width/height değerinden (ya da viewBox'tan) boyutu okur. */
function svgDims(svg: string): { w: number; h: number } {
  const m = /<svg[^>]*\swidth="(\d+(?:\.\d+)?)"[^>]*\sheight="(\d+(?:\.\d+)?)"/.exec(svg);
  return m ? { w: Number(m[1]), h: Number(m[2]) } : { w: 640, h: 400 };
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
export const plotPixelSize = (block: PlotBlock) => { const { w, h } = plotSize(block); return { width: w, height: h }; };
