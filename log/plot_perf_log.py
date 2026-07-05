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
    axis: str = "left"


@dataclass
class Bar:
    label: str
    value: float
    color: str | None = None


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
            out.append(Line(x_values, y_values, line.label, line.percent, line.axis))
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
    return Line(x_values, y_values, line.label, line.percent, line.axis)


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


def final_delta(data: dict[str, Series], tag: str, metric: str) -> float | None:
    source = deltas(data, tag, metric)
    if source is None:
        return None
    total = sum(value for value in source[1] if math.isfinite(value))
    return total


def latest_value(data: dict[str, Series], tag: str, metric: str) -> float | None:
    series = data.get(tag)
    if series is None or metric not in series.values:
        return None
    for value in reversed(series.values[metric]):
        if math.isfinite(value):
            return value
    return None


def interval_delta(
    data: dict[str, Series],
    tag: str,
    metric: str,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> float | None:
    source = deltas(data, tag, metric)
    if source is None:
        return None
    total = 0.0
    found = False
    for x_value, y_value in zip(source[0], source[1]):
        if cycle_st is not None and x_value < cycle_st:
            continue
        if cycle_ed is not None and x_value > cycle_ed:
            continue
        if math.isfinite(y_value):
            total += y_value
            found = True
    return total if found else None


def summary_value(
    data: dict[str, Series],
    tag: str,
    metric: str,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> float | None:
    if cycle_st is None and cycle_ed is None:
        return latest_value(data, tag, metric)
    return interval_delta(data, tag, metric, cycle_st, cycle_ed)


def matching_tags(data: dict[str, Series], pattern: str) -> list[str]:
    regex = re.compile(pattern)
    return sorted(tag for tag in data if regex.fullmatch(tag))


def fu_busy_percent(
    data: dict[str, Series],
    tag_pattern: str,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> float | None:
    tags = matching_tags(data, tag_pattern)
    if not tags:
        return None

    busy_total = 0.0
    busy_found = False
    for tag in tags:
        busy_delta = interval_delta(data, tag, "busy_cycles", cycle_st, cycle_ed)
        if busy_delta is not None:
            busy_total += busy_delta
            busy_found = True
    if busy_found:
        cycle_delta = interval_delta(data, "core", "cycle", cycle_st, cycle_ed)
        if cycle_delta is not None and cycle_delta > 0:
            return busy_total * 100.0 / (cycle_delta * len(tags))
    return None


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


def sum_sources(sources: list[tuple[list[int], list[float]] | None]) -> tuple[list[int], list[float]] | None:
    total_by_time: dict[int, float] = {}
    found = False
    for source in sources:
        if source is None:
            continue
        found = True
        for x_value, y_value in zip(source[0], source[1]):
            if math.isfinite(y_value):
                total_by_time[x_value] = total_by_time.get(x_value, 0.0) + y_value
    if not found or not total_by_time:
        return None
    xs = sorted(total_by_time)
    return xs, [total_by_time[x_value] for x_value in xs]


def add_line(
    lines: list[Line],
    source: tuple[list[int], list[float]] | None,
    label: str,
    percent: bool | None = None,
    axis: str | None = None,
) -> None:
    if source is not None:
        line_percent = "%" in label if percent is None else percent
        lines.append(Line(
            source[0],
            source[1],
            label,
            line_percent,
            "percent" if line_percent and axis is None else (axis or "left"),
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
    percent_lines = [line for line in lines if line.axis == "percent"]
    state_lines = [line for line in lines if line.axis == "state"]
    left_lines = [line for line in lines if line.axis == "left"]
    percent_ax = ax.twinx() if percent_lines else None
    state_ax = ax.twinx() if state_lines else None

    if percent_ax is not None:
        percent_ax.set_prop_cycle(color=[
            "tab:red",
            "tab:pink",
            "tab:purple",
            "tab:brown",
            "tab:olive",
            "tab:cyan",
        ])
    if state_ax is not None:
        state_ax.spines["right"].set_position(("outward", 58 if percent_ax is not None else 0))
        state_ax.set_prop_cycle(color=[
            "black",
            "dimgray",
            "slategray",
            "darkslategray",
        ])

    for line in lines:
        if line.axis == "percent":
            target_ax = percent_ax
        elif line.axis == "state":
            target_ax = state_ax
        else:
            target_ax = ax
        assert target_ax is not None
        target_ax.plot(line.x, line.y, label=line.label, linewidth=1.6)

    ax.set_title(title)
    ax.set_xlabel("cycle")
    ax.set_ylabel(ylabel if left_lines else "value")
    ax.grid(True, alpha=0.3)
    if percent_ax is not None:
        percent_ax.set_ylabel("percent")
        percent_ax.set_ylim(0, 100)
    if state_ax is not None:
        state_ax.set_ylabel("state count")

    handles: list[object] = []
    labels: list[str] = []
    for plot_ax in (ax, percent_ax, state_ax):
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


def save_bar_plot(
    output_dir: Path,
    name: str,
    title: str,
    ylabel: str,
    bars: list[Bar],
    show_zero: bool = False,
) -> Path | None:
    bars = [
        bar for bar in bars
        if math.isfinite(bar.value) and (show_zero or bar.value != 0)
    ]
    if not bars:
        return None

    bars = sorted(bars, key=lambda bar: bar.value)
    plt = load_matplotlib()
    fig_height = max(4.2, 0.48 * len(bars) + 1.2)
    fig, ax = plt.subplots(figsize=(11, fig_height))
    labels = [bar.label for bar in bars]
    values_ = [bar.value for bar in bars]
    colors = [bar.color for bar in bars]
    ax.barh(labels, values_, color=colors if any(colors) else None)
    ax.set_title(title)
    ax.set_xlabel(ylabel)
    ax.grid(True, axis="x", alpha=0.3)
    for idx, value in enumerate(values_):
        if "%" in ylabel and abs(value) < 10:
            text = f" {value:,.2f}"
        elif abs(value) < 100:
            text = f" {value:,.1f}"
        else:
            text = f" {value:,.0f}"
        ax.text(value, idx, text, va="center", fontsize="small")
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
        ("pc_cnt", "avg PC lanes"),
        ("if_cnt", "avg fetch lanes"),
        ("id_cnt", "avg decode lanes"),
        ("fb_cnt", "avg frontend/backend lanes"),
        ("fb_consume", "avg backend consume"),
    ):
        add_line(lines, delta_per_core_cycle(data, "frontend", metric), label)
    add_line(lines, delta_ratio(data, "pc", "lanes", "packets"), "avg PC lanes/packet")
    return save_line_plot(
        output_dir, "frontend_supply", "Frontend Supply", "lanes", lines,
        cycle_st, cycle_ed,
    )


def plot_fusion(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    bars: list[Bar] = []
    del cycle_st, cycle_ed
    for metric, label in (
        ("fuse_lui_addi", "LUI + ADDI"),
        ("fuse_auipc_addi", "AUIPC + ADDI"),
        ("fuse_lui_addiw", "LUI + ADDIW"),
        ("fuse_auipc_addiw", "AUIPC + ADDIW"),
        ("fuse_lui_load", "LUI + load"),
        ("fuse_auipc_load", "AUIPC + load"),
        ("fuse_addi_load", "ADDI + load"),
        ("fuse_lui_jalr", "LUI + JALR"),
        ("fuse_auipc_jalr", "AUIPC + JALR"),
    ):
        total = latest_value(data, "fusion_queue", metric)
        if total is not None:
            bars.append(Bar(label, total))
    return save_bar_plot(
        output_dir,
        "fusion",
        "Successful Instruction Fusions By Pattern",
        "total fusions",
        bars,
        show_zero=True,
    )


def plot_branch(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, delta_ratio(data, "spec_ctrl", "correct", "branches", 100.0), "resolved accuracy %")
    add_line(lines, delta_ratio(data, "spec_ctrl", "mispred", "branches", 100.0), "mispredict %")
    add_line(lines, delta_ratio(data, "branch_pred", "tail_taken", "tail_branches", 100.0), "frontend taken-tail %")
    add_line(lines, deltas(data, "spec_ctrl", "recover"), "recoveries")
    add_line(lines, deltas(data, "branch_pred", "ras_predict"), "RAS predictions")
    add_line(lines, deltas(data, "branch_pred", "replacements"), "BTB replacements")
    add_line(
        lines,
        delta_per_core_cycle(data, "spec_ctrl", "busy_cnt"),
        "avg active spec masks",
        axis="state",
    )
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
    add_line(
        lines,
        delta_per_core_cycle(data, "issue_queue", "occupancy"),
        "avg occupancy",
        axis="state",
    )
    add_line(lines, deltas(data, "issue_queue", "inserted"), "inserted / interval")
    add_line(lines, deltas(data, "issue_queue", "rr_issued"), "RR issued / interval")
    add_line(lines, deltas(data, "issue_queue", "full_cycles"), "full cycles / interval")
    add_line(lines, deltas(data, "issue_queue", "no_issue_nonempty"), "nonempty no-issue / interval")
    add_line(lines, values(data, "issue_queue", "free_cnt"), "free entries", axis="state")
    return save_line_plot(
        output_dir, "issue_queue", "Issue Queue Pressure", "entries / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_issue_wait_causes(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, deltas(data, "issue_queue", "wait_rs1"), "wait rs1")
    add_line(lines, deltas(data, "issue_queue", "wait_rs2"), "wait rs2")
    add_line(lines, deltas(data, "issue_queue", "wait_fu"), "wait FU")
    add_line(lines, deltas(data, "issue_queue", "ready_entry_cycles"), "ready")
    return save_stack_plot(
        output_dir, "issue_wait_causes", "Issue Queue Entry-Cycle Breakdown", "entry cycles / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_backend_ladder(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, deltas(data, "dispatch", "dispatched"), "dispatch consumed")
    add_line(lines, deltas(data, "issue_queue", "inserted"), "IQ inserted")
    add_line(lines, sum_sources([
        deltas(data, "issue_queue", "rr_issued"),
    ]), "IQ issued")
    add_line(lines, deltas(data, "reg_read", "consumed"), "reg-read consumed")
    add_line(lines, sum_sources([
        deltas(data, "reg_read", "alu_out"),
        deltas(data, "reg_read", "mul_out"),
        deltas(data, "reg_read", "div_out"),
        deltas(data, "reg_read", "bru_out"),
        deltas(data, "reg_read", "addr_gen_out"),
    ]), "reg-read FU out")
    add_line(lines, deltas(data, "addr_gen", "updates"), "addr-gen updates")
    add_line(lines, sum_sources([
        deltas(data, "completion_buffer", "alu_in"),
        deltas(data, "completion_buffer", "mul_in"),
        deltas(data, "completion_buffer", "div_in"),
        deltas(data, "completion_buffer", "bru_in"),
        deltas(data, "completion_buffer", "lsu_in"),
    ]), "completion-buffer in")
    add_line(lines, deltas(data, "write_back", "rob_completes"), "ROB complete writes")
    add_line(lines, deltas(data, "reorder_buffer", "commits"), "ROB commits")
    return save_line_plot(
        output_dir, "backend_ladder", "Backend Throughput Ladder", "instructions / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_rob_head(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, deltas(data, "reorder_buffer", "head_inc_other"), "head incomplete other")
    add_line(lines, deltas(data, "reorder_buffer", "head_inc_alu"), "head incomplete ALU")
    add_line(lines, deltas(data, "reorder_buffer", "head_inc_mul"), "head incomplete MUL")
    add_line(lines, deltas(data, "reorder_buffer", "head_inc_div"), "head incomplete DIV")
    add_line(lines, deltas(data, "reorder_buffer", "head_inc_unknown"), "head incomplete unknown")
    add_line(lines, deltas(data, "reorder_buffer", "head_inc_ls"), "head incomplete LS")
    add_line(lines, deltas(data, "reorder_buffer", "head_inc_br"), "head incomplete BR")
    add_line(
        lines,
        delta_ratio(data, "reorder_buffer", "head_age_sum", "head_incomplete"),
        "avg head age",
        axis="state",
    )
    add_line(
        lines,
        delta_ratio(
            data,
            "reorder_buffer",
            "head_blocked_young_complete_sum",
            "head_incomplete",
        ),
        "avg younger complete behind head",
        axis="state",
    )
    add_line(lines, values(data, "reorder_buffer", "head_age_max"), "max head age", axis="state")
    add_line(
        lines,
        values(data, "reorder_buffer", "head_blocked_young_complete_max"),
        "max younger complete behind head",
        axis="state",
    )
    return save_line_plot(
        output_dir, "rob_head", "ROB Head Incomplete Breakdown", "cycles / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_rob_occupancy(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(
        lines,
        delta_per_core_cycle(data, "reorder_buffer", "occupancy"),
        "avg occupancy",
        axis="state",
    )
    add_line(lines, deltas(data, "reorder_buffer", "full_cycles"), "full cycles")
    add_line(lines, deltas(data, "reorder_buffer", "dispatches"), "dispatches / interval")
    add_line(lines, deltas(data, "reorder_buffer", "completes"), "completes / interval")
    add_line(lines, deltas(data, "reorder_buffer", "commits"), "commits / interval")
    return save_line_plot(
        output_dir, "rob_occupancy", "ROB Occupancy And Flow", "events / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_completion_buffer(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, delta_per_core_cycle(data, "completion_buffer", "occupancy"), "avg occupancy", axis="state")
    add_line(lines, sum_sources([
        deltas(data, "completion_buffer", "alu_in"),
        deltas(data, "completion_buffer", "mul_in"),
        deltas(data, "completion_buffer", "div_in"),
        deltas(data, "completion_buffer", "bru_in"),
        deltas(data, "completion_buffer", "lsu_in"),
    ]), "total enqueue / interval")
    add_line(lines, deltas(data, "completion_buffer", "out_valid_cnt"), "out valid cycles")
    add_line(lines, deltas(data, "completion_buffer", "out_consume_cnt"), "out consumed")
    add_line(lines, deltas(data, "completion_buffer", "full_cycles"), "full cycles")
    add_line(lines, deltas(data, "completion_buffer", "blocked_inputs"), "blocked FU inputs")
    return save_line_plot(
        output_dir, "completion_buffer", "Completion Buffer Health", "events / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_addr_gen(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, deltas(data, "addr_gen", "input_valid"), "input valid / interval")
    add_line(lines, deltas(data, "addr_gen", "input_consume"), "input consumed / interval")
    add_line(lines, deltas(data, "addr_gen", "updates"), "LSQ addr updates / interval")
    add_line(lines, deltas(data, "addr_gen", "store_data"), "store data updates / interval")
    add_line(lines, deltas(data, "addr_gen", "ctrl_drops"), "control drops / interval")
    return save_line_plot(
        output_dir, "addr_gen", "Address Generation Flow", "events / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_writeback(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, deltas(data, "write_back", "completion_valid_cnt"), "completion valid cycles")
    add_line(lines, deltas(data, "write_back", "completion_consume_cnt"), "completion consumed")
    add_line(lines, deltas(data, "write_back", "rob_completes"), "ROB completes")
    add_line(lines, deltas(data, "write_back", "preg_writes"), "PRF writes")
    add_line(lines, deltas(data, "write_back", "ctrl_drops"), "control drops")
    return save_line_plot(
        output_dir, "writeback", "Writeback Visibility", "events / interval", lines,
        cycle_st, cycle_ed,
    )


def plot_commit_blockers(
    data: dict[str, Series],
    output_dir: Path,
    cycle_st: int | None,
    cycle_ed: int | None,
) -> Path | None:
    lines: list[Line] = []
    add_line(lines, deltas(data, "commit", "head_incomplete"), "head incomplete")
    add_line(lines, deltas(data, "commit", "head_spec"), "head speculative")
    add_line(lines, deltas(data, "commit", "store_wait"), "store wait")
    return save_stack_plot(
        output_dir, "commit_blockers", "No-Commit Cycle Causes", "cycles / interval", lines,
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
    add_line(lines, delta_per_core_cycle(data, "load_store_queue", "occupancy"), "avg occupancy")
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
    bars: list[Bar] = []
    for tag_pattern, metric, label in (
        (r"alu\[\d+\]", "alu_busy", "ALU"),
        (r"mul\[\d+\]", "mul_busy", "MUL"),
        (r"div\[\d+\]", "div_busy", "DIV"),
        (r"bru\[\d+\]", "bru_busy", "BRU"),
        (r"lsu\[\d+\]", "lsu_busy", "LSU"),
    ):
        percent = fu_busy_percent(data, tag_pattern, cycle_st, cycle_ed)
        if percent is None:
            numerator = summary_value(data, "backend", metric, cycle_st, cycle_ed)
            denominator = summary_value(data, "backend", f"{metric}_total", cycle_st, cycle_ed)
            if numerator is not None and denominator is not None and denominator > 0:
                percent = numerator * 100.0 / denominator
        if percent is not None:
            bars.append(Bar(label, percent))
    return save_bar_plot(
        output_dir,
        "backend_busy",
        "Average Functional-Unit Busy Percentage",
        "busy %",
        bars,
        show_zero=True,
    )


DEFAULT_PLOTS: tuple[PlotFunc, ...] = (
    plot_throughput,
    plot_commit_width,
    plot_frontend,
    plot_fusion,
    plot_branch,
    plot_dispatch_stalls,
    plot_issue_queue,
    plot_issue_wait_causes,
    plot_backend_ladder,
    plot_rob_head,
    plot_rob_occupancy,
    plot_completion_buffer,
    plot_addr_gen,
    plot_writeback,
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
