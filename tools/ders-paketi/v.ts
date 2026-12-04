import { readFileSync } from 'node:fs';
import { validateLesson } from '/home/claude/rders/app/src/data/lesson.ts';
for (const f of process.argv.slice(2)) {
  const json = JSON.parse(readFileSync(f, 'utf8'));
  const total = json.items.flatMap((i: any) => i.steps.filter((s: any) => s.action)).length;
  try { const r = validateLesson(json); const acts = r.pack.items.flatMap((i: any) => i.steps.filter((s: any) => s.action)).length;
    console.log(f.split('/').pop(), `actions ${acts}/${total}`); r.warnings.forEach(w => console.log('   ', w)); }
  catch (e) { console.log('ERR', f, String(e)); }
}
