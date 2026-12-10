import { useState, type FormEvent } from 'react';

interface Props {
  isMock: boolean;
  onLogin: (password: string, remember: boolean) => Promise<void>;
}

export function LoginScreen({ isMock, onLogin }: Props) {
  const [password, setPassword] = useState('');
  const [remember, setRemember] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await onLogin(password, remember);
    } catch (err) {
      setError(err instanceof Error ? err.message : '登录失败');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="login">
      <form className="login-card" onSubmit={submit}>
        <h1>我的家</h1>
        <label className="field">
          <span>密码</span>
          <input
            type="password"
            autoComplete="current-password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            autoFocus
          />
        </label>
        <label className="check">
          <input type="checkbox" checked={remember} onChange={(e) => setRemember(e.target.checked)} />
          <span>在这台设备上保持登录（中控屏请勾选）</span>
        </label>
        {error && <p className="login-error">{error}</p>}
        <button className="btn btn-primary btn-block" disabled={busy}>
          {busy ? '登录中…' : '登录'}
        </button>
        {isMock && <p className="hint">现在是模拟模式，输入任意密码即可登录。</p>}
      </form>
    </div>
  );
}
