import type { EngineStatus, StatusCallback } from './types';

export class StatusBus {
  private cbs = new Set<StatusCallback>();
  current: EngineStatus = { state: 'idle' };
  on(cb: StatusCallback): () => void {
    this.cbs.add(cb);
    cb(this.current);
    return () => this.cbs.delete(cb);
  }
  emit(s: EngineStatus) {
    this.current = s;
    this.cbs.forEach((c) => c(s));
  }
}
