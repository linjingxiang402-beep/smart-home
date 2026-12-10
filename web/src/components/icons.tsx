import type { SVGProps } from 'react';

type P = SVGProps<SVGSVGElement>;

const base = (p: P) => ({
  width: '1em',
  height: '1em',
  viewBox: '0 0 24 24',
  fill: 'none',
  stroke: 'currentColor',
  strokeWidth: 2,
  strokeLinecap: 'round' as const,
  strokeLinejoin: 'round' as const,
  'aria-hidden': true,
  ...p,
});

export const BulbIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M9 18h6M10 21h4" />
    <path d="M12 3a6 6 0 0 0-3.6 10.8c.7.6 1.1 1.4 1.1 2.2h5c0-.8.4-1.6 1.1-2.2A6 6 0 0 0 12 3z" />
  </svg>
);

export const BulbsIcon = (p: P) => (
  <svg {...base(p)}>
    <circle cx="6" cy="6" r="1.6" />
    <circle cx="12" cy="6" r="1.6" />
    <circle cx="18" cy="6" r="1.6" />
    <circle cx="6" cy="12" r="1.6" />
    <circle cx="12" cy="12" r="1.6" />
    <circle cx="18" cy="12" r="1.6" />
    <circle cx="6" cy="18" r="1.6" />
    <circle cx="12" cy="18" r="1.6" />
    <circle cx="18" cy="18" r="1.6" />
  </svg>
);

export const SnowIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M12 2v20M3.3 7l17.4 10M3.3 17l17.4-10" />
    <path d="M9 3.5l3 2 3-2M9 20.5l3-2 3 2" />
  </svg>
);

export const FlameIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M12 22a7 7 0 0 0 7-7c0-4-3-6.5-4-10-2 1.5-3 3.5-3 6-1-1-1.5-2-1.5-3.5C8 9.5 5 12 5 15a7 7 0 0 0 7 7z" />
  </svg>
);

export const DropIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M12 3s6 6.5 6 11a6 6 0 0 1-12 0c0-4.5 6-11 6-11z" />
    <path d="M9.5 15.5l5-5" />
  </svg>
);

export const FanIcon = (p: P) => (
  <svg {...base(p)}>
    <circle cx="12" cy="12" r="1.5" />
    <path d="M12 10.5C11 7 11.5 3 14.5 3s3 4-2.5 7.5zM13.5 12c3.5-1 7.5-.5 7.5 2.5s-4 3-7.5-2.5zM12 13.5c1 3.5.5 7.5-2.5 7.5s-3-4 2.5-7.5zM10.5 12C7 13 3 12.5 3 9.5s4-3 7.5 2.5z" />
  </svg>
);

export const AutoIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M6 19l6-14 6 14M8.5 13.5h7" />
  </svg>
);

export const AcIcon = (p: P) => (
  <svg {...base(p)}>
    <rect x="2" y="4" width="20" height="9" rx="2" />
    <path d="M6 10h12M7 17l-1 3M12 17v3M17 17l1 3" />
  </svg>
);

export const TvIcon = (p: P) => (
  <svg {...base(p)}>
    <rect x="2" y="5" width="20" height="13" rx="2" />
    <path d="M8 21h8M12 18v3" />
  </svg>
);

export const PcIcon = (p: P) => (
  <svg {...base(p)}>
    <rect x="3" y="3" width="18" height="12" rx="2" />
    <path d="M8 21h8M12 15v6" />
  </svg>
);

export const PowerIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M12 2v10" />
    <path d="M18.4 6.6a9 9 0 1 1-12.8 0" />
  </svg>
);

export const MuteIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M11 5L6 9H2v6h4l5 4z" />
    <path d="M22 9l-6 6M16 9l6 6" />
  </svg>
);

export const BoltIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M13 2L4 14h7l-1 8 9-12h-7z" />
  </svg>
);

export const GearIcon = (p: P) => (
  <svg {...base(p)}>
    <circle cx="12" cy="12" r="3" />
    <path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z" />
  </svg>
);

export const MoonIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8z" />
  </svg>
);

export const InfoIcon = (p: P) => (
  <svg {...base(p)}>
    <circle cx="12" cy="12" r="10" />
    <path d="M12 16v-4M12 8h.01" />
  </svg>
);

export const CalendarIcon = (p: P) => (
  <svg {...base(p)}>
    <rect x="3" y="5" width="18" height="16" rx="2" />
    <path d="M3 10h18M8 3v4M16 3v4" />
  </svg>
);

export const HomeIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z" />
  </svg>
);

export const LayersIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M12 3l9 5-9 5-9-5z" />
    <path d="M3 13l9 5 9-5" />
  </svg>
);

// ---------- 房间图标 ----------

export const SofaIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M5 11V8a3 3 0 0 1 3-3h8a3 3 0 0 1 3 3v3" />
    <path d="M3 13a2 2 0 0 1 4 0v1h10v-1a2 2 0 0 1 4 0v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z" />
    <path d="M6 19v2M18 19v2" />
  </svg>
);

export const BedIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M2 18V6M2 14h20v4M22 18v-4a3 3 0 0 0-3-3h-8v3" />
    <circle cx="6.5" cy="11" r="2" />
  </svg>
);

export const BathIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M3 12h18v2a5 5 0 0 1-5 5H8a5 5 0 0 1-5-5z" />
    <path d="M6 12V5a2 2 0 0 1 4 0M7 19l-1 2M17 19l1 2" />
  </svg>
);

export const WasherIcon = (p: P) => (
  <svg {...base(p)}>
    <rect x="4" y="2" width="16" height="20" rx="2" />
    <circle cx="12" cy="13" r="5" />
    <path d="M8 6h.01M11 6h.01" />
  </svg>
);

export const SunIcon = (p: P) => (
  <svg {...base(p)}>
    <circle cx="12" cy="12" r="4" />
    <path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4" />
  </svg>
);

export const DoorIcon = (p: P) => (
  <svg {...base(p)}>
    <path d="M5 21V4a1 1 0 0 1 1-1h12a1 1 0 0 1 1 1v17M3 21h18M15 12h.01" />
  </svg>
);

export const DeskIcon = (p: P) => (
  <svg {...base(p)}>
    <rect x="6" y="3" width="12" height="8" rx="1" />
    <path d="M2 15h20M4 15v6M20 15v6M12 11v4" />
  </svg>
);

/** 按房间名称挑一个图标 */
export function roomIcon(room: string) {
  if (/卫生间|浴|洗手/.test(room)) return BathIcon;
  if (/洗衣/.test(room)) return WasherIcon;
  if (/阳光|露台|阳台/.test(room)) return SunIcon;
  if (/走廊|过道|楼梯/.test(room)) return DoorIcon;
  if (/大厅|客厅/.test(room)) return SofaIcon;
  if (/书房|电脑/.test(room)) return DeskIcon;
  if (/房间|卧室|主卧|次卧/.test(room)) return BedIcon;
  return HomeIcon;
}
