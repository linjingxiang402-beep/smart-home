import type { ComponentType, CSSProperties, ReactNode, SVGProps } from 'react';

interface Props {
  icon: ComponentType<SVGProps<SVGSVGElement>>;
  title: ReactNode;
  sub?: ReactNode;
  /** 亮起时图标圆圈的颜色，例如 var(--warm) */
  color?: string;
  active?: boolean;
  right?: ReactNode;
  onClick?: () => void;
}

/** 卡片头部：左边圆形图标，右边标题和状态（参考蘑菇卡片的样式） */
export function CardHead({ icon: Icon, title, sub, color, active, right, onClick }: Props) {
  const style = (color ? { '--accent': color } : undefined) as CSSProperties | undefined;
  return (
    <div className={`card-head${onClick ? ' clickable' : ''}`} style={style} onClick={onClick}>
      <span className={`icon-circle${active ? ' active' : ''}`}>
        <Icon />
      </span>
      <span className="card-text">
        <span className="card-title">{title}</span>
        {sub && <span className="card-sub">{sub}</span>}
      </span>
      {right}
    </div>
  );
}
