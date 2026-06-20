#!/usr/bin/env python3
"""Analyze and plot periodic CPU performance logs.

The perf log format is emitted by core_log_pkg::perf_log:

    [1000] [core] cycle=100 instr=42 ipc_milli=420

By default this script writes curated performance charts: throughput, cache hit
rates, memory traffic, queue pressure, and branch prediction quality.  Use
--raw to emit one generic plot per tag.
"""

from __future__ import annotations

import argparse
import math
import re
from collections import defaultdict
from dataclasses import dataclass, field
from pathlib import Path


LINE_RE = re.compile(r"^\[(\d+)\]\s+\[([^\]]+)\]\s*(.*)$")
KEY_VALUE_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_.]*)=([^\s]+)")


@dataclass
class Series:
    times: list[int] = field(default_factory=list)
    samples: list[int] = field(default_factory=list)
    values: dict[str, list[float]] = field(default_factory=lambda: defaultdict(list))


@dataclass(frozen=True)
class MetricRef:
    tag: str
    metric: str
    label: str
    kind: str = "value"


@dataclass(frozen=True)
class Chart:
    name: str
    title: str
    ylabel: str
    metrics: tuple[MetricRef, ...]


@dataclass(frozen=True)
class StackChart:
    name: str
    title: str
    tag: str
    metrics: tuple[MetricRef, ...]


def default_input_path() -> Path:
    return Path(__file__).with_name("perf_log.log")


def default_output_dir() -> Path:
    return Path(__file__).with_name("perf_plots")


def parse_number(raw: str) -> float | None:
    try:
        if raw.startswith(("0x", "0X")):
            return float(int(raw, 16))
        if any(ch in raw for ch in ".eE"):
            return float(raw)
        # SV logs often print hex without a 0x prefix for addresses.  Treat
        # values containing hex digits as hex; plain digit strings stay decimal.
        if any(ch in raw.lower() for ch in "abcdef"):
            return float(int(raw, 16))
        return float(int(raw, 10))
    except ValueError:
        return None


def parse_perf_log(path: Path) -> dict[str, Series]:
    series_by_tag: dict[str, Series] = {}
    sample_idx_by_tag: dict[str, int] = defaultdict(int)

    with path.open("r", encoding="utf-8") as log_file:
        for line in log_file:
            match = LINE_RE.match(line.strip())
            if match is None:
                continue

            time = int(match.group(1))
            tag = match.group(2)
            payload = match.group(3)
            parsed: dict[str, float] = {}

            for key, raw_value in KEY_VALUE_RE.findall(payload):
                value = parse_number(raw_value)
                if value is not None and math.isfinite(value):
                    parsed[key] = value

            if not parsed:
                continue

            series = series_by_tag.setdefault(tag, Series())
            series.times.append(time)
            series.samples.append(sample_idx_by_tag[tag])
            sample_idx_by_tag[tag] += 1

            existing_keys = set(series.values.keys())
            new_keys = set(parsed.keys())
            for key in existing_keys - new_keys:
                series.values[key].append(math.nan)
            for key in new_keys - existing_keys:
                series.values[key].extend([math.nan] * (len(series.times) - 1))
            for key in new_keys:
                series.values[key].append(parsed[key])

    return series_by_tag


def select_tags(all_tags: list[str], requested: list[str] | None) -> list[str]:
    if not requested:
        return all_tags
    requested_set = set(requested)
    return [tag for tag in all_tags if tag in requested_set]


def metric_selected(tag: str, metric: str, requested: list[str] | None) -> bool:
    if not requested:
        return True
    return metric in requested or f"{tag}.{metric}" in requested


def choose_x(series: Series, mode: str) -> tuple[list[int], str]:
    if mode == "sample":
        return series.samples, "sample"
    if mode == "time":
        return series.times, "time"

    # Auto: use timestamps when they carry information, otherwise fall back to
    # sample index.  This keeps reset-time bursts readable.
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


def rate_values(values: list[float]) -> list[float]:
    rates: list[float] = [math.nan]
    for prev, curr in zip(values, values[1:]):
        if math.isfinite(prev) and math.isfinite(curr):
            rates.append(curr - prev)
        else:
            rates.append(math.nan)
    return rates


