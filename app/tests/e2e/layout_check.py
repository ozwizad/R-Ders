#!/usr/bin/env python3
"""Yerleşim denetimi (R gerekmez): katalog diyalogları + ana ekran, 1366x768 ve 1920x1080, açık/koyu, 3 yazı boyutu.
Sayfa yatay taşması, diyalogun görünüm alanına sığması, Tamam düğmesinin görünür olması denetlenir."""
import sys, itertools, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from lib import *
from analyses import SPEC

ensure_server()
bad = []
with sync_playwright() as pw:
    for (w, h), dark, font in itertools.product([(1366, 768), (1920, 1080)], [False, True], ['small', 'medium', 'large']):
        s = Session(pw, w, h, dark=dark).goto()
        s.page.evaluate(f"localStorage.setItem('rders-font', JSON.stringify('{font}')); localStorage.setItem('rders-theme-pref', JSON.stringify('{'dark' if dark else 'light'}'))")
        s.page.reload(); s.sample(wait=False)
        tag = f'{w}x{h}-{"koyu" if dark else "acik"}-{font}'
        ov = s.page.evaluate('() => document.documentElement.scrollWidth - window.innerWidth')
        if ov > 0: bad.append(f'{tag}: ana ekran yatay taşma {ov}px')
        for aid in (SPEC if font == 'large' or (w, h) == (1366, 768) and font == 'medium' else ['linreg', 'anova_oneway']):
            dlg = s.open_analysis(aid)
            r = dlg.bounding_box()
            if r['x'] < -1 or r['y'] < -1 or r['x'] + r['width'] > w + 1 or r['y'] + r['height'] > h + 1: bad.append(f'{tag} {aid}: diyalog sığmıyor {r}')
            tm = s.page.get_by_role('button', name='Tamam', exact=True).bounding_box()
            if not tm or tm['y'] + tm['height'] > h: bad.append(f'{tag} {aid}: Tamam görünmüyor')
            over = dlg.evaluate("el => Array.from(el.querySelectorAll('*')).filter(e => e.scrollWidth > e.clientWidth + 2 && getComputedStyle(e).overflowX === 'visible' && e.children.length === 0 && e.textContent.trim()).length")
            if over: bad.append(f'{tag} {aid}: {over} öğede metin taşması')
            if aid in ('linreg',): s.shot(f'dlg-{tag}.png')
            s.page.keyboard.press('Escape')
        s.close()
print('\n'.join(bad) or 'yerleşim sorunu yok')
sys.exit(1 if bad else 0)
