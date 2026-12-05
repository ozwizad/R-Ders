import { afterEach, describe, expect, it, vi } from 'vitest';
import { dismissToast, toast } from './actions';
import { getState, setState } from './store';

afterEach(() => { vi.useRealTimers(); setState({ toasts: [] }); });

describe('bildirimler', () => {
  it('aynı ileti birikmez, sayaç artar', () => {
    toast('Kopyalandı', 'ok'); toast('Kopyalandı', 'ok'); toast('Kopyalandı', 'ok');
    expect(getState().toasts).toHaveLength(1);
    expect(getState().toasts[0].count).toBe(3);
    toast('Başka', 'ok');
    expect(getState().toasts).toHaveLength(2);
    getState().toasts.forEach((t) => dismissToast(t.id));
  });
  it('3 sn sonra kaybolur; tekrar gelince süre yenilenir', () => {
    vi.useFakeTimers();
    toast('Merhaba', 'info');
    vi.advanceTimersByTime(2000); toast('Merhaba', 'info');
    vi.advanceTimersByTime(2000);
    expect(getState().toasts).toHaveLength(1);
    vi.advanceTimersByTime(1100);
    expect(getState().toasts).toHaveLength(0);
  });
});