def ratio_values(numer: list[float], denom: list[float], scale: float = 1.0) -> list[float]:
    ratios: list[float] = []
    for numerator, denominator in zip(numer, denom):
        if math.isfinite(numerator) and math.isfinite(denominator) and denominator != 0:
            ratios.append((numerator / denominator) * scale)
        else:
            ratios.append(math.nan)
    return ratios


def sum_values(lhs: list[float], rhs: list[float]) -> list[float]:
    result: list[float] = []
    for left, right in zip(lhs, rhs):
        if math.isfinite(left) and math.isfinite(right):
            result.append(left + right)
        else:
            result.append(math.nan)
    return result


def get_metric(data: dict[str, Series], tag: str, metric: str) -> list[float] | None:
    series = data.get(tag)
    if series is None:
        return None
    return series.values.get(metric)


def derive_metric(data: dict[str, Series], ref: MetricRef) -> tuple[Series, list[float]] | None:
    series = data.get(ref.tag)
    if series is None:
        return None

    values = get_metric(data, ref.tag, ref.metric)
    if values is not None:
        if ref.kind == "rate":
            return series, rate_values(values)
        if ref.kind == "ipc":
            return series, [value / 1000.0 if math.isfinite(value) else math.nan for value in values]
        return series, values

    if ref.metric in ("icache_hit_rate", "dcache_hit_rate"):
        hit = get_metric(data, ref.tag, "hit")
        miss = get_metric(data, ref.tag, "miss")
        if hit is None or miss is None:
            return None
        hit_rate = ratio_values(rate_values(hit), sum_values(rate_values(hit), rate_values(miss)), 100.0)
        return series, hit_rate

    if ref.metric == "branch_accuracy":
        correct = get_metric(data, ref.tag, "correct")
        incorrect = get_metric(data, ref.tag, "incorrect")
        if correct is None or incorrect is None:
            return None
        accuracy = ratio_values(
            rate_values(correct),
            sum_values(rate_values(correct), rate_values(incorrect)),
            100.0,
        )
        return series, accuracy

    return None


