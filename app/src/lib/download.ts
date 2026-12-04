import { safeFileName } from './apa';

export function downloadBlob(blob: Blob, fileName: string): void {
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = safeFileName(fileName.replace(/\.[^.]+$/, ''), 'dosya') + (/\.[A-Za-z0-9]+$/.test(fileName) ? fileName.slice(fileName.lastIndexOf('.')) : '');
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
}

export function downloadText(text: string, fileName: string, mime = 'text/plain', bom = false): void {
  downloadBlob(new Blob([bom ? '﻿' : '', text], { type: `${mime};charset=utf-8` }), fileName);
}
