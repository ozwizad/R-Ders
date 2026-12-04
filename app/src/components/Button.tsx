import type { ButtonHTMLAttributes } from 'react';

type Variant = 'primary' | 'secondary' | 'ghost' | 'danger';
const base = 'inline-flex items-center justify-center gap-1.5 rounded-md border px-3 py-1.5 text-sm leading-tight disabled:opacity-50 disabled:pointer-events-none select-none';
const variants: Record<Variant, string> = {
  primary: 'bg-accent text-accentfg border-accent hover:brightness-95',
  secondary: 'bg-panel text-fg border-line hover:bg-panel2',
  ghost: 'bg-transparent text-fg border-transparent hover:bg-panel2',
  danger: 'bg-panel text-danger border-line hover:bg-dangersoft',
};
export function Button({ variant = 'secondary', className = '', ...p }: ButtonHTMLAttributes<HTMLButtonElement> & { variant?: Variant }) {
  return <button type="button" className={`${base} ${variants[variant]} ${className}`} {...p} />;
}
