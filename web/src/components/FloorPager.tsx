import { useEffect, useRef, type CSSProperties, type ReactNode } from 'react';
import type { FloorId } from '../../../shared/types';

interface Props {
  order: FloorId[];
  current: FloorId;
  onChange: (floor: FloorId) => void;
  render: (floor: FloorId) => ReactNode;
}

/** 第 i 层对应的轨道位置，再加上手指拖动的距离 */
const trackTransform = (i: number, dragPx = 0) =>
  `translate3d(calc(${-i} * (100% + var(--page-gap)) + ${dragPx}px), 0, 0)`;

/** 松手后滑到位的时长范围（毫秒）。划得越快，剩下的路走得越快 */
const MIN_MS = 260;
const MAX_MS = 460;

/**
 * 楼层翻页。
 *
 * 为了顺滑，所有楼层的页面一直都在，并排放在一条「轨道」上。切换楼层时只移动这条轨道，
 * 不会临时生成新页面，所以动画开头不会卡一下。轨道的移动交给系统的合成器来做，
 * 不占用 JS，iPhone 上可以跑到 120 帧。
 *
 * 手机上手指左右划：轨道跟着手指走（直接改轨道自己的 transform，不经过 React 重新渲染，
 * 也不用 CSS 变量——变量会传给页面里的每一个元素，每动一下都要重算整页样式），
 * 松手后按手指的速度接着滑到位，或者弹回原来的楼层。
 */
export function FloorPager({ order, current, onChange, render }: Props) {
  const pagerRef = useRef<HTMLDivElement>(null);
  const trackRef = useRef<HTMLDivElement>(null);
  const index = order.indexOf(current);

  // 触摸处理放在原生事件里，事件处理函数要读到最新的值
  const latest = useRef({ order, index, onChange });
  latest.current = { order, index, onChange };

  useEffect(() => {
    const el = pagerRef.current;
    const track = trackRef.current;
    if (!el || !track) return;

    let start: { x: number; y: number; lock: 'h' | 'v' | null } | null = null;
    let samples: { x: number; t: number }[] = [];
    let dragX = 0;
    let suppressClick = false;

    const setDrag = (x: number, i = latest.current.index) => {
      dragX = x;
      track.style.transform = trackTransform(i, x);
    };

    const onStart = (e: TouchEvent) => {
      if (e.touches.length !== 1) {
        start = null;
        return;
      }
      const p = e.touches[0];
      start = { x: p.clientX, y: p.clientY, lock: null };
      samples = [{ x: p.clientX, t: e.timeStamp }];
    };

    const onMove = (e: TouchEvent) => {
      if (!start) return;
      const p = e.touches[0];
      const dx = p.clientX - start.x;
      const dy = p.clientY - start.y;
      if (!start.lock) {
        if (Math.abs(dx) < 8 && Math.abs(dy) < 8) return;
        start.lock = Math.abs(dx) > Math.abs(dy) * 1.2 ? 'h' : 'v';
        if (start.lock === 'h') track.style.transition = 'none';
      }
      if (start.lock !== 'h') return;
      e.preventDefault(); // 横着划的时候不要让页面上下滚
      samples.push({ x: p.clientX, t: e.timeStamp });
      if (samples.length > 6) samples.shift();

      const { index: i, order: o } = latest.current;
      const w = el.clientWidth || 1;
      // 第一层再往右、最后一层再往左时像橡皮筋：越拉越拉不动
      const atEdge = (dx > 0 && i === 0) || (dx < 0 && i === o.length - 1);
      setDrag(atEdge ? (dx * 0.5) / (1 + Math.abs(dx) / w) : dx);
    };

    const onEnd = () => {
      const s = start;
      start = null;
      if (!s || s.lock !== 'h') return;
      suppressClick = true;
      setTimeout(() => (suppressClick = false), 80);

      // 手指离开前最后一小段的速度（像素 / 毫秒）
      const last = samples[samples.length - 1];
      const first = samples.find((p) => last.t - p.t <= 100) ?? samples[0];
      const v = last.t > first.t ? (last.x - first.x) / (last.t - first.t) : 0;

      const { index: i, order: o, onChange: change } = latest.current;
      const w = el.clientWidth || 1;
      const x = dragX;
      const flick = Math.abs(v) > 0.35 && Math.sign(v) === Math.sign(x);
      const next = x < 0 ? i + 1 : i - 1;
      const go = (Math.abs(x) > w * 0.35 || (flick && Math.abs(x) > 20)) && next >= 0 && next < o.length;

      // 剩下的路程按手指的速度走：曲线开头的斜率约是 4，所以时长 ≈ 4 × 路程 / 速度
      const remaining = go ? w - Math.abs(x) : Math.abs(x);
      const speed = Math.max(Math.abs(v), 0.001);
      const ms = Math.round(Math.min(MAX_MS, Math.max(MIN_MS, (4 * remaining) / speed)));
      track.style.transition = '';
      track.style.transitionDuration = `${ms}ms`;
      // 同一帧里直接改好位置，避免等 React 重新渲染时先往回弹一下
      setDrag(0, go ? next : i);
      if (go) change(o[next]);
    };

    const onClick = (e: MouseEvent) => {
      // 划完松手时不要误点到手指下面的按钮
      if (suppressClick) {
        e.stopPropagation();
        e.preventDefault();
      }
    };

    // 动画结束后恢复默认时长（点楼层标签切换用默认时长）
    const onTransitionEnd = (e: TransitionEvent) => {
      if (e.target === track) track.style.transitionDuration = '';
    };

    el.addEventListener('touchstart', onStart, { passive: true });
    el.addEventListener('touchmove', onMove, { passive: false });
    el.addEventListener('touchend', onEnd);
    el.addEventListener('touchcancel', onEnd);
    el.addEventListener('click', onClick, true);
    el.addEventListener('transitionend', onTransitionEnd);
    return () => {
      el.removeEventListener('touchstart', onStart);
      el.removeEventListener('touchmove', onMove);
      el.removeEventListener('touchend', onEnd);
      el.removeEventListener('touchcancel', onEnd);
      el.removeEventListener('click', onClick, true);
      el.removeEventListener('transitionend', onTransitionEnd);
    };
  }, []);

  return (
    <div ref={pagerRef} className="pager">
      <div ref={trackRef} className="pager-track" style={{ transform: trackTransform(index) }}>
        {order.map((f, k) => (
          <section
            key={f}
            className={`page${k === index ? ' active' : ''}`}
            style={{ '--k': k } as CSSProperties}
            aria-hidden={k !== index || undefined}
            inert={k !== index || undefined}
          >
            {render(f)}
          </section>
        ))}
      </div>
    </div>
  );
}
