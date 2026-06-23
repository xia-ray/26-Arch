#!/usr/bin/env python3
"""Plot CPU performance logs.

The perf log has lines like:

    [10000] [TOP.SimTop.core_i.backend_i.dispatch_i] dispatched=42 stall=3

Most important counters are cumulative.  The default plots therefore use
interval deltas and rates rather than the raw counter values.  Use ``--raw`` to
inspect all parsed fields for selected tags.
"""

from __future__ import annotations

import argparse
import math
import os
import re
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable


LINE_RE = re.compile(r"^\[(\d+)\]\s+\[(.*)\]\s*(.*)$")
KEY_VALUE_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_.]*)=([^\s]+)")
RATIO_RE = re.compile(r"^(-?\d+)/(-?\d+)$")


@dataclass
class Series:
    times: list[int] = field(default_factory=list)
    samples: list[int] = field(default_factory=list)
    values: dict[str, list[float]] = field(default_factory=lambda: defaultdict(list))
    raw_tags: set[str] = field(default_factory=set)
    time_index: dict[int, int] = field(default_factory=dict)


@dataclass
class Line:
    x: list[int]
    y: list[float]
    label: str
    percent: bool = False


@dataclass(frozen=True)
class RawMetric:
    tag: str
    metric: str
    label: str


PlotFunc = Callable[[dict[str, Series], Path, int | None, int | None], Path | None]


def default_input_path() -> Path:
    return Path(__file__).with_name("perf_log.log")


def default_output_dir() -> Path:
    return Path(__file__).with_name("perf_plots")


def clean_component(component: str) -> str:
    return component[:-2] if component.endswith("_i") else component


def canonical_tag(raw_tag: str) -> str:
    tag = re.sub(r"^TOP\.SimTop\.core_i\.?", "", raw_tag)
    if tag in ("", "TOP.SimTop.core_i"):
        return "core"

    parts = [
        part for part in tag.split(".")
        if part != "log_driver" and not re.fullmatch(r"unnamedblk\d+", part)
    ]
    if not parts:
        return "core"

    for idx, part in enumerate(parts[:-1]):
        match = re.fullmatch(r"gen_(\w+)_path\[(\d+)\]", part)
        if match is None:
            continue
        lane_name = match.group(1)
        lane_idx = match.group(2)
        module_name = clean_component(parts[idx + 1])
        if module_name == "exec_buffer":
            return f"{lane_name}_exec_buffer[{lane_idx}]"
        return f"{module_name}[{lane_idx}]"

    return clean_component(parts[-1])


def parse_scalar(raw: str) -> float | None:
    try:
        if raw.startswith(("0x", "0X")):
            return float(int(raw, 16))
        if any(ch in raw for ch in ".eE"):
            return float(raw)
        if any(ch in raw.lower() for ch in "abcdef"):
            return float(int(raw, 16))
        return float(int(raw, 10))
    except ValueError:
        return None


def parse_payload(payload: str) -> dict[str, float]:
    parsed: dict[str, float] = {}
    for key, raw_value in KEY_VALUE_RE.findall(payload):
        ratio = RATIO_RE.match(raw_value)
        if ratio is not None:
            numerator = float(int(ratio.group(1)))
            denominator = float(int(ratio.group(2)))
            parsed[key] = numerator
            parsed[f"{key}_total"] = denominator
            parsed[f"{key}_pct"] = (
                numerator * 100.0 / denominator if denominator != 0 else math.nan
            )
            continue

        value = parse_scalar(raw_value)
        if value is not None and math.isfinite(value):
            parsed[key] = value
    return parsed


def add_sample(series: Series, time: int, parsed: dict[str, float]) -> None:
    if time in series.time_index:
        sample_idx = series.time_index[time]
        for key, value in parsed.items():
            if key not in series.values:
                series.values[key] = [math.nan] * len(series.times)
            series.values[key][sample_idx] = value
        return

    series.time_index[time] = len(series.times)
    series.times.append(time)
    series.samples.append(len(series.samples))
    for values in series.values.values():
        values.append(math.nan)
    for key, value in parsed.items():
        if key not in series.values:
            series.values[key] = [math.nan] * (len(series.times) - 1)
        series.values[key].append(value)


def parse_perf_log(path: Path) -> dict[str, Series]:
    data: dict[str, Series] = {}
    with path.open("r", encoding="utf-8") as log_file:
        for line in log_file:
            match = LINE_RE.match(line.strip())
            if match is None:
                continue
            parsed = parse_payload(match.group(3))
            if not parsed:
                continue
            tag = canonical_tag(match.group(2))
            series = data.setdefault(tag, Series())
            series.raw_tags.add(match.group(2))
            add_sample(series, int(match.group(1)), parsed)
    return data


