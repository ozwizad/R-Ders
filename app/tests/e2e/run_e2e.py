#!/usr/bin/env python3
"""R-Ders uçtan uca testleri (gerçek WebR, Chromium). Kullanım: python3 tests/e2e/run_e2e.py [analizler|akislar] [-k ad]
Sonuç tablosu stdout'a ve tests/e2e/sonuc.json'a yazılır; hata varsa çıkış kodu 1."""
import json, os, sys, time, traceback
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from lib import *
from checks import check_item
from analyses import SPEC
import flows
import flows_qa  # noqa: F401  (QA regresyon akışları)
import flows_ui  # noqa: F401  (A+C arayüz akışları)

RESULTS = []
RESULTS_INFO = {}


def record(name, ok, problems, secs, extra=None):
    RESULTS.append(dict(name=name, ok=ok, problems=problems, secs=round(secs, 1), **(extra or {})))
    print(f"{'GEÇTİ' if ok else 'KALDI'}  {name:28s} {secs:5.1f}s  {'; '.join(problems)[:400]}", flush=True)


def run_analyses(pw, only=None):
    tall = bool(os.environ.get('RDERS_TALL'))  # görsel inceleme: yüksek pencere, her çıktı ayrı PNG
    s = Session(pw, width=1500, height=2600) if tall else Session(pw)
    s.goto()
    if tall:
        s.page.evaluate("localStorage.setItem('rders-sizes', JSON.stringify({left: 14, mid: 26}))"); s.page.reload()
    s.sample()
    for aid, spec in SPEC.items():
        if only and aid not in only:
            continue
        t0 = time.time(); problems = []
        err_before = len(s.errors)
        try:
            if tall and s.outputs().count():
                s.page.get_by_role('button', name='Temizle').click()
            dlg = s.open_analysis(aid)
            s.assign(dlg, aid, spec['slots'])
            s.set_options(dlg, aid, enum=spec.get('enum'), skip=spec.get('skip', ()), exclude=spec.get('exclude'), text=spec.get('text'))
            n = s.outputs().count()
            s.ok(dlg)
            s.wait_new_output(n)
            pj = s.project_json()
            item = s.outputs().last
            pr, d = check_item(item, pj['outputs'][-1])
            problems += pr
            if pj['outputs'][-1]['result'].get('saved'):
                pass
            s.page.mouse.wheel(0, 0)
            item.scroll_into_view_if_needed()
            if tall:
                item.screenshot(path=str(SHOTS / f'item-{aid}.png'))
            else:
                s.shot(f'a-{aid}.png')
            RESULTS_INFO[aid] = dict(tables=len(d['tables']), plots=len(d['plots']), apa=d['apa'], yorum=d['yorum'])
        except Exception as e:  # noqa
            problems.append('istisna: ' + ' '.join(str(e).split('\n')[:4])[:300])
            s.shot(f'a-{aid}-HATA.png')
            try:
                s.page.keyboard.press('Escape')
            except Exception:
                pass
        new_err = s.errors[err_before:]
        if new_err:
            problems.append('konsol: ' + ' | '.join(new_err)[:300])
        record(f'analiz:{aid}', not problems, problems, time.time() - t0, RESULTS_INFO.get(aid))
    s.close()


def main():
    args = sys.argv[1:]
    only = None
    if '-k' in args:
        i = args.index('-k'); only = args[i + 1].split(','); del args[i:i + 2]
    which = args[0] if args else 'hepsi'
    ensure_server()
    with sync_playwright() as pw:
        if which in ('hepsi', 'analizler'):
            run_analyses(pw, only)
        if which in ('hepsi', 'akislar'):
            for name, fn in flows.FLOWS:
                if only and name not in only:
                    continue
                t0 = time.time()
                try:
                    probs = fn(pw) or []
                except Exception as e:  # noqa
                    probs = ['istisna: ' + ' '.join(str(e).split(chr(10))[:5])[:400]]
                    traceback.print_exc()
                record(f'akış:{name}', not probs, probs, time.time() - t0)
    result_path = Path(os.environ.get('RDERS_RESULT', Path(__file__).with_name('sonuc.json')))
    result_path.write_text(json.dumps(RESULTS, ensure_ascii=False, indent=1), encoding='utf-8')
    bad = [r for r in RESULTS if not r['ok']]
    print(f"\n{len(RESULTS) - len(bad)}/{len(RESULTS)} geçti")
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    main()
