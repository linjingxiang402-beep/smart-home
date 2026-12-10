import { clock, dateLabel, greeting } from '../format';
import { CalendarIcon } from './icons';

export function Hero({ now, name, summary }: { now: number; name: string; summary: string }) {
  const g = greeting(now);
  return (
    <section className="glass hero">
      <h1 className="hero-greeting">
        {g.text} <span className="hero-emoji">{g.emoji}</span> {name}
      </h1>
      <p className="hero-date">
        <CalendarIcon /> {dateLabel(now).replace(' ', ' · ')} · <span className="hero-clock">{clock(now)}</span>
      </p>
      <p className="hero-summary">{summary}</p>
    </section>
  );
}
