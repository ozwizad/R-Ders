import type { Measure, VarType } from '../engine/types';
import { MEASURE_LABEL } from '../lib/measure';

const base = { width: 14, height: 14, viewBox: '0 0 16 16', fill: 'none', stroke: 'currentColor', strokeWidth: 1.4, strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true } as const;

/** SPSS'teki ölçek simgeleri: cetvel (ölçek), artan çubuklar (sıralı), daireler (nominal). */
export function MeasureIcon({ measure, type, title }: { measure: Measure; type?: VarType; title?: boolean }) {
  const label = `${MEASURE_LABEL[measure]}${type === 'string' ? ' (metin)' : ''}`;
  return (
    <span className="inline-flex shrink-0 text-muted" title={title === false ? undefined : label} role="img" aria-label={label}>
      {type === 'string' ? (
        <svg {...base}><path d="M2 12 5.5 3.5 9 12M3.4 9h4.2M11 6.5c1.2-.8 3 .1 3 1.7V12M14 10.2c-1.7.1-3 .5-3 1.6 0 1 1 1.2 1.6 1.2.9 0 1.4-.5 1.4-1.2" /></svg>
      ) : measure === 'scale' ? (
        <svg {...base}><path d="M2 10.5 10.5 2 14 5.5 5.5 14zM5 7.5l1.5 1.5M7 5.5 8.5 7M9 3.5 10.5 5" /></svg>
      ) : measure === 'ordinal' ? (
        <svg {...base}><path d="M3 13V9M8 13V6M13 13V3" strokeWidth={2.2} /></svg>
      ) : (
        <svg {...base}><circle cx="5.2" cy="6" r="2.6" /><circle cx="10.8" cy="6" r="2.6" /><circle cx="8" cy="10.5" r="2.6" /></svg>
      )}
    </span>
  );
}

const I = (d: React.ReactNode, size = 16) => (
  <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.8} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{d}</svg>
);
export const IconSun = () => I(<><circle cx="12" cy="12" r="4" /><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4" /></>);
export const IconMoon = () => I(<path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z" />);
export const IconClose = () => I(<path d="M6 6l12 12M18 6 6 18" />, 14);
export const IconArrowRight = () => I(<path d="M5 12h14M13 6l6 6-6 6" />);
export const IconArrowLeft = () => I(<path d="M19 12H5M11 6l-6 6 6 6" />);
export const IconEye = () => I(<><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z" /><circle cx="12" cy="12" r="3" /></>, 15);
export const IconEyeOff = () => I(<><path d="M3 3l18 18M10.6 5.1A10 10 0 0 1 12 5c6.4 0 10 7 10 7a17 17 0 0 1-3.2 4M6.5 6.5A17 17 0 0 0 2 12s3.6 7 10 7c1.6 0 3-.4 4.3-1M9.9 9.9a3 3 0 0 0 4.2 4.2" /></>, 15);
export const IconTrash = () => I(<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3" />, 15);
export const IconChevron = ({ open }: { open?: boolean }) => (
  <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true" style={{ transform: open ? 'rotate(90deg)' : undefined }} fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><path d="M4 2l4 4-4 4" /></svg>
);
export const IconWarn = () => I(<><path d="M12 3 2 20h20L12 3z" /><path d="M12 10v4M12 17.2v.1" /></>, 14);
export const IconCheck = () => I(<path d="M4 12.5 9.5 18 20 6.5" />, 14);
export const IconCopy = () => I(<><rect x="9" y="9" width="11" height="11" rx="2" /><path d="M5 15V6a2 2 0 0 1 2-2h9" /></>, 14);
export const IconDownload = () => I(<path d="M12 4v11M7 11l5 5 5-5M5 20h14" />, 14);
export const IconCode = () => I(<path d="M8 7l-5 5 5 5M16 7l5 5-5 5M14 4l-4 16" />, 15);
export const IconTable = () => I(<><rect x="3" y="4" width="18" height="16" rx="1" /><path d="M3 10h18M9 4v16" /></>, 15);

const big = { width: 22, height: 22, viewBox: '0 0 24 24', fill: 'none', stroke: 'currentColor', strokeWidth: 1.8, strokeLinecap: 'round', strokeLinejoin: 'round', 'aria-hidden': true } as const;
export const IconSearch = () => <svg {...base}><circle cx="7" cy="7" r="4.5" /><path d="m10.5 10.5 3.5 3.5" /></svg>;
export const IconMenuLines = () => <svg {...base}><path d="M2.5 4.5h11M2.5 8h11M2.5 11.5h11" /></svg>;
export const RailData = () => <svg {...big}><rect x="3" y="4" width="18" height="16" rx="2" /><path d="M3 10h18M9 4v16" /></svg>;
export const RailVars = () => <svg {...big}><path d="M4 6h16M4 12h16M4 18h10" /></svg>;
export const RailLesson = () => <svg {...big}><path d="M4 5h11a4 4 0 0 1 4 4v10H8a4 4 0 0 1-4-4z" /><path d="M8 9h7M8 13h5" /></svg>;
export const RailOutput = () => <svg {...big}><path d="M4 19V9M10 19V5M16 19v-7M22 19H2" /></svg>;
export const RailCode = () => <svg {...big}><path d="m8 7-5 5 5 5M16 7l5 5-5 5" /></svg>;