def finite_lines(lines: list[Line]) -> list[Line]:
    out: list[Line] = []
    for line in lines:
        x_values: list[int] = []
        y_values: list[float] = []
        for x_value, y_value in zip(line.x, line.y):
            if math.isfinite(y_value):
                x_values.append(x_value)
                y_values.append(y_value)
        if x_values:
            out.append(Line(x_values, y_values, line.label, line.percent))
    return out


def clip_line(line: Line, cycle_st: int | None, cycle_ed: int | None) -> Line:
    x_values: list[int] = []
    y_values: list[float] = []
    for x_value, y_value in zip(line.x, line.y):
        if cycle_st is not None and x_value < cycle_st:
            continue
        if cycle_ed is not None and x_value > cycle_ed:
            continue
        x_values.append(x_value)
        y_values.append(y_value)
    return Line(x_values, y_values, line.label, line.percent)


def clip_lines(lines: list[Line], cycle_st: int | None, cycle_ed: int | None) -> list[Line]:
    if cycle_st is None and cycle_ed is None:
        return lines
    return [clip_line(line, cycle_st, cycle_ed) for line in lines]


def values(data: dict[str, Series], tag: str, metric: str) -> tuple[list[int], list[float]] | None:
    series = data.get(tag)
    if series is None or metric not in series.values:
        return None
    return series.times, series.values[metric]


def deltas(data: dict[str, Series], tag: str, metric: str) -> tuple[list[int], list[float]] | None:
    series = data.get(tag)
    if series is None or metric not in series.values or len(series.times) < 2:
        return None

    xs: list[int] = []
    ys: list[float] = []
    metric_values = series.values[metric]
    prev_value: float | None = None
    for time, value in zip(series.times, metric_values):
        if not math.isfinite(value):
            continue
        if prev_value is not None and value >= prev_value:
            xs.append(time)
            ys.append(value - prev_value)
        prev_value = value
    return xs, ys


def delta_ratio(
    data: dict[str, Series],
    tag: str,
    numerator: str,
    denominator: str,
    scale: float = 1.0,
) -> tuple[list[int], list[float]] | None:
    numerator_delta = deltas(data, tag, numerator)
    denominator_delta = deltas(data, tag, denominator)
    if numerator_delta is None or denominator_delta is None:
        return None

    xs = numerator_delta[0]
    ys: list[float] = []
    for num, den in zip(numerator_delta[1], denominator_delta[1]):
        ys.append(num * scale / den if math.isfinite(num) and den > 0 else math.nan)
    return xs, ys


def delta_per_core_cycle(
    data: dict[str, Series],
    tag: str,
    metric: str,
    scale: float = 1.0,
) -> tuple[list[int], list[float]] | None:
    metric_delta = deltas(data, tag, metric)
    core_delta = deltas(data, "core", "cycle")
    if metric_delta is None or core_delta is None:
        return None

    core_by_time = dict(zip(core_delta[0], core_delta[1]))
    ys: list[float] = []
    for x_value, metric_value in zip(metric_delta[0], metric_delta[1]):
        cycle_value = core_by_time.get(x_value, math.nan)
        if math.isfinite(metric_value) and math.isfinite(cycle_value) and cycle_value > 0:
            ys.append(metric_value * scale / cycle_value)
        else:
            ys.append(math.nan)
    return metric_delta[0], ys


def add_line(
    lines: list[Line],
    source: tuple[list[int], list[float]] | None,
    label: str,
    percent: bool | None = None,
) -> None:
    if source is not None:
        lines.append(Line(
            source[0],
            source[1],
            label,
            "%" in label if percent is None else percent,
        ))


def load_matplotlib():
    os.environ.setdefault("MPLCONFIGDIR", "/tmp/matplotlib")
    try:
        import matplotlib.pyplot as plt
    except ImportError as exc:
        raise SystemExit(
            "matplotlib is required. Install it with: python3 -m pip install matplotlib"
        ) from exc
    return plt


