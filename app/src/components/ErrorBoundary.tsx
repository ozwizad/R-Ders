import { Component, type ErrorInfo, type ReactNode } from 'react';

interface Props { children: ReactNode; fallback?: ReactNode | ((reset: () => void) => ReactNode); label?: string; resetKey?: unknown }
interface St { failed: boolean }

/** Bir bileşenin çizim hatası tüm arayüzü beyaz ekrana çevirmesin: yerine sade Türkçe bir uyarı gösterilir. */
export class ErrorBoundary extends Component<Props, St> {
  state: St = { failed: false };
  static getDerivedStateFromError(): St { return { failed: true }; }
  componentDidCatch(e: unknown, info: ErrorInfo) { console.warn('[R-Ders] çizim hatası yakalandı', e, info.componentStack); }
  componentDidUpdate(prev: Props) { if (this.state.failed && prev.resetKey !== this.props.resetKey) this.setState({ failed: false }); }
  reset = () => this.setState({ failed: false });
  render() {
    if (!this.state.failed) return this.props.children;
    const f = this.props.fallback;
    if (typeof f === 'function') return f(this.reset);
    if (f !== undefined) return f;
    return (
      <div role="alert" className="rounded-md border border-warn bg-warnsoft px-3 py-2 text-sm">
        {this.props.label ?? 'Bu bölüm gösterilemedi.'} Diğer sonuçlar etkilenmedi.
        <button type="button" className="ml-2 text-accent underline" onClick={this.reset}>Yeniden dene</button>
      </div>
    );
  }
}

export function AppCrash() {
  return (
    <div role="alert" className="mx-auto mt-24 max-w-md rounded-lg border border-line bg-panel p-6 text-center">
      <h1 className="m-0 text-lg font-semibold">Beklenmedik bir sorun oluştu</h1>
      <p className="mt-2 text-sm text-muted">Verileriniz bu bilgisayarda duruyor; kaydetmediyseniz sayfayı yenilemeden önce Dosya &gt; Kaydet’i deneyin. Sorun sürerse sayfayı yenileyin.</p>
      <button type="button" className="mt-4 rounded-md border border-accent bg-accent px-4 py-2 text-sm font-medium text-accentfg" onClick={() => location.reload()}>Sayfayı yenile</button>
    </div>
  );
}
