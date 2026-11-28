interface Point {
  x: number;
  y?: number;
}

export function sum<T extends Point>(p: T): number {
  return p.x + (p.y ?? 0);
}

enum Color { Red, Green }
const c: Color = Color.Red;