def save_line_plot(
    output_dir: Path,
    name: str,
    title: str,
    ylabel: str,
    lines: list[Line],
    cycle_st: int | None = None,
    cycle_ed: int | None = None,
) -> Path | None:
    lines = clip_lines(lines, cycle_st, cycle_ed)
    lines = finite_lines(lines)
    if not lines:
        return None

    plt = load_matplotlib()
    fig, ax = plt.subplots(figsize=(12, 6))
    percent_lines = [line for line in lines if line.percent]
    count_lines = [line for line in lines if not line.percent]
    mixed_axes = bool(percent_lines and count_lines)
    right_ax = ax.twinx() if mixed_axes else None
    if right_ax is not None:
        right_ax.set_prop_cycle(color=[
            "tab:red",
            "tab:pink",
            "tab:purple",
            "tab:brown",
            "tab:olive",
            "tab:cyan",
        ])

    left_lines = count_lines if mixed_axes else lines
    right_lines = percent_lines if mixed_axes else []

    for line in lines:
        target_ax = right_ax if mixed_axes and line.percent else ax
        assert target_ax is not None
        target_ax.plot(line.x, line.y, label=line.label, linewidth=1.6)

    ax.set_title(title)
    ax.set_xlabel("cycle")
    ax.set_ylabel(ylabel if left_lines else "percent")
    ax.grid(True, alpha=0.3)
    if right_ax is not None:
        right_ax.set_ylabel("percent")
        right_ax.set_ylim(0, 100)

    handles: list[object] = []
    labels: list[str] = []
    for plot_ax in (ax, right_ax):
        if plot_ax is None:
            continue
        plot_handles, plot_labels = plot_ax.get_legend_handles_labels()
        handles.extend(plot_handles)
        labels.extend(plot_labels)
    ax.legend(handles, labels, loc="best", fontsize="small")
    fig.tight_layout()

    output_path = output_dir / f"{name}.png"
    fig.savefig(output_path, dpi=140)
    plt.close(fig)
    return output_path


def save_stack_plot(
    output_dir: Path,
    name: str,
    title: str,
    ylabel: str,
    lines: list[Line],
    cycle_st: int | None = None,
    cycle_ed: int | None = None,
) -> Path | None:
    lines = clip_lines(lines, cycle_st, cycle_ed)
    lines = finite_lines(lines)
    if not lines:
        return None

    common_x = lines[0].x
    if any(line.x != common_x for line in lines):
        return save_line_plot(output_dir, name, title, ylabel, lines)

    plt = load_matplotlib()
    fig, ax = plt.subplots(figsize=(12, 6))
    ax.stackplot(common_x, [line.y for line in lines], labels=[line.label for line in lines])
    ax.set_title(title)
    ax.set_xlabel("cycle")
    ax.set_ylabel(ylabel)
    ax.grid(True, alpha=0.3)
    ax.legend(loc="best", fontsize="small")
    fig.tight_layout()

    output_path = output_dir / f"{name}.png"
    fig.savefig(output_path, dpi=140)
    plt.close(fig)
    return output_path


def plot_throughput(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, delta_ratio(data, "core", "commit_instr", "cycle"), "IPC")
    add_line(lines, delta_per_core_cycle(data, "core", "commit_group"), "non-empty commit cycles")
    add_line(lines, delta_per_core_cycle(data, "core", "frontend_empty"), "frontend empty cycles")
    add_line(lines, delta_per_core_cycle(data, "core", "no_commit"), "no-commit cycles")
    return save_line_plot(
        output_dir, "throughput", "Throughput And Empty Cycles", "per cycle", lines,
        cycle_st, cycle_ed,
    )


