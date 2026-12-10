export interface Toast {
  id: number;
  text: string;
  kind: 'error' | 'info';
  /** 正在播放消失动画 */
  leaving?: boolean;
}

export function Toasts({ toasts }: { toasts: Toast[] }) {
  return (
    <div className="toasts" aria-live="polite">
      {toasts.map((t) => (
        <div key={t.id} className={`toast toast-${t.kind}${t.leaving ? ' leaving' : ''}`}>
          {t.text}
        </div>
      ))}
    </div>
  );
}
