import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';

/** 关闭动画的时长，和 CSS 里 .overlay.closing 一致 */
const CLOSE_MS = 220;

type Close = (after?: () => void) => void;

interface DialogProps {
  title: string;
  children: ReactNode;
  onClose: () => void;
  /** 底部按钮；不传就只有「知道了」。传函数时可以拿到带关闭动画的 close */
  actions?: ReactNode | ((close: Close) => ReactNode);
}

export function Dialog({ title, children, onClose, actions }: DialogProps) {
  const [closing, setClosing] = useState(false);
  const latest = useRef(onClose);
  latest.current = onClose;

  // 先播放关闭动画，再真正关闭
  const close: Close = useCallback((after) => {
    setClosing(true);
    setTimeout(() => (after ?? latest.current)(), CLOSE_MS);
  }, []);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && close();
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [close]);

  return (
    <div className={`overlay${closing ? ' closing' : ''}`} onClick={() => close()}>
      <div className="dialog" role="dialog" aria-modal="true" aria-label={title} onClick={(e) => e.stopPropagation()}>
        <h2 className="dialog-title">{title}</h2>
        <div className="dialog-body">{children}</div>
        <div className="dialog-actions">
          {typeof actions === 'function'
            ? actions(close)
            : actions ?? (
                <button className="btn" onClick={() => close()}>
                  知道了
                </button>
              )}
        </div>
      </div>
    </div>
  );
}

interface ConfirmProps {
  title: string;
  children: ReactNode;
  confirmText: string;
  danger?: boolean;
  /** 确认按钮延迟几秒才能点，防止误触 */
  delaySeconds?: number;
  onConfirm: () => void;
  onCancel: () => void;
}

export function ConfirmDialog({ title, children, confirmText, danger, delaySeconds = 0, onConfirm, onCancel }: ConfirmProps) {
  const [left, setLeft] = useState(delaySeconds);
  useEffect(() => {
    if (left <= 0) return;
    const t = setTimeout(() => setLeft(left - 1), 1000);
    return () => clearTimeout(t);
  }, [left]);

  return (
    <Dialog
      title={title}
      onClose={onCancel}
      actions={(close) => (
        <>
          <button className="btn" onClick={() => close(onCancel)}>
            取消
          </button>
          <button className={danger ? 'btn btn-danger' : 'btn btn-primary'} disabled={left > 0} onClick={() => close(onConfirm)}>
            {left > 0 ? `${confirmText}（${left}）` : confirmText}
          </button>
        </>
      )}
    >
      {children}
    </Dialog>
  );
}
