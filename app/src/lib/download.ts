import { safeFileName } from './apa';
import { isTauri, tauriSave } from '../platform/tauri';

function cleanName(fileName: string): string {
  return safeFileName(fileName.replace(/\.[^.]+$/, ''), 'dosya') + (/\.[A-Za-z0-9]+$/.test(fileName) ? fileName.slice(fileName.lastIndexOf('.')) : '');
}

/** Dosyayı kaydeder. Web: Blob + a[download]. Masaüstü (Tauri): sistem "Kaydet" iletişim kutusu (WebView2'de
 *  blob indirmesine güvenilmez). Dönüş: kaydedildi mi (kullanıcı iptal ederse false). */
export async function downloadBlob(blob: Blob, fileName: string): Promise<boolean> {
  const name = cleanName(fileName);
  if (isTauri()) return (await tauriSave(blob, name)) !== null;
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = name;
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 2000);
  return true;
}

export function downloadText(text: string, fileName: string, mime = 'text/plain', bom = false): Promise<boolean> {
  return downloadBlob(new Blob([bom ? '﻿' : '', text], { type: `${mime};charset=utf-8` }), fileName);
}
