import type { AnalysisOptions, AnalysisResult, Dataset, EngineStatus, RResult } from '../types';

export type WorkerRequest =
  | { id: number; type: 'init'; base: string }
  | { id: number; type: 'setData'; ds: Dataset }
  | { id: number; type: 'runAnalysis'; analysisId: string; opts: AnalysisOptions }
  | { id: number; type: 'run'; code: string }
  | { id: number; type: 'dispose' };

export type WorkerValue = AnalysisResult | RResult | undefined;

export type WorkerResponse =
  | { kind: 'status'; status: EngineStatus }
  | { kind: 'result'; id: number; ok: true; value?: WorkerValue }
  | { kind: 'result'; id: number; ok: false; message: string };
