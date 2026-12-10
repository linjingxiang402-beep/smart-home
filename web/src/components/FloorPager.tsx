import { useEffect, useRef, useState, type CSSProperties, type ReactNode, type TouchEvent } from 'react';
import type { FloorId } from '../../../shared/types';

interface Page {
  floor: FloorId;
  /** idle：正常显示；enter / exit：切换动画中 */
  kind: 'idle' | 'enter' | 'exit';
  dir?: 'next' | 'prev';
  /** 松手时页面已经被拖动的距离，动画从这里接着走 */
  from?: number;
}

interface Props {
  order: FloorId[];
  current: FloorId;
  onChange: (floor: FloorId) => void;
  render: (floor: FloorId) => ReactNode;
}

/** 和 CSS 里 .page.enter / .page.exit 的动画时长一致 */
const ANIM_MS = 480;

/**
 * 楼层翻页：
 * - 切换楼层时，旧页面和新页面一起左右滑动（像 iPhone 的翻页）
 * - 手机上可以用手指左右划来换楼层，页面跟着手指走，松手后自己滑到位
 */
export function FloorPager({ order, current, onChange, render }: Props) {
  const [pages, setPages] = useState<Page[]>([{ floor: current, kind: 'idle' }]);
  const [drag, setDrag] = useState<{ x: number; active: boolean }>({ x: 0, active: false });
  const shown = useRef(current);
  const dragX = useRef(0);

  // 楼层变化 → 播放切换动画
  useEffect(() => {
    const prev = shown.current;
    if (current === prev) return;
    shown.current = current;
    const dir = order.indexOf(current) > order.indexOf(prev) ? 'next' : 'prev';
    const from = dragX.current;
    dragX.current = 0;
    setDrag({ x: 0, active: false });
    setPages([
      { floor: prev, kind: 'exit', dir, from },
      { floor: current, kind: 'enter', dir, from },
    ]);
    const t = setTimeout(() => setPages([{ floor: current, kind: 'idle' }]), ANIM_MS + 40);
    return () => clearTimeout(t);
  }, [current, order]);

  // ---------- 手指左右划 ----------
  const touch = useRef<{ x: number; y: number; t: number; lock: 'h' | 'v' | null } | null>(null);
  const suppressClick = useRef(false);
  const width = useRef(1);

  const onTouchStart = (e: TouchEvent) => {
    if (e.touches.length !== 1 || pages.length > 1) return;
    const p = e.touches[0];
    touch.current = { x: p.clientX, y: p.clientY, t: Date.now(), lock: null };
    width.current = (e.currentTarget as HTMLElement).clientWidth || 1;
  };

  const onTouchMove = (e: TouchEvent) => {
    const s = touch.current;
    if (!s) return;
    const p = e.touches[0];
    const dx = p.clientX - s.x;
    const dy = p.clientY - s.y;
    if (!s.lock) {
      if (Math.abs(dx) < 10 && Math.abs(dy) < 10) return;
      s.lock = Math.abs(dx) > Math.abs(dy) * 1.2 ? 'h' : 'v';
    }
    if (s.lock !== 'h') return;
    const i = order.indexOf(current);
    // 第一层再往右、最后一层再往左时，像橡皮筋一样只能拉动一点
    const atEdge = (dx > 0 && i === 0) || (dx < 0 && i === order.length - 1);
    const x = atEdge ? dx * 0.25 : dx;
    dragX.current = x;
    setDrag({ x, active: true });
  };

  const onTouchEnd = () => {
    const s = touch.current;
    touch.current = null;
    if (!s || s.lock !== 'h') return;
    suppressClick.current = true;
    setTimeout(() => (suppressClick.current = false), 60);

    const x = dragX.current;
    const speed = Math.abs(x) / Math.max(1, Date.now() - s.t); // 像素 / 毫秒
    const i = order.indexOf(current);
    const passed = Math.abs(x) > width.current * 0.22 || (speed > 0.45 && Math.abs(x) > 30);
    const next = x < 0 ? i + 1 : i - 1;
    if (passed && next >= 0 && next < order.length) {
      onChange(order[next]); // 动画从当前拖动的位置接着走
    } else {
      dragX.current = 0;
      setDrag({ x: 0, active: false }); // 弹回原位
    }
  };

  const animating = pages.length > 1 || drag.active;

  return (
    <div
      className={`pager${animating ? ' animating' : ''}`}
      onTouchStart={onTouchStart}
      onTouchMove={onTouchMove}
      onTouchEnd={onTouchEnd}
      onTouchCancel={onTouchEnd}
      onClickCapture={(e) => {
        // 划动结束时不要误触到手指下面的按钮
        if (suppressClick.current) {
          e.stopPropagation();
          e.preventDefault();
        }
      }}
    >
      {pages.map((p) => {
        const style: CSSProperties =
          p.kind === 'idle'
            ? {
                transform: drag.x ? `translate3d(${drag.x}px,0,0)` : undefined,
                transition: drag.active ? 'none' : undefined,
              }
            : ({ '--from': `${p.from ?? 0}px` } as CSSProperties);
        return (
          <main
            // 同一楼层从「进入」变成「正常」时保持同一个组件，不会重新创建
            key={p.kind === 'exit' ? `${p.floor}-exit` : p.floor}
            className={`page ${p.kind}${p.dir ? ` ${p.dir}` : ''}`}
            style={style}
            aria-hidden={p.kind === 'exit' || undefined}
          >
            {render(p.floor)}
          </main>
        );
      })}
    </div>
  );
}