def plot_commit_width(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    core = data.get("core")
    if core is None:
        return None

    cmt_metrics = sorted(
        (metric for metric in core.values if re.fullmatch(r"cmt\d+", metric)),
        key=lambda name: int(name[3:]),
    )
    lines: list[Line] = []
    for metric in cmt_metrics:
        source = delta_per_core_cycle(data, "core", metric)
        add_line(lines, source, f"{metric[3:]} commits")
    return save_stack_plot(
        output_dir, "commit_width", "Commit Width Distribution", "cycles / cycle", lines,
        cycle_st, cycle_ed,
    )


def plot_frontend(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    for metric, label in (
        ("pc_cnt", "PC lanes"),
        ("if_cnt", "fetch lanes"),
        ("id_cnt", "decode lanes"),
        ("fb_cnt", "frontend/backend lanes"),
        ("fb_consume", "backend consume"),
    ):
        add_line(lines, values(data, "frontend", metric), label)
    add_line(lines, delta_ratio(data, "pc", "lanes", "packets"), "avg PC lanes/packet")
    return save_line_plot(
        output_dir, "frontend_supply", "Frontend Supply", "lanes", lines,
        cycle_st, cycle_ed,
    )


def plot_branch(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, delta_ratio(data, "spec_ctrl", "correct", "branches", 100.0), "branch accuracy %")
    add_line(lines, delta_ratio(data, "spec_ctrl", "mispred", "branches", 100.0), "mispredict %")
    add_line(lines, delta_ratio(data, "branch_pred", "tail_taken", "tail_branches", 100.0), "predicted taken tail %")
    add_line(lines, deltas(data, "spec_ctrl", "recover"), "recoveries / interval")
    add_line(lines, values(data, "spec_ctrl", "busy_cnt"), "active spec masks")
    return save_line_plot(
        output_dir, "branch_prediction", "Branch Prediction And Recovery", "rate / count", lines,
        cycle_st, cycle_ed,
    )


def plot_dispatch_stalls(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    for metric, label in (
        ("buf_full", "dispatch buffer full"),
        ("rob_full", "ROB full"),
        ("lsq_full", "LSQ full"),
        ("rat_full", "RAT free-list full"),
        ("spec_full", "spec tags full"),
    ):
        add_line(lines, deltas(data, "dispatch", metric), label)
    add_line(lines, deltas(data, "dispatch", "stall"), "any stall")
    return save_line_plot(
        output_dir, "dispatch_stalls", "Dispatch Stall Attribution", "cycles / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_issue_queue(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, values(data, "issue_queue", "occupancy"), "occupancy")
    add_line(lines, deltas(data, "issue_queue", "inserted"), "inserted / interval")
    add_line(lines, deltas(data, "issue_queue", "rr_issued"), "RR issued / interval")
    add_line(lines, deltas(data, "issue_queue", "lsu_issued"), "LSU issued / interval")
    add_line(lines, deltas(data, "issue_queue", "full_cycles"), "full cycles / interval")
    add_line(lines, deltas(data, "issue_queue", "no_issue_nonempty"), "nonempty no-issue / interval")
    return save_line_plot(
        output_dir, "issue_queue", "Issue Queue Pressure", "entries / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_commit_blockers(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, deltas(data, "commit", "committed"), "committed / interval")
    add_line(lines, deltas(data, "commit", "no_commit"), "blocked cycles / interval")
    add_line(lines, deltas(data, "commit", "head_incomplete"), "head incomplete")
    add_line(lines, deltas(data, "commit", "head_spec"), "head speculative")
    add_line(lines, deltas(data, "commit", "store_wait"), "store wait")
    return save_line_plot(
        output_dir, "commit_blockers", "Commit Blockers", "instructions / cycles", lines,
        cycle_st, cycle_ed,
    )


def plot_memory(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, delta_ratio(data, "icache", "hits", "reqs", 100.0), "I-cache hit %")
    add_line(lines, delta_ratio(data, "dcache", "hits", "reads", 100.0), "D-cache read hit %")
    add_line(lines, deltas(data, "icache", "misses"), "I-cache misses / interval")
    add_line(lines, deltas(data, "dcache", "misses"), "D-cache misses / interval")
    add_line(lines, deltas(data, "dcache", "bypass"), "D-cache bypass / interval")
    add_line(lines, deltas(data, "dcache", "dbus_wait"), "D-cache bus wait cycles")
    add_line(lines, values(data, "mem_adapter", "mem"), "external memory request")
    return save_line_plot(
        output_dir, "memory", "Memory System", "rate / count", lines,
        cycle_st, cycle_ed,
    )


def plot_lsq(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, values(data, "load_store_queue", "occupancy"), "occupancy")
    add_line(lines, deltas(data, "load_store_queue", "dispatches"), "dispatches / interval")
    add_line(lines, deltas(data, "load_store_queue", "commits"), "commits / interval")
    add_line(lines, deltas(data, "load_store_queue", "forwards"), "forwards / interval")
    add_line(lines, deltas(data, "load_store_queue", "recoveries"), "recoveries / interval")
    add_line(lines, deltas(data, "load_store_queue", "full_cycles"), "full cycles / interval")
    return save_line_plot(
        output_dir, "load_store_queue", "Load Store Queue", "entries / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_backend_busy(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    for metric, label in (
        ("alu_busy", "ALU busy %"),
        ("mul_busy", "MUL busy %"),
        ("div_busy", "DIV busy %"),
        ("bru_busy", "BRU busy %"),
        ("lsu_busy", "LSU busy %"),
    ):
        add_line(lines, delta_ratio(data, "backend", metric, f"{metric}_total", 100.0), label)
    return save_line_plot(
        output_dir, "backend_busy", "Backend Functional Unit Interval Busy", "busy %", lines,
        cycle_st, cycle_ed,
    )


DEFAULT_PLOTS: tuple[PlotFunc, ...] = (
    plot_throughput,
    plot_commit_width,
    plot_frontend,
    plot_branch,
    plot_dispatch_stalls,
    plot_issue_queue,
    plot_commit_blockers,
    plot_memory,
    plot_lsq,
    plot_backend_busy,
)


def safe_filename(name: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", name).strip("_") or "plot"


def metric_selected(tag: str, metric: str, requested: list[str] | None) -> bool:
    if requested is None:
        return True
    return metric in requested or f"{tag}.{metric}" in requested


def selected_tags(all_tags: list[str], requested: list[str] | None) -> list[str]:
    if requested is None:
        return all_tags
    requested_set = set(requested)
    return [tag for tag in all_tags if tag in requested_set]


def plot_raw_tag(
    tag: str,
    series: Series,
    output_dir: Path,
    metrics: list[str] | None,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    for metric in sorted(series.values):
        if metric_selected(tag, metric, metrics):
            lines.append(Line(series.times, series.values[metric], metric))
    return save_line_plot(
        output_dir, safe_filename(tag), f"{tag} Raw Perf Fields", "value", lines,
        cycle_st, cycle_ed,
    )


def print_tag_summary(data: dict[str, Series]) -> None:
    for tag in sorted(data):
        metrics = " ".join(sorted(data[tag].values))
        raw_count = len(data[tag].raw_tags)
        raw_note = f" ({raw_count} raw tags)" if raw_count > 1 else ""
        print(f"{tag}{raw_note}: {metrics}")


def clean_output_dir(output_dir: Path) -> None:
    if not output_dir.exists():
        return
    for path in output_dir.glob("*.png"):
        path.unlink()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Plot log/perf_log.log.")
    parser.add_argument(
        "input",
        nargs="?",
        type=Path,
        default=default_input_path(),
        help="Perf log input path. Defaults to log/perf_log.log.",
    )
    parser.add_argument(
        "-o",
        "--output-dir",
        type=Path,
        default=default_output_dir(),
        help="Directory for PNG plots. Defaults to log/perf_plots.",
    )
    parser.add_argument(
        "--tags",
        nargs="+",
        default=None,
        help="Only plot these canonical tags in --raw mode.",
    )
    parser.add_argument(
        "--metrics",
        nargs="+",
        default=None,
        help="Only plot these metrics in --raw mode. Qualified names work too.",
    )
    parser.add_argument(
        "--raw",
        action="store_true",
        help="Emit one generic plot per selected canonical tag.",
    )
    parser.add_argument(
        "--list-tags",
        action="store_true",
        help="Print canonical tags and metrics, then exit.",
    )
    parser.add_argument(
        "--keep-old",
        action="store_true",
        help="Keep existing PNGs in the output directory.",
    )
    parser.add_argument(
        "--cycle_st",
        type=int,
        default=None,
        help="Only plot samples at or after this cycle.",
    )
    parser.add_argument(
        "--cycle_ed",
        type=int,
        default=None,
        help="Only plot samples at or before this cycle.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    if (
        args.cycle_st is not None and
        args.cycle_ed is not None and
        args.cycle_st > args.cycle_ed
    ):
        raise SystemExit("--cycle_st must be less than or equal to --cycle_ed")

    data = parse_perf_log(args.input)
    if not data:
        raise SystemExit(f"No perf samples found in {args.input}")

    if args.list_tags:
        print_tag_summary(data)
        return

    args.output_dir.mkdir(parents=True, exist_ok=True)
    if not args.keep_old:
        clean_output_dir(args.output_dir)

    output_paths: list[Path] = []
    if args.raw:
        for tag in selected_tags(sorted(data), args.tags):
            output_path = plot_raw_tag(
                tag, data[tag], args.output_dir, args.metrics, args.cycle_st, args.cycle_ed,
            )
            if output_path is not None:
                output_paths.append(output_path)
    else:
        for plot_func in DEFAULT_PLOTS:
            output_path = plot_func(data, args.output_dir, args.cycle_st, args.cycle_ed)
            if output_path is not None:
                output_paths.append(output_path)

    if not output_paths:
        raise SystemExit("No plots were generated. Try --list-tags or --raw.")

    print(f"Wrote {len(output_paths)} plot(s) to {args.output_dir}")
    for output_path in output_paths:
        print(output_path)


if __name__ == "__main__":
    main()