def default_charts() -> tuple[Chart, ...]:
    return (
        Chart(
            name="throughput",
            title="Core Throughput",
            ylabel="instructions / sample",
            metrics=(
                MetricRef("core", "instr", "committed instructions", "rate"),
                MetricRef("core", "ipc_milli", "IPC", "ipc"),
            ),
        ),
        Chart(
            name="frontend_cache",
            title="Frontend Cache",
            ylabel="rate / percent",
            metrics=(
                MetricRef("icache", "hit", "i-cache hits", "rate"),
                MetricRef("icache", "miss", "i-cache misses", "rate"),
                MetricRef("icache", "icache_hit_rate", "i-cache hit rate %"),
            ),
        ),
        Chart(
            name="data_cache",
            title="Data Cache",
            ylabel="rate / percent",
            metrics=(
                MetricRef("dcache", "hit", "d-cache hits", "rate"),
                MetricRef("dcache", "miss", "d-cache misses", "rate"),
                MetricRef("dcache", "dcache_hit_rate", "d-cache hit rate %"),
            ),
        ),
        Chart(
            name="memory_traffic",
            title="Memory Adapter Traffic",
            ylabel="requests / sample",
            metrics=(
                MetricRef("mem_adapter", "icache_mem", "i-cache memory grants", "rate"),
                MetricRef("mem_adapter", "dcache_mem", "d-cache memory grants", "rate"),
                MetricRef("mem_adapter", "read_req", "LSU read requests", "rate"),
                MetricRef("mem_adapter", "write_req", "store write requests", "rate"),
                MetricRef("mem_adapter", "dbus_done", "external bus completions", "rate"),
            ),
        ),
        Chart(
            name="pipeline_pressure",
            title="Dispatch And Issue Pressure",
            ylabel="events / sample",
            metrics=(
                MetricRef("dispatch", "dispatch", "dispatch accepted", "rate"),
                MetricRef("dispatch", "stall", "dispatch stalled", "rate"),
                MetricRef("issue_queue", "regist", "IQ inserts", "rate"),
                MetricRef("issue_queue", "regist_stall", "IQ insert stalls", "rate"),
                MetricRef("issue_queue", "issue", "IQ issues", "rate"),
                MetricRef("issue_queue", "issue_stall", "IQ issue stalls", "rate"),
            ),
        ),
        Chart(
            name="load_store",
            title="Load/Store Behavior",
            ylabel="events / sample",
            metrics=(
                MetricRef("load_store_queue", "regist", "LSQ alloc", "rate"),
                MetricRef("load_store_queue", "free", "LSQ retire", "rate"),
                MetricRef("load_store_queue", "addr_sync", "address ready", "rate"),
                MetricRef("load_store_queue", "data_sync", "data ready", "rate"),
                MetricRef("load_store_queue", "fwd_req", "forward checks", "rate"),
                MetricRef("load_store_queue", "fwd_hit", "forward hits", "rate"),
                MetricRef("lsu", "load_mem", "loads to memory", "rate"),
                MetricRef("lsu", "load_fwd", "loads forwarded", "rate"),
                MetricRef("lsu", "stall", "LSU stalls", "rate"),
            ),
        ),
        Chart(
            name="completion_commit",
            title="Completion And Commit",
            ylabel="events / sample",
            metrics=(
                MetricRef("completion_buffer", "push", "completion pushes", "rate"),
                MetricRef("completion_buffer", "pop", "completion pops", "rate"),
                MetricRef("completion_buffer", "full_stall", "completion full stalls", "rate"),
                MetricRef("commit", "normal", "normal commits", "rate"),
                MetricRef("commit", "load", "load commits", "rate"),
                MetricRef("commit", "store", "store commits", "rate"),
                MetricRef("commit", "stall", "commit stalls", "rate"),
            ),
        ),
        Chart(
            name="branch_prediction",
            title="Branch Prediction",
            ylabel="branches / sample or percent",
            metrics=(
                MetricRef("branch_pred", "correct", "correct predictions", "rate"),
                MetricRef("branch_pred", "incorrect", "incorrect predictions", "rate"),
                MetricRef("branch_pred", "branch_accuracy", "accuracy %"),
            ),
        ),
    )


def default_stack_charts() -> tuple[StackChart, ...]:
    return (
        StackChart(
            name="issue_queue_stack",
            title="Issue Queue Occupancy By Instruction Type",
            tag="issue_queue",
            metrics=(
                MetricRef("issue_queue", "iq_alu", "ALU"),
                MetricRef("issue_queue", "iq_mul", "MUL"),
                MetricRef("issue_queue", "iq_div", "DIV"),
                MetricRef("issue_queue", "iq_ls", "Load/Store"),
                MetricRef("issue_queue", "iq_br", "Branch"),
            ),
        ),
    )


def chart_selected(chart: Chart, tags: list[str] | None, metrics: list[str] | None) -> bool:
    if tags and not any(metric.tag in tags for metric in chart.metrics):
        return False
    if metrics and not any(
        metric.metric in metrics or f"{metric.tag}.{metric.metric}" in metrics
        for metric in chart.metrics
    ):
        return False
    return True


def set_reasonable_ylim(ax: object, y_values: list[float], percent_axis: bool) -> None:
    finite = [value for value in y_values if math.isfinite(value)]
    if not finite:
        return
    ymin = min(finite)
    ymax = max(finite)
    if percent_axis:
        ax.set_ylim(-2, 102)
        return
    if ymin == ymax:
        pad = 1.0 if ymin == 0 else abs(ymin) * 0.1
        ax.set_ylim(ymin - pad, ymax + pad)
        return
    pad = (ymax - ymin) * 0.08
    ax.set_ylim(ymin - pad, ymax + pad)


