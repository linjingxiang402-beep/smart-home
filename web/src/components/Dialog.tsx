import { useEffect, useState, type ReactNode } from 'react';

interface DialogProps {
  title: string;
  children: ReactNode;
  onClose: () => void;
  /** 底部按钮；不传就只有「关闭」 */
  actions?: ReactNode;
}

export function Dialog({ title, children, onClose, actions }: DialogProps) {
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [onClose]);

  return (
    <div className="overlay" onClick={onClose}>
      <div className="dialog" role="dialog" aria-modal="true" aria-label={title} onClick={(e) => e.stopPropagation()}>
        <h2 className="dialog-title">{title}</h2>
        <div className="dialog-body">{children}</div>
        <div className="dialog-actions">
          {actions ?? (
            <button className="btn" onClick={onClose}>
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
      actions={
        <>
          <button className="btn" onClick={onCancel}>
            取消
          </button>
          <button className={danger ? 'btn btn-danger' : 'btn btn-primary'} disabled={left > 0} onClick={onConfirm}>
            {left > 0 ? `${confirmText}（${left}）` : confirmText}
          </button>
        </>
      }
    >
      {children}
    </Dialog>
  );
}
