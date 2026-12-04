import type { REngine } from './REngine';

/** K21: web ve masaüstünde tek motor WebR. */
export async function createEngine(): Promise<REngine> {
  const { WebREngine } = await import('./webr/WebREngine');
  return new WebREngine();
}

export function isTauri(): boolean {
  return typeof window !== 'undefined' && '__TAURI_INTERNALS__' in window;
}