def plot_chart(
    chart: Chart,
    data: dict[str, Series],
    output_dir: Path,
    x_mode: str,
    tags: list[str] | None,
    metrics: list[str] | None,
) -> Path | None:
    try:
        import matplotlib.pyplot as plt
    except ImportError as exc:  # pragma: no cover - depends on local environment.
        raise SystemExit(
            "matplotlib is required. Install it with your Python environment's "
            "package manager, for example: python3 -m pip install matplotlib"
        ) from exc

    if not chart_selected(chart, tags, metrics):
        return None

    rate_lines: list[tuple[list[int], list[float], str]] = []
    ratio_lines: list[tuple[list[int], list[float], str]] = []
    value_lines: list[tuple[list[int], list[float], str]] = []

    for ref in chart.metrics:
        if tags and ref.tag not in tags:
            continue
        if metrics and not metric_selected(ref.tag, ref.metric, metrics):
            continue
        derived = derive_metric(data, ref)
        if derived is None:
            continue
        series, values = derived
        x_values, _ = choose_x(series, x_mode)
        x_plot, y_plot = finite_points(x_values, values)
        if not x_plot:
            continue
        if (
            ref.kind == "ipc"
            or ref.metric.endswith("_rate")
            or "accuracy" in ref.metric
            or ref.label.endswith("%")
        ):
            ratio_lines.append((x_plot, y_plot, ref.label))
        elif ref.kind == "rate":
            rate_lines.append((x_plot, y_plot, ref.label))
        else:
            value_lines.append((x_plot, y_plot, ref.label))

    panels = [
        ("events / sample", rate_lines, False),
        ("ratio / percent", ratio_lines, True),
        ("value", value_lines, False),
    ]
    panels = [panel for panel in panels if panel[1]]

    if not panels:
        return None

    fig, axes = plt.subplots(
        len(panels),
        1,
        figsize=(12, 3.4 * len(panels) + 1.2),
        sharex=False,
        squeeze=False,
    )
    fig.suptitle(chart.title)

    for ax, (ylabel, lines, percent_axis) in zip(axes[:, 0], panels):
        all_y: list[float] = []
        for x_plot, y_plot, label in lines:
            linestyle = "--" if percent_axis else "-"
            ax.plot(x_plot, y_plot, label=label, linewidth=1.5, linestyle=linestyle)
            all_y.extend(y_plot)
        ax.set_ylabel(ylabel)
        ax.set_xlabel("time" if x_mode == "time" else "sample")
        ax.grid(True, alpha=0.3)
        ax.legend(loc="best", fontsize="small")
        set_reasonable_ylim(ax, all_y, percent_axis=percent_axis)

    fig.tight_layout()

    output_path = output_dir / f"{chart.name}.png"
    fig.savefig(output_path, dpi=140)
    plt.close(fig)
    return output_path


def plot_stack_chart(
    chart: StackChart,
    data: dict[str, Series],
    output_dir: Path,
    x_mode: str,
    tags: list[str] | None,
    metrics: list[str] | None,
) -> Path | None:
    try:
        import matplotlib.pyplot as plt
    except ImportError as exc:  # pragma: no cover - depends on local environment.
        raise SystemExit(
            "matplotlib is required. Install it with your Python environment's "
            "package manager, for example: python3 -m pip install matplotlib"
        ) from exc

    if tags and chart.tag not in tags:
        return None

    series = data.get(chart.tag)
    if series is None:
        return None

    selected = [
        metric for metric in chart.metrics if metrics is None or metric_selected(
            metric.tag, metric.metric, metrics
        )
    ]
    if not selected:
        return None

    x_values, x_label = choose_x(series, x_mode)
    y_values: list[list[float]] = []
    labels: list[str] = []

    for metric in selected:
        values = get_metric(data, metric.tag, metric.metric)
        if values is None:
            continue
        y_values.append([value if math.isfinite(value) else 0.0 for value in values])
        labels.append(metric.label)

    if not y_values:
        return None

    totals = [sum(values) for values in zip(*y_values)]
    fig, (stack_ax, total_ax) = plt.subplots(
        2,
        1,
        figsize=(12, 8),
        sharex=True,
        gridspec_kw={"height_ratios": [3, 1]},
    )
    fig.suptitle(chart.title)

    stack_ax.stackplot(x_values, *y_values, labels=labels, alpha=0.88)
    stack_ax.set_ylabel("entries")
    stack_ax.grid(True, alpha=0.3)
    stack_ax.legend(loc="upper left", fontsize="small", ncol=3)
    stack_ax.set_ylim(0, max(totals) + 1 if totals else 1)

    total_ax.plot(x_values, totals, color="black", linewidth=1.5, label="total")
    total_ax.set_ylabel("total")
    total_ax.set_xlabel(x_label)
    total_ax.grid(True, alpha=0.3)
    total_ax.legend(loc="best", fontsize="small")
    total_ax.set_ylim(0, max(totals) + 1 if totals else 1)

    fig.tight_layout()
    output_path = output_dir / f"{chart.name}.png"
    fig.savefig(output_path, dpi=140)
    plt.close(fig)
    return output_path


