// Pure rules: no database, no clock.
export type Kind = 'jar_plain' | 'jar_tap' | 'milk';
export const KINDS: Kind[] = ['jar_plain', 'jar_tap', 'milk'];

export interface Plan {
  kind: Kind;
  qty: number;
  freq: 'daily' | 'alternate' | 'weekdays';
  weekdays: number;
  start_date: string;
  end_date: string | null;
}

const DAY = 86_400_000;
const num = (d: string) => Date.parse(d + 'T00:00:00Z') / DAY;
export const addDays = (d: string, n: number) => new Date((num(d) + n) * DAY).toISOString().slice(0, 10);
export const daysBetween = (a: string, b: string) => num(b) - num(a);

/** 0 = Monday ... 6 = Sunday */
export const weekday = (d: string) => (new Date(num(d) * DAY).getUTCDay() + 6) % 7;

export function monthDays(month: string): string[] {
  const out: string[] = [];
  for (let d = month + '-01'; d.startsWith(month); d = addDays(d, 1)) out.push(d);
  return out;
}

/** India has no daylight saving, so the offset is fixed. */
export function indiaTime(now: Date) {
  const s = new Date(now.getTime() + 5.5 * 3_600_000).toISOString();
  return { date: s.slice(0, 10), time: s.slice(11, 16) };
}

export function isPlanned(p: Plan, date: string): boolean {
  if (date < p.start_date || (p.end_date !== null && date > p.end_date)) return false;
  if (p.freq === 'daily') return true;
  if (p.freq === 'alternate') return daysBetween(p.start_date, date) % 2 === 0;
  return ((p.weekdays >> weekday(date)) & 1) === 1;
}

/** Price is per jar, or per litre for milk, where qty counts 500 ml units. */
export const amountOf = (kind: Kind, qty: number, price: number) => (kind === 'milk' ? (qty * price) / 2 : qty * price);

export function kmBetween(a: { lat: number; lng: number }, b: { lat: number; lng: number }) {
  const r = Math.PI / 180;
  const h =
    Math.sin(((b.lat - a.lat) * r) / 2) ** 2 +
    Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin(((b.lng - a.lng) * r) / 2) ** 2;
  return 12742 * Math.asin(Math.min(1, Math.sqrt(h)));
}

/** Nobody should get a 60-minute order at night. India time, "HH:MM". */
export const immediateHours = (time: string) => time >= '07:00' && time < '21:00';
