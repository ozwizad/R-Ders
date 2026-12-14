export interface RScript {
  name: string;
  code: string;
}

const PREFIX = 'rders-r-script-v1:';
const MAX_BYTES = 256 * 1024;

function checkName(name: string) {
  if (!/^.+\.r$/i.test(name) || name.length > 160 || /[\\/\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]/.test(name)) {
    throw new Error('Geçerli bir .R dosyası seçin.');
  }
}

function checkCode(code: string) {
  if (code.length > MAX_BYTES || new TextEncoder().encode(code).length > MAX_BYTES) {
    throw new Error('R dosyası en fazla 256 KB olabilir.');
  }
  if (!code.trim() || code.includes('\0')) throw new Error('Dosya boş veya geçerli bir metin içermiyor.');
}

export async function readRScript(file: File): Promise<RScript> {
  checkName(file.name);
  if (file.size > MAX_BYTES) throw new Error('R dosyası en fazla 256 KB olabilir.');
  const bytes = await file.arrayBuffer();
  let code: string;
  try {
    code = new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  } catch {
    throw new Error('Dosyayı UTF-8 olarak kaydedip yeniden seçin.');
  }
  checkCode(code);
  return { name: file.name, code };
}

// Her dosya ayrı anahtar kullanır. Başka sekmelerde eklenen kayıtlar korunur.
export function listRScripts(): string[] {
  const names: string[] = [];
  for (let i = 0; i < localStorage.length; i++) {
    const key = localStorage.key(i);
    if (key?.startsWith(PREFIX)) names.push(key.slice(PREFIX.length));
  }
  return names.sort((a, b) => a.localeCompare(b, 'tr'));
}

export function loadRScript(name: string): RScript {
  checkName(name);
  const code = localStorage.getItem(PREFIX + name);
  if (code === null) throw new Error('Dosya kaldırılmış. Listeyi yeniden açın.');
  checkCode(code);
  return { name, code };
}

export function saveRScript({ name, code }: RScript) {
  checkName(name);
  checkCode(code);
  if (localStorage.getItem(PREFIX + name) !== null) {
    throw new Error('Bu ad zaten kayıtlı. Farklı adla kaydedin veya eski kaydı kaldırın.');
  }
  localStorage.setItem(PREFIX + name, code);
}

export function removeRScript({ name, code }: RScript) {
  if (localStorage.getItem(PREFIX + name) !== code) throw new Error('Kayıt değişmiş. Listeyi yeniden açın.');
  localStorage.removeItem(PREFIX + name);
}
