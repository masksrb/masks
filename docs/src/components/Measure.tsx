import { useEffect, useId, useState } from "react";
import type { KeyboardEvent, PointerEvent } from "react";

const SOURCE = "https://raw.githubusercontent.com/masksrb/masks/results";
const COMMITS = "https://github.com/masksrb/masks/commit";
const WIDTH = 720;
const HEIGHT = 260;
const EDGE = { top: 16, right: 20, bottom: 32, left: 48 };
const SHOWN = 90;

type Entry = { at: string; commit: string; run: string } & Record<string, number | string>;
type Column = { key: string; label: string };
type Props = {
  name: string;
  title: string;
  unit: string;
  value: string;
  fromZero?: boolean;
  columns: Column[];
};

type State = { kind: "loading" } | { kind: "failed" } | { kind: "ready"; entries: Entry[] };

const day = new Intl.DateTimeFormat("en-US", { month: "short", day: "numeric", year: "numeric", timeZone: "UTC" });
const when = (entry: Entry) => day.format(new Date(entry.at));

function parse(text: string): Entry[] {
  return text
    .split("\n")
    .filter((line) => line.trim() !== "")
    .map((line) => JSON.parse(line) as Entry)
    .sort((a, b) => a.at.localeCompare(b.at));
}

function ticksFor(low: number, high: number) {
  const rough = (high - low) / 4;
  const power = 10 ** Math.floor(Math.log10(rough));
  const step = Math.max(1, [1, 2, 5, 10].map((size) => size * power).find((size) => size >= rough) ?? rough);
  const first = Math.floor(low / step) * step;
  const ticks = [first];

  while (ticks[ticks.length - 1] < high) ticks.push(ticks[ticks.length - 1] + step);

  return ticks;
}

function Chart({ entries, title, unit, value, fromZero }: Omit<Props, "name" | "columns"> & { entries: Entry[] }) {
  const [active, setActive] = useState<number | null>(null);
  const label = useId();
  const numbers = entries.map((entry) => Number(entry[value]));
  const lowest = Math.min(...numbers);
  const highest = Math.max(...numbers);
  const ticks = ticksFor(fromZero ? 0 : Math.max(0, lowest - 2), Math.max(highest, lowest + 2));
  const floor = ticks[0];
  const ceiling = ticks[ticks.length - 1];
  const inner = { width: WIDTH - EDGE.left - EDGE.right, height: HEIGHT - EDGE.top - EDGE.bottom };
  const x = (index: number) =>
    EDGE.left + (entries.length === 1 ? inner.width / 2 : (index / (entries.length - 1)) * inner.width);
  const y = (number: number) => EDGE.top + inner.height - ((number - floor) / (ceiling - floor)) * inner.height;
  const last = entries.length - 1;
  const shown = active ?? last;

  const point = (event: PointerEvent<SVGSVGElement>) => {
    const box = event.currentTarget.getBoundingClientRect();
    const across = ((event.clientX - box.left) / box.width) * WIDTH;
    const index = Math.round(((across - EDGE.left) / inner.width) * last);
    setActive(Math.min(last, Math.max(0, index)));
  };

  const step = (event: KeyboardEvent<SVGSVGElement>) => {
    const moves: Record<string, number> = { ArrowLeft: shown - 1, ArrowRight: shown + 1, Home: 0, End: last };
    const next = moves[event.key];
    if (next === undefined) return;
    event.preventDefault();
    setActive(Math.min(last, Math.max(0, next)));
  };

  return (
    <figure className="measure-chart">
      <figcaption id={label}>
        <strong>{title}</strong>
        <span aria-live="polite">
          {when(entries[shown])}: {numbers[shown]} {unit}
        </span>
      </figcaption>
      <svg
        viewBox={`0 0 ${WIDTH} ${HEIGHT}`}
        role="img"
        aria-labelledby={label}
        tabIndex={0}
        onPointerMove={point}
        onPointerLeave={() => setActive(null)}
        onKeyDown={step}
        onBlur={() => setActive(null)}
      >
        {ticks.map((tick) => (
          <g key={tick}>
            <line className="measure-grid" x1={EDGE.left} x2={WIDTH - EDGE.right} y1={y(tick)} y2={y(tick)} />
            <text x={EDGE.left - 8} y={y(tick)} textAnchor="end" dominantBaseline="middle">
              {tick}
            </text>
          </g>
        ))}
        <text x={EDGE.left} y={HEIGHT - 8}>
          {when(entries[0])}
        </text>
        {last > 0 && (
          <text x={WIDTH - EDGE.right} y={HEIGHT - 8} textAnchor="end">
            {when(entries[last])}
          </text>
        )}
        <polyline className="measure-line" points={numbers.map((number, index) => `${x(index)},${y(number)}`).join(" ")} />
        {active !== null && (
          <line className="measure-cross" x1={x(shown)} x2={x(shown)} y1={EDGE.top} y2={EDGE.top + inner.height} />
        )}
        <circle className="measure-point" cx={x(shown)} cy={y(numbers[shown])} r={5} />
      </svg>
    </figure>
  );
}

export default function Measure({ name, title, unit, value, fromZero, columns }: Props) {
  const [state, setState] = useState<State>({ kind: "loading" });

  useEffect(() => {
    const controller = new AbortController();

    fetch(`${SOURCE}/${name}.jsonl`, { signal: controller.signal })
      .then(async (response) => {
        if (response.status === 404) return setState({ kind: "ready", entries: [] });
        if (!response.ok) return setState({ kind: "failed" });
        setState({ kind: "ready", entries: parse(await response.text()) });
      })
      .catch(() => {
        if (!controller.signal.aborted) setState({ kind: "failed" });
      });

    return () => controller.abort();
  }, [name]);

  if (state.kind === "loading") return <p role="status">Loading the results.</p>;
  if (state.kind === "failed") {
    return <p role="alert">The results did not load. Check your connection, then reload the page.</p>;
  }
  if (state.entries.length === 0) return <p role="status">Nothing yet. The next run on main adds the first result.</p>;

  const recent = state.entries.slice(-SHOWN);

  return (
    <div className="measure not-content">
      <Chart entries={recent} title={title} unit={unit} value={value} fromZero={fromZero} />
      <details>
        <summary>Show the table</summary>
        <div className="measure-scroll" tabIndex={0} role="region" aria-label={`${title}, as a table`}>
          <table>
            <thead>
              <tr>
                <th scope="col">Date</th>
                {columns.map((column) => (
                  <th scope="col" className="measure-number" key={column.key}>
                    {column.label}
                  </th>
                ))}
                <th scope="col">Commit</th>
              </tr>
            </thead>
            <tbody>
              {[...recent].reverse().map((entry) => (
                <tr key={entry.run}>
                  <th scope="row">{when(entry)}</th>
                  {columns.map((column) => (
                    <td className="measure-number" key={column.key}>
                      {entry[column.key]}
                    </td>
                  ))}
                  <td>
                    <a href={`${COMMITS}/${entry.commit}`}>{entry.commit.slice(0, 8)}</a>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </details>
    </div>
  );
}