def plot_tag(
    tag: str,
    series: Series,
    output_dir: Path,
    x_mode: str,
    metrics: list[str] | None,
    rates: bool,
) -> Path | None:
    try:
        import matplotlib.pyplot as plt
    except ImportError as exc:  # pragma: no cover - depends on local environment.
        raise SystemExit(
            "matplotlib is required. Install it with your Python environment's "
            "package manager, for example: python3 -m pip install matplotlib"
        ) from exc

    selected_metrics = [
        metric
        for metric in sorted(series.values.keys())
        if metric_selected(tag, metric, metrics)
    ]
    if not selected_metrics:
        return None

    x_values, x_label = choose_x(series, x_mode)
    plt.figure(figsize=(12, 7))
    plotted = 0

    for metric in selected_metrics:
        values = rate_values(series.values[metric]) if rates else series.values[metric]
        x_plot, y_plot = finite_points(x_values, values)
        if not x_plot:
            continue
        plt.plot(x_plot, y_plot, label=metric, linewidth=1.4)
        plotted += 1

    if plotted == 0:
        plt.close()
        return None

    title_suffix = "rates" if rates else "values"
    plt.title(f"{tag} perf {title_suffix}")
    plt.xlabel(x_label)
    plt.ylabel("delta" if rates else "value")
    plt.grid(True, alpha=0.3)
    plt.legend(loc="best", fontsize="small")
    plt.tight_layout()

    output_path = output_dir / f"{tag}_{title_suffix}.png"
    plt.savefig(output_path, dpi=140)
    plt.close()
    return output_path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Analyze and plot log/perf_log.log.")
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
        help="Only plot these tags, for example: --tags core icache dcache.",
    )
    parser.add_argument(
        "--metrics",
        nargs="+",
        default=None,
        help=(
            "Only plot these metrics. Use either metric names like hit miss, "
            "or qualified names like icache.hit dcache.miss."
        ),
    )
    parser.add_argument(
        "--x-axis",
        choices=("auto", "time", "sample"),
        default="auto",
        help="X axis source. Auto uses time unless all samples have one timestamp.",
    )
    parser.add_argument(
        "--rates",
        action="store_true",
        help="With --raw, plot per-sample deltas instead of raw counter values.",
    )
    parser.add_argument(
        "--raw",
        action="store_true",
        help="Emit one generic plot per tag instead of curated analysis charts.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    data = parse_perf_log(args.input)
    if not data:
        raise SystemExit(f"No perf samples found in {args.input}")

    args.output_dir.mkdir(parents=True, exist_ok=True)
    output_paths: list[Path] = []
    if args.raw:
        for tag in select_tags(sorted(data.keys()), args.tags):
            output_path = plot_tag(
                tag,
                data[tag],
                args.output_dir,
                args.x_axis,
                args.metrics,
                args.rates,
            )
            if output_path is not None:
                output_paths.append(output_path)
    else:
        for chart in default_stack_charts():
            output_path = plot_stack_chart(
                chart,
                data,
                args.output_dir,
                args.x_axis,
                args.tags,
                args.metrics,
            )
            if output_path is not None:
                output_paths.append(output_path)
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
        raise SystemExit("No plots were generated. Check --tags/--metrics filters.")

    print(f"Wrote {len(output_paths)} plot(s) to {args.output_dir}")
    for output_path in output_paths:
        print(output_path)


if __name__ == "__main__":
    main()
