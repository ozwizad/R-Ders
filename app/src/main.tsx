import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import './index.css';
import App from './App';
import { isTauri } from './platform/tauri';
import { AppCrash, ErrorBoundary } from './components/ErrorBoundary';

// Temayı ilk boyamadan önce uygula (yanıp sönmeyi önler).
try {
  const pref = JSON.parse(localStorage.getItem('rders-theme-pref') ?? '"system"') as string;
  const dark = pref === 'dark' || (pref === 'system' && window.matchMedia('(prefers-color-scheme: dark)').matches);
  document.documentElement.classList.toggle('dark', dark);
  document.documentElement.dataset.font = JSON.parse(localStorage.getItem('rders-font') ?? '"medium"') as string;
} catch { /* depolama yok */ }

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <ErrorBoundary fallback={<AppCrash />}><App /></ErrorBoundary>
  </StrictMode>,
);

// K10: WebR varlıkları için service worker (public/sw.js veri/motor ajanının sorumluluğunda).
// Masaüstünde (Tauri) tüm varlıklar zaten uygulama paketinde; service worker gereksiz ve özel protokolde riskli.
if ('serviceWorker' in navigator && import.meta.env.PROD && !isTauri() && !document.querySelector('meta[name="rders:no-sw"]')) {
  window.addEventListener('load', () => {
    navigator.serviceWorker.register(`${import.meta.env.BASE_URL}sw.js`).catch(() => undefined);
  });
}
