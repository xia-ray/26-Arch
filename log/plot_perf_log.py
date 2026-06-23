#!/usr/bin/env python3
"""Plot the current core performance log format.

The new perf log uses hierarchical instance tags:

    [10000] [TOP.SimTop.core_i.backend_i.dispatch_i] in_cnt=2 out_cnt=0
    [10000] [TOP.SimTop.core_i.backend_i.unnamedblk1] alu_busy=0/1

This script canonicalizes those tags into short names such as ``dispatch`` and
``backend``.  Ratio values like ``alu_busy=0/1`` are parsed as three metrics:
``alu_busy`` (numerator), ``alu_busy_total`` (denominator), and
``alu_busy_pct``.
"""

from __future__ import annotations

import argparse
import math
import os
import re
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path


LINE_RE = re.compile(r"^\[(\d+)\]\s+\[(.*)\]\s*(.*)$")
KEY_VALUE_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_.]*)=([^\s]+)")
RATIO_RE = re.compile(r"^(-?\d+)/(-?\d+)$")


@dataclass
class Series:
    times: list[int] = field(default_factory=list)
    samples: list[int] = field(default_factory=list)
    values: dict[str, list[float]] = field(default_factory=lambda: defaultdict(list))
    raw_tags: set[str] = field(default_factory=set)


@dataclass(frozen=True)
class MetricRef:
    tag: str
    metric: str
    label: str


@dataclass(frozen=True)
class Chart:
    name: str
    title: str
    ylabel: str
    metrics: tuple[MetricRef, ...]


def default_input_path() -> Path:
    return Path(__file__).with_name("perf_log.log")


def default_output_dir() -> Path:
    return Path(__file__).with_name("perf_plots")


def clean_component(component: str) -> str:
    if component.endswith("_i"):
        component = component[:-2]
    return component


def canonical_tag(raw_tag: str) -> str:
    tag = raw_tag
    tag = re.sub(r"^TOP\.SimTop\.core_i\.?", "", tag)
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
                (numerator / denominator) * 100.0 if denominator != 0 else math.nan
            )
            continue

        value = parse_scalar(raw_value)
        if value is not None and math.isfinite(value):
            parsed[key] = value
    return parsed


def add_sample(series: Series, time: int, parsed: dict[str, float]) -> None:
    if series.times and series.times[-1] == time:
        for key, value in parsed.items():
            if key not in series.values:
                series.values[key] = [math.nan] * len(series.times)
            series.values[key][-1] = value
        return

    series.times.append(time)
    series.samples.append(len(series.samples))
    for values in series.values.values():
        values.append(math.nan)
    for key, value in parsed.items():
        if key not in series.values:
            series.values[key] = [math.nan] * (len(series.times) - 1)
            series.values[key].append(value)
        else:
            series.values[key][-1] = value


def parse_perf_log(path: Path) -> dict[str, Series]:
    data: dict[str, Series] = {}
    with path.open("r", encoding="utf-8") as log_file:
        for line in log_file:
            match = LINE_RE.match(line.strip())
            if match is None:
                continue

            time = int(match.group(1))
            raw_tag = match.group(2)
            payload = match.group(3)
            parsed = parse_payload(payload)
            if not parsed:
                continue

            tag = canonical_tag(raw_tag)
            series = data.setdefault(tag, Series())
            series.raw_tags.add(raw_tag)
            add_sample(series, time, parsed)
    return data


def choose_x(series: Series, mode: str) -> tuple[list[int], str]:
    if mode == "sample":
        return series.samples, "sample"
    if mode == "time":
        return series.times, "time"
    if len(set(series.times)) > 1:
        return series.times, "time"
    return series.samples, "sample"


def finite_points(x_values: list[int], y_values: list[float]) -> tuple[list[int], list[float]]:
    x_plot: list[int] = []
    y_plot: list[float] = []
    for x_value, y_value in zip(x_values, y_values):
        if math.isfinite(y_value):
            x_plot.append(x_value)
            y_plot.append(y_value)
    return x_plot, y_plot


def metric_selected(tag: str, metric: str, requested: list[str] | None) -> bool:
    if requested is None:
        return True
    return metric in requested or f"{tag}.{metric}" in requested


def selected_tags(all_tags: list[str], requested: list[str] | None) -> list[str]:
    if requested is None:
        return all_tags
    requested_set = set(requested)
    return [tag for tag in all_tags if tag in requested_set]


