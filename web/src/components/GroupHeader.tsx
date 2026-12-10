import type { ComponentType, ReactNode, SVGProps } from 'react';

/** 组标题：左边图标和名字，右边一行小信息（参考截图里「卧室 🌡21.6℃ 💧71.5%」的样式） */
export function GroupHeader({ icon: Icon, title, info }: {
  icon: ComponentType<SVGProps<SVGSVGElement>>;
  title: ReactNode;
  info?: ReactNode;
}) {
  return (
    <div className="glass group-header">
      <span className="group-title">
        <Icon /> {title}
      </span>
      {info && <span className="group-info">{info}</span>}
    </div>
  );
}
