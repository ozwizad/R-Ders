import * as Menubar from '@radix-ui/react-menubar';
import { useSyncExternalStore } from 'react';
import type { ReactNode } from 'react';
import { getState, useStore } from '../state/store';
import { clearSelectionCells } from '../state/gridActions';
import { addCase, addVariable, catalog, deleteSelection, exportData, newDataset, openDialog, openSample, redo, saveProject, undo, doFilter } from '../state/actions';
import { exportOutput } from '../export';
import { FILTER_VAR } from '../lib/ext';
import { IconChevron } from './Icons';

const content = 'z-50 min-w-[14rem] rounded-md border border-line bg-panel p-1 text-sm text-fg shadow-sm fade-in';
const itemCls = 'flex cursor-default select-none items-center gap-6 rounded px-3 py-1.5 outline-none data-[highlighted]:bg-accentsoft data-[highlighted]:text-accent data-[disabled]:opacity-45';

function Item({ children, onSelect, disabled, shortcut }: { children: ReactNode; onSelect?: () => void; disabled?: boolean; shortcut?: string }) {
  return (
    <Menubar.Item className={itemCls} disabled={disabled} onSelect={onSelect}>
      <span className="flex-1">{children}</span>
      {shortcut && <span className="text-xs text-muted">{shortcut}</span>}
    </Menubar.Item>
  );
}
/** Dar ekran (telefon): alt menü ana menünün üzerine biner; yoksa sola taşıp ekran dışında kalıyordu (QA 2026-12-10). */
const NARROW = '(max-width: 640px)';
export function useNarrow(): boolean {
  return useSyncExternalStore(
    (cb) => { const m = window.matchMedia(NARROW); m.addEventListener('change', cb); return () => m.removeEventListener('change', cb); },
    () => window.matchMedia(NARROW).matches,
    () => false,
  );
}
export const NARROW_SUB_STYLE = { marginLeft: 'calc(var(--radix-menubar-trigger-width) * -1 + 1.5rem)' } as const;

function Sub({ label, children, disabled }: { label: string; children: ReactNode; disabled?: boolean }) {
  const narrow = useNarrow();
  return (
    <Menubar.Sub>
      <Menubar.SubTrigger disabled={disabled} className={itemCls}>
        <span className="flex-1">{label}</span><IconChevron />
      </Menubar.SubTrigger>
      <Menubar.Portal><Menubar.SubContent className={content} alignOffset={-4} avoidCollisions={!narrow} style={narrow ? NARROW_SUB_STYLE : undefined}>{children}</Menubar.SubContent></Menubar.Portal>
    </Menubar.Sub>
  );
}
const Sep = () => <Menubar.Separator className="my-1 h-px bg-line" />;

export function openFilePicker() { document.getElementById('rders-file-input')?.click(); }