def safe_filename(name: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", name).strip("_") or "plot"


def default_charts() -> tuple[Chart, ...]:
    return (
        Chart(
            name="pipeline_overview",
            title="Pipeline Overview",
            ylabel="packets / sample",
            metrics=(
                MetricRef("frontend", "pc_cnt", "PC"),
                MetricRef("frontend", "if_cnt", "IF/ID"),
                MetricRef("frontend", "id_cnt", "ID/Fusion"),
                MetricRef("frontend", "fb_cnt", "Frontend/Backend"),
                MetricRef("backend", "dispatch_cnt", "Dispatch"),
                MetricRef("backend", "iq_rr_cnt", "IQ->RR"),
                MetricRef("backend", "iq_lsu_cnt", "IQ->LSU"),
                MetricRef("backend", "wb_cnt", "Completion/WB"),
                MetricRef("backend", "commit_cnt", "Commit"),
            ),
        ),
        Chart(
            name="queue_occupancy",
            title="Queue And Buffer Occupancy",
            ylabel="entries",
            metrics=(
                MetricRef("fusion_queue", "occupancy", "Fusion queue"),
                MetricRef("issue_queue", "occupancy", "Issue queue"),
                MetricRef("reorder_buffer", "occupancy", "ROB"),
                MetricRef("load_store_queue", "occupancy", "LSQ"),
                MetricRef("completion_buffer", "occupancy", "Completion buffer"),
            ),
        ),
        Chart(
            name="backend_busy",
            title="Backend Busy Channels",
            ylabel="busy %",
            metrics=(
                MetricRef("backend", "alu_busy_pct", "ALU"),
                MetricRef("backend", "mul_busy_pct", "MUL"),
                MetricRef("backend", "div_busy_pct", "DIV"),
                MetricRef("backend", "bru_busy_pct", "BRU"),
                MetricRef("backend", "lsu_busy_pct", "LSU"),
            ),
        ),
        Chart(
            name="memory",
            title="Memory System",
            ylabel="activity",
            metrics=(
                MetricRef("mem_adapter", "busy", "Memory adapter busy"),
                MetricRef("mem_adapter", "ibus", "IBUS request"),
                MetricRef("mem_adapter", "dbus", "DBUS request"),
                MetricRef("mem_adapter", "mem", "External request"),
                MetricRef("mem_adapter", "data_ok", "External done"),
                MetricRef("icache", "busy", "I-cache busy"),
                MetricRef("dcache", "busy", "D-cache busy"),
                MetricRef("dcache", "dbus", "D-cache DBUS"),
            ),
        ),
        Chart(
            name="branch",
            title="Branch And Speculation",
            ylabel="activity",
            metrics=(
                MetricRef("branch_pred", "update", "Predictor update"),
                MetricRef("branch_pred", "tail_br", "Predicted branch tail"),
                MetricRef("branch_pred", "use_rd", "Redirect prediction"),
                MetricRef("spec_ctrl", "busy_cnt", "Spec masks busy"),
                MetricRef("spec_ctrl", "ctrl", "Pipeline control"),
                MetricRef("bru[0]", "br_valid", "BRU request"),
                MetricRef("bru[0]", "br_done", "BRU done"),
            ),
        ),
        Chart(
            name="writeback_commit",
            title="Writeback And Commit",
            ylabel="packets / activity",
            metrics=(
                MetricRef("completion_buffer", "out_valid", "Completion out valid"),
                MetricRef("completion_buffer", "out_consume", "Completion out consume"),
                MetricRef("write_back", "rob_complete_cnt", "ROB complete"),
                MetricRef("write_back", "preg_write0", "PRF write lane 0"),
                MetricRef("commit", "rob_valid", "Commit visible"),
                MetricRef("commit", "rob_cmt", "Committed"),
                MetricRef("commit", "store0", "Store commit lane 0"),
            ),
        ),
    )


def load_matplotlib():
    os.environ.setdefault("MPLCONFIGDIR", "/tmp/matplotlib")
    try:
        import matplotlib.pyplot as plt
    except ImportError as exc:  # pragma: no cover - depends on local environment.
        raise SystemExit(
            "matplotlib is required. Install it with: python3 -m pip install matplotlib"
        ) from exc
    return plt


def plot_chart(
    chart: Chart,
    data: dict[str, Series],
    output_dir: Path,
    x_mode: str,
    tags: list[str] | None,
    metrics: list[str] | None,
) -> Path | None:
    if tags is not None and not any(ref.tag in tags for ref in chart.metrics):
        return None

    plt = load_matplotlib()
    lines: list[tuple[list[int], list[float], str]] = []
    for ref in chart.metrics:
        if tags is not None and ref.tag not in tags:
            continue
        if not metric_selected(ref.tag, ref.metric, metrics):
            continue

        series = data.get(ref.tag)
        if series is None:
            continue
        values = series.values.get(ref.metric)
        if values is None:
            continue

        x_values, _ = choose_x(series, x_mode)
        x_plot, y_plot = finite_points(x_values, values)
        if x_plot:
            lines.append((x_plot, y_plot, ref.label))

    if not lines:
        return None

    fig, ax = plt.subplots(figsize=(12, 6))
    for x_plot, y_plot, label in lines:
        ax.plot(x_plot, y_plot, label=label, linewidth=1.5)
    ax.set_title(chart.title)
    ax.set_xlabel("time" if x_mode == "time" else "sample")
    ax.set_ylabel(chart.ylabel)
    ax.grid(True, alpha=0.3)
    ax.legend(loc="best", fontsize="small")
    fig.tight_layout()

    output_path = output_dir / f"{chart.name}.png"
    fig.savefig(output_path, dpi=140)
    plt.close(fig)
    return output_path


def plot_raw_tag(
    tag: str,
    series: Series,
    output_dir: Path,
    x_mode: str,
    metrics: list[str] | None,
) -> Path | None:
    selected_metrics = [
        metric for metric in sorted(series.values)
        if metric_selected(tag, metric, metrics)
    ]
    if not selected_metrics:
        return None

    plt = load_matplotlib()
    x_values, x_label = choose_x(series, x_mode)
    fig, ax = plt.subplots(figsize=(12, 7))
    plotted = 0
    for metric in selected_metrics:
        x_plot, y_plot = finite_points(x_values, series.values[metric])
        if not x_plot:
            continue
        ax.plot(x_plot, y_plot, label=metric, linewidth=1.4)
        plotted += 1

    if plotted == 0:
        plt.close(fig)
        return None

    ax.set_title(f"{tag} performance")
    ax.set_xlabel(x_label)
    ax.set_ylabel("value")
    ax.grid(True, alpha=0.3)
    ax.legend(loc="best", fontsize="small")
    fig.tight_layout()

    output_path = output_dir / f"{safe_filename(tag)}.png"
    fig.savefig(output_path, dpi=140)
    plt.close(fig)
    return output_path


def print_tag_summary(data: dict[str, Series]) -> None:
    for tag in sorted(data):
        metrics = " ".join(sorted(data[tag].values))
        raw_count = len(data[tag].raw_tags)
        raw_note = f" ({raw_count} raw tags)" if raw_count > 1 else ""
        print(f"{tag}{raw_note}: {metrics}")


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
        help="Only plot these canonical tags, for example: --tags backend issue_queue.",
    )
    parser.add_argument(
        "--metrics",
        nargs="+",
        default=None,
        help="Only plot these metrics. Qualified names like backend.commit_cnt also work.",
    )
    parser.add_argument(
        "--x-axis",
        choices=("auto", "time", "sample"),
        default="auto",
        help="X axis source. Auto uses time unless all samples share one timestamp.",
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
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    data = parse_perf_log(args.input)
    if not data:
        raise SystemExit(f"No perf samples found in {args.input}")

    if args.list_tags:
        print_tag_summary(data)
        return

    args.output_dir.mkdir(parents=True, exist_ok=True)
    output_paths: list[Path] = []
    if args.raw:
        for tag in selected_tags(sorted(data), args.tags):
            output_path = plot_raw_tag(tag, data[tag], args.output_dir, args.x_axis, args.metrics)
            if output_path is not None:
                output_paths.append(output_path)
    else:
        for chart in default_charts():
            output_path = plot_chart(
                chart,
                data,
                args.output_dir,
                args.x_axis,
                args.tags,
                args.metrics,
            )
            if output_path is not None:
                output_paths.append(output_path)

    if not output_paths:
        raise SystemExit("No plots were generated. Try --list-tags or --raw.")

    print(f"Wrote {len(output_paths)} plot(s) to {args.output_dir}")
    for output_path in output_paths:
        print(output_path)


if __name__ == "__main__":
    main()
