import { createEngine } from '../../src/engine/factory';
import { sampleDataset } from '../../src/data/api';
import { generateRunCode } from '../../src/codegen';

declare global { interface Window { __t: unknown } }
const statuses: unknown[] = [];
window.__t = {
  async go() {
    const eng = await createEngine();
    eng.onStatus((s) => statuses.push(s));
    const t0 = performance.now();
    await eng.init();
    const tInit = performance.now() - t0;
    const ds = await sampleDataset();
    await eng.setData(ds);
    const t1 = performance.now();
    const r = await eng.runAnalysis('descriptives', { vars: ['final_notu', 'onceki_not'] });
    const tRun = performance.now() - t1;
    const code = generateRunCode('descriptives', { vars: ['final_notu'] }, ds);
    const rr = await eng.run(code);
    const bad = await eng.runAnalysis('nope', {});
    // iptal
    const t2 = performance.now();
    const p = eng.run('Sys.sleep(30); 1');
    await new Promise((res) => setTimeout(res, 800));
    await eng.cancel();
    const cancelled = await p;
    const tCancel = performance.now() - t2;
    const after = await eng.runAnalysis('descriptives', { vars: ['final_notu'] });
    return {
      isolated: self.crossOriginIsolated, tInit, tRun, tCancel,
      blocks: r.blocks.length, err: r.error ?? null,
      runAnalysis: !!rr.analysis, runErr: rr.error ?? null, badCode: bad.error?.code,
      cancelled: cancelled.error?.code, afterOk: after.blocks.length > 0 && !after.error,
      statuses: statuses.map((s) => (s as { state: string }).state),
    };
  },
};
(window as unknown as { __s: unknown[] }).__s = statuses;
let engP: Promise<import('../../src/engine/REngine').REngine> | null = null;
(window as unknown as { __probe: (c: string) => Promise<unknown> }).__probe = async (c) => {
  engP ??= createEngine().then(async (e) => { await e.init(); await e.setData(await sampleDataset()); return e; });
  const e = await engP;
  return await e.run(c);
};