export function MenuBar() {
  const ds = useStore((s) => s.dataset);
  const canUndo = useStore((s) => s.undo.length > 0);
  const canRedo = useStore((s) => s.redo.length > 0);
  const hasOut = useStore((s) => s.outputs.length > 0);
  const has = !!ds;
  const hasLesson = useStore((s) => !!s.lesson);
  const filtered = !!ds?.variables.some((v) => v.name === FILTER_VAR);
  const trigger = 'rounded px-3 py-1.5 text-sm outline-none data-[highlighted]:bg-panel2 data-[state=open]:bg-accentsoft data-[state=open]:text-accent';
  const menu = (label: string, body: ReactNode) => (
    <Menubar.Menu>
      <Menubar.Trigger className={trigger}>{label}</Menubar.Trigger>
      <Menubar.Portal><Menubar.Content className={content} align="start" sideOffset={4}>{body}</Menubar.Content></Menubar.Portal>
    </Menubar.Menu>
  );
  const analysisItems = (ids: string[]) => ids.map((id) => (
    <Item key={id} disabled={!has} onSelect={() => openDialog({ kind: 'analysis', id })}>{catalog.analyses[id]?.title ?? id}…</Item>
  ));

  return (
    <Menubar.Root className="flex items-center gap-0.5" aria-label="Ana menü">
      {menu('Dosya', <>
        <Item onSelect={newDataset}>Yeni</Item>
        <Item onSelect={openFilePicker} shortcut="Ctrl+O">Aç… (.csv .xlsx .sav .rders)</Item>
        <Item onSelect={() => void openSample()}>Örnek veri</Item>
        <Item onSelect={() => openDialog({ kind: 'lessonlist' })}>Ders Paketleri…</Item>
        <Sep />
        <Item disabled={!has} onSelect={() => void saveProject()} shortcut="Ctrl+S">Kaydet (.rders)</Item>
        <Item disabled={!has} onSelect={() => void saveProject()}>Farklı kaydet…</Item>
        <Sep />
        <Item onSelect={() => openDialog({ kind: 'lessoneditor' })}>{hasLesson ? 'Ders Paketini Düzenle…' : 'Ders Paketi Oluştur…'}</Item>
        <Item disabled={!hasLesson} onSelect={() => openDialog({ kind: 'lessonprint' })}>Ders Paketini Yazdır / PDF…</Item>
        <Sep />
        <Sub label="Veriyi dışa aktar" disabled={!has}>
          <Item onSelect={() => void exportData('csv')}>CSV (.csv)</Item>
          <Item onSelect={() => void exportData('sav')}>SPSS (.sav)</Item>
        </Sub>
        <Sub label="Çıktıyı dışa aktar" disabled={!hasOut}>
          <Item onSelect={() => void exportOutput('docx')}>Word (.docx)</Item>
          <Item onSelect={() => void exportOutput('print')}>PDF / Yazdır…</Item>
          <Item onSelect={() => void exportOutput('html')}>HTML (.html)</Item>
        </Sub>
      </>)}
      {menu('Düzenle', <>
        <Item disabled={!canUndo} onSelect={undo} shortcut="Ctrl+Z">Geri al</Item>
        <Item disabled={!canRedo} onSelect={redo} shortcut="Ctrl+Y">Yinele</Item>
        <Sep />
        <Item disabled={!has} onSelect={() => addVariable()}>Değişken ekle</Item>
        <Item disabled={!has} onSelect={() => addCase()}>Gözlem ekle</Item>
        <Item disabled={!has} onSelect={() => (getState().sel?.kind === 'cell' ? clearSelectionCells() : deleteSelection())} shortcut="Del">Sil (hücreleri boşalt / seçili satır-sütun)</Item>
        <Sep />
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'find', replace: false })} shortcut="Ctrl+F">Bul…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'find', replace: true })} shortcut="Ctrl+H">Değiştir…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'gotocase' })} shortcut="Ctrl+G">Gözleme git…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'gotovar' })}>Değişkene git…</Item>
      </>)}
      {menu('Veri', <>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'sort' })}>Gözlemleri sırala…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'filter' })}>Gözlem seç / Filtre…</Item>
        {filtered && <Item onSelect={() => doFilter(null)}>Filtreyi kaldır</Item>}
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'random' })}>Rastgele örneklem…</Item>
        <Sep />
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'weight' })}>Olguları ağırlıklandır…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'split' })}>Dosyayı böl…</Item>
        <Sep />
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'restructure' })}>Yeniden yapılandır…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'aggregate' })}>Toplulaştır…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'transpose' })}>Devrik…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'duplicates' })}>Yinelenen olguları bul…</Item>
        <Sep />
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'defprops' })}>Değişken özelliklerini tanımla…</Item>
        <Item onSelect={() => openDialog({ kind: 'tableentry' })}>Tablodan veri gir…</Item>
      </>)}
      {menu('Dönüştür', <>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'compute' })}>Değişken hesapla…</Item>
        <Sub label="Yeniden kodla" disabled={!has}>
          <Item onSelect={() => openDialog({ kind: 'recode', same: true })}>Aynı değişkenlere…</Item>
          <Item onSelect={() => openDialog({ kind: 'recode', same: false })}>Farklı değişkenlere…</Item>
        </Sub>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'rank' })}>Olguları sırala…</Item>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'binning' })}>Görsel gruplama…</Item>
      </>)}
      {menu('Analiz', <>
        {catalog.menus.filter((m) => m.id !== 'grafik').map((m) => (
          <Sub key={m.id} label={m.label} disabled={!has}>{analysisItems(m.items)}</Sub>
        ))}
      </>)}
      {menu('Grafikler', <>
        <Item disabled={!has} onSelect={() => openDialog({ kind: 'chartbuilder' })}>Grafik Oluşturucu…</Item>
        <Sep />
        {analysisItems(catalog.menus.find((m) => m.id === 'grafik')?.items ?? [])}
      </>)}
      {menu('Yardım', <>
        <Item onSelect={() => openDialog({ kind: 'wizard' })}>Hangi testi seçmeliyim?</Item>
        <Item onSelect={() => openDialog({ kind: 'shortcuts' })}>Kısayollar</Item>
        <Sep />
        <Item onSelect={() => openDialog({ kind: 'about' })}>R-Ders hakkında</Item>
      </>)}
    </Menubar.Root>
  );
}
