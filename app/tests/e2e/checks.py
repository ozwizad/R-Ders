"""Çıktı doğrulaması: DOM, .rders içindeki gerçek R sonucuyla (blocks) karşılaştırılır."""
import re

JS_ITEM = """
(el) => {
  const q = (s) => Array.from(el.querySelectorAll(s));
  const tables = q('table.apa-table').map(t => ({rows: +(t.dataset.totalRows || t.querySelectorAll('tbody tr').length), cols: t.querySelectorAll('thead tr:last-child th').length,
    text: t.innerText, cells: t.querySelectorAll('tbody td').length}));
  const plots = q('figure .overflow-x-auto svg').map(s => ({
    marks: s.querySelectorAll('rect, circle, path, polygon, polyline').length,
    html: s.outerHTML.length, bad: /NaN|undefined|Infinity/.test(s.outerHTML),
    box: (() => { const r = s.getBoundingClientRect(); return [r.width, r.height]; })()}));
  const own = (t) => q('div,span').filter(d => d.childElementCount === 0 && d.textContent.trim() === t).length;
  return {
    tables, plots,
    apa: own('Raporlama cümlesi'), yorum: own('Yorum'),
    assumptions: q('li').filter(li => li.closest('.output-block') && li.closest('.output-block').textContent.includes('Varsayım kontrolleri')).length,
    errorCard: q('[role="alert"]').length,
    warnings: q('ul[aria-label="Uyarılar"] li').length,
    text: el.innerText,
    headings: q('h3').length,
    console: q('pre.font-mono').length,
  };
}
"""


def redundant_group_cols(b):
    """apa.ts dropRedundantGroupColumns ile aynı kural: _group değerini tekrar eden metin sütunları gizlenir."""
    n = 0
    for c in b['columns']:
        if c.get('type') != 'text':
            continue
        seen, ok = False, True
        for row in b['rows']:
            v = row.get(c['key'])
            if v in (None, ''):
                continue
            if str(v) == str(row.get('_group', '')):
                seen = True
            else:
                ok = False
                break
        if ok and seen:
            n += 1
    return n


def check_item(item_loc, proj_item):
    """item_loc: son çıktı bölümü; proj_item: .rders'teki aynı öğe. Sorun listesi döner."""
    d = item_loc.evaluate(JS_ITEM)
    r = proj_item['result']
    pr = []
    if r.get('error'):
        pr.append(f"R hata döndürdü: {r['error'].get('code')} {r['error'].get('trMessage') or r['error'].get('message')}")
        return pr, d
    if d['errorCard']:
        pr.append('hata kartı görünüyor')
    blocks = r['blocks']
    tb = [b for b in blocks if b['type'] == 'table']
    pl = [b for b in blocks if b['type'] == 'plot']
    tx = [b for b in blocks if b['type'] == 'text']
    asm = [b for b in blocks if b['type'] == 'assumptions']
    if len(tb) != len(d['tables']):
        pr.append(f"tablo sayısı R={len(tb)} DOM={len(d['tables'])}")
    else:
        for b, t in zip(tb, d['tables']):
            if t['rows'] != len(b['rows']) or t['rows'] == 0:
                pr.append(f"tablo '{b.get('title')}' satır R={len(b['rows'])} DOM={t['rows']}")
            extra = 1 if any(row.get('_group') not in (None, '') for row in b['rows']) else 0
            ncols = len(b['columns']) - (redundant_group_cols(b) if extra else 0)
            if t['cols'] != ncols + extra:
                pr.append(f"tablo '{b.get('title')}' sütun R={len(b['columns'])}+{extra} DOM={t['cols']}")
            m = re.search(r'.{0,25}(NaN|undefined|\[object|Infinity|null).{0,25}', t['text'], re.S)
            if m:
                pr.append(f"tablo '{b.get('title')}' bozuk metin içeriyor: {m.group(0)!r}")
    if len(pl) != len(d['plots']):
        pr.append(f"grafik sayısı R={len(pl)} DOM={len(d['plots'])}")
    else:
        for b, p in zip(pl, d['plots']):
            if p['marks'] < (1 if b['kind'] == 'xy' else 3):
                pr.append(f"grafik '{b.get('title')}' ({b['kind']}) işaret sayısı {p['marks']}")
            if p['bad']:
                pr.append(f"grafik '{b.get('title')}' ({b['kind']}) NaN/undefined içeriyor")
            if p['box'][0] < 100 or p['box'][1] < 80:
                pr.append(f"grafik '{b.get('title')}' çok küçük {p['box']}")
    napa = sum(1 for b in tx if b.get('style') == 'apa')
    nyor = sum(1 for b in tx if b.get('style') == 'interpretation')
    if d['apa'] != napa:
        pr.append(f"APA kutusu R={napa} DOM={d['apa']}")
    if d['yorum'] != nyor:
        pr.append(f"Yorum kutusu R={nyor} DOM={d['yorum']}")
    if len(asm) and d['assumptions'] != sum(len(b['items']) for b in asm):
        pr.append(f"varsayım satırı R={sum(len(b['items']) for b in asm)} DOM={d['assumptions']}")
    if len(r.get('warnings') or []) != d['warnings']:
        pr.append(f"uyarı sayısı R={len(r.get('warnings') or [])} DOM={d['warnings']}")
    return pr, d
