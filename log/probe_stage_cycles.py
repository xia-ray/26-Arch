#!/usr/bin/env python3
"""Measure isolated probe-instruction residency from cpu_log.log.

The companion assembly test places labels named ``probe_*`` on the real
instructions and separates them with long nop gaps.  This script reads the
generated objdump text to discover those PCs, then scans cpu_log.log for the
pipeline records that currently expose a PC or a ROB index.

Some backend stages do not currently log a PC/ROB identifier.  Those stages are
reported as unobserved instead of guessed.
"""

from __future__ import annotations

import argparse
import csv
import re
from dataclasses import dataclass, field
from pathlib import Path


DEFAULT_LOG = Path(__file__).with_name("cpu_log.log")
DEFAULT_DUMP = (
    Path(__file__).resolve().parents[1]
    / "ready-to-run"
    / "custom"
    / "pipeline-probe-test.txt"
)

LINE_RE = re.compile(r"^\[(\d+)\]\s+\[([^\]]+)\]\s*(.*)$")
KV_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_]*)=([^\s]+)")
LABEL_RE = re.compile(r"^\s*([0-9a-fA-F]+)\s+<([^>]+)>:")
INSTR_RE = re.compile(r"^\s*([0-9a-fA-F]+):\s+([0-9a-fA-F]{8})\s+(.+)$")

STAGES = (
    "pc",
    "fetch",
    "decode",
    "dispatch",
    "reg_read",
    "iq_insert",
    "iq_select",
    "addr_gen",
    "lsu_exec",
    "alu_exec",
    "mul_exec",
    "div_exec",
    "bru_exec",
    "write_back",
    "commit",
)

STAGE_LABELS = {
    "pc": "PC",
    "fetch": "Fetch",
    "decode": "Decode",
    "dispatch": "Dispatch",
    "reg_read": "Reg Read",
    "iq_insert": "IQ Insert",
    "iq_select": "IQ Select",
    "addr_gen": "Addr Gen",
    "lsu_exec": "LSU",
    "alu_exec": "ALU",
    "mul_exec": "MUL",
    "div_exec": "DIV",
    "bru_exec": "BRU",
    "write_back": "Write Back",
    "commit": "Commit",
}

UNOBSERVED_STAGES = (
    "fusion queue PC",
)


@dataclass
class Probe:
    name: str
    pc: int
    instr_word: str = ""
    asm: str = ""


@dataclass
class ProbeStats:
    cycles: dict[str, set[int]] = field(default_factory=lambda: {stage: set() for stage in STAGES})

    def add(self, stage: str, cycle: int) -> None:
        if stage in self.cycles:
            self.cycles[stage].add(cycle)

    def count(self, stage: str) -> int:
        return len(self.cycles[stage])

    def first(self, stage: str) -> int | None:
        values = self.cycles[stage]
        return min(values) if values else None

    def last(self, stage: str) -> int | None:
        values = self.cycles[stage]
        return max(values) if values else None


def parse_int(value: str | None, default: int = 0) -> int:
    if value is None:
        return default
    value = value.strip()
    try:
        if any(c in value.lower() for c in "abcdef") or value.startswith(("0x", "0X")):
            return int(value, 16)
        return int(value, 10)
    except ValueError:
        return default


def parse_hex(value: str | None, default: int = 0) -> int:
    if value is None:
        return default
    try:
        return int(value.strip().removeprefix("0x").removeprefix("0X"), 16)
    except ValueError:
        return default


def parse_bool(value: str | None) -> bool:
    return parse_int(value) != 0


def parse_fields(payload: str) -> dict[str, str]:
    return {match.group(1): match.group(2) for match in KV_RE.finditer(payload)}


def parse_probe_dump(path: Path) -> list[Probe]:
    probes: list[Probe] = []
    pending: Probe | None = None

    with path.open("r", encoding="utf-8", errors="replace") as dump:
        for line in dump:
            label_match = LABEL_RE.match(line)
            if label_match:
                label = label_match.group(2)
                if label.startswith("probe_") and label != "probe_data":
                    pending = Probe(name=label, pc=int(label_match.group(1), 16))
                else:
                    pending = None
                continue

            instr_match = INSTR_RE.match(line)
            if instr_match and pending is not None:
                instr_pc = int(instr_match.group(1), 16)
                if instr_pc == pending.pc:
                    pending.instr_word = instr_match.group(2)
                    pending.asm = " ".join(instr_match.group(3).split())
                    probes.append(pending)
                pending = None

    return probes


def record_pc(stats: dict[int, ProbeStats], pc_set: set[int], pc: int, stage: str, cycle: int) -> None:
    if pc in pc_set:
        stats[pc].add(stage, cycle)


def record_rob(
    stats: dict[int, ProbeStats],
    rob_to_pc: dict[int, int],
    rob: int,
    stage: str,
    cycle: int,
) -> None:
    pc = rob_to_pc.get(rob)
    if pc is not None:
        stats[pc].add(stage, cycle)


def scan_cpu_log(path: Path, probes: list[Probe]) -> dict[int, ProbeStats]:
    pc_set = {probe.pc for probe in probes}
    stats = {probe.pc: ProbeStats() for probe in probes}
    rob_to_pc: dict[int, int] = {}

    with path.open("r", encoding="utf-8", errors="replace") as cpu_log:
        for line in cpu_log:
            match = LINE_RE.match(line)
            if not match:
                continue

            cycle = int(match.group(1))
            tag = match.group(2)
            fields = parse_fields(match.group(3))

            if tag == "pc":
                if parse_bool(fields.get("valid")):
                    pc_base = parse_hex(fields.get("pc_base"))
                    mask = fields.get("mask", "")
                    for lane, bit in enumerate(reversed(mask)):
                        if bit == "1":
                            record_pc(stats, pc_set, pc_base + lane * 4, "pc", cycle)

            elif tag == "instr_fetch":
                if parse_bool(fields.get("ic_done")):
                    pc_base = parse_hex(fields.get("pc_base"))
                    mask = fields.get("pc_mask", "")
                    for lane, bit in enumerate(reversed(mask)):
                        if bit == "1":
                            record_pc(stats, pc_set, pc_base + lane * 4, "fetch", cycle)

            elif tag == "instr_decode":
                if parse_int(fields.get("id_valid_cnt")) > 0:
                    record_pc(stats, pc_set, parse_hex(fields.get("first_pc")), "decode", cycle)

            elif tag == "dispatch":
                if parse_int(fields.get("in_consume")) > 0:
                    record_pc(stats, pc_set, parse_hex(fields.get("pc0"), default=-1), "dispatch", cycle)

            elif tag == "reg_read":
                if parse_int(fields.get("out_cnt")) > 0:
                    pc = parse_hex(fields.get("pc0"))
                    rob = parse_int(fields.get("rob0"), default=-1)
                    record_pc(stats, pc_set, pc, "reg_read", cycle)
                    if pc in pc_set and rob >= 0:
                        rob_to_pc[rob] = pc

            elif tag == "issue_queue":
                if parse_int(fields.get("input_consume")) > 0:
                    pc = parse_hex(fields.get("input_pc0"), default=-1)
                    rob = parse_int(fields.get("input_rob0"), default=-1)
                    record_pc(stats, pc_set, pc, "iq_insert", cycle)
                    if pc in pc_set and rob >= 0:
                        rob_to_pc[rob] = pc
                if parse_int(fields.get("select_cnt")) > 0:
                    pc = parse_hex(fields.get("select_pc0"), default=-1)
                    rob = parse_int(fields.get("select_rob0"), default=-1)
                    record_pc(stats, pc_set, pc, "iq_select", cycle)
                    if pc in pc_set and rob >= 0:
                        rob_to_pc[rob] = pc

            elif tag == "addr_gen":
                if parse_bool(fields.get("in_valid")) or parse_bool(fields.get("update")):
                    pc = parse_hex(fields.get("pc"), default=-1)
                    rob = parse_int(fields.get("rob"), default=-1)
                    if pc >= 0:
                        record_pc(stats, pc_set, pc, "addr_gen", cycle)
                        if pc in pc_set and rob >= 0:
                            rob_to_pc[rob] = pc
                    else:
                        record_rob(stats, rob_to_pc, rob, "addr_gen", cycle)

            elif tag == "lsu":
                if (
                    parse_bool(fields.get("in_valid"))
                    or parse_bool(fields.get("load_pending"))
                    or parse_bool(fields.get("complete_valid"))
                ):
                    rob = parse_int(fields.get("rob"), default=-1)
                    record_rob(stats, rob_to_pc, rob, "lsu_exec", cycle)

            elif tag == "alu":
                if parse_bool(fields.get("in_valid")):
                    pc = parse_hex(fields.get("pc"))
                    rob = parse_int(fields.get("rob_i"), default=-1)
                    record_pc(stats, pc_set, pc, "alu_exec", cycle)
                    if pc in pc_set and rob >= 0:
                        rob_to_pc[rob] = pc

            elif tag == "bru":
                pc = parse_hex(fields.get("pc"))
                rob = parse_int(fields.get("rob"), default=-1)
                if parse_bool(fields.get("in_valid")) or parse_bool(fields.get("br_valid")):
                    record_pc(stats, pc_set, pc, "bru_exec", cycle)
                    if pc in pc_set and rob >= 0:
                        rob_to_pc[rob] = pc

            elif tag == "mul":
                rob = parse_int(fields.get("rob"), default=-1)
                if (
                    parse_bool(fields.get("in_valid"))
                    or parse_bool(fields.get("busy"))
                    or parse_bool(fields.get("valid"))
                    or parse_bool(fields.get("valid_d"))
                ):
                    pc = parse_hex(fields.get("pc"), default=-1)
                    if pc >= 0:
                        record_pc(stats, pc_set, pc, "mul_exec", cycle)
                        if pc in pc_set and rob >= 0:
                            rob_to_pc[rob] = pc
                    else:
                        record_rob(stats, rob_to_pc, rob, "mul_exec", cycle)

            elif tag == "div":
                rob = parse_int(fields.get("rob"), default=-1)
                if (
                    parse_bool(fields.get("in_valid"))
                    or parse_bool(fields.get("busy"))
                    or parse_bool(fields.get("valid"))
                    or parse_bool(fields.get("valid_d"))
                ):
                    pc = parse_hex(fields.get("pc"), default=-1)
                    if pc >= 0:
                        record_pc(stats, pc_set, pc, "div_exec", cycle)
                        if pc in pc_set and rob >= 0:
                            rob_to_pc[rob] = pc
                    else:
                        record_rob(stats, rob_to_pc, rob, "div_exec", cycle)

            elif tag == "write_back":
                if parse_bool(fields.get("completion_valid")):
                    rob = parse_int(fields.get("rob"), default=-1)
                    record_rob(stats, rob_to_pc, rob, "write_back", cycle)

            elif tag == "commit":
                if parse_int(fields.get("rob_cmt")) > 0:
                    pc = parse_hex(fields.get("pc0"), default=-1)
                    rob = parse_int(fields.get("rob0"), default=-1)
                    if pc >= 0:
                        record_pc(stats, pc_set, pc, "commit", cycle)
                    else:
                        record_rob(stats, rob_to_pc, rob, "commit", cycle)
                    if rob >= 0:
                        rob_to_pc.pop(rob, None)

    return stats


def stage_delta(stats: ProbeStats, stage: str) -> str:
    first_pc = stats.first("pc")
    first_stage = stats.first(stage)
    if first_pc is None or first_stage is None:
        return ""
    return str(first_stage - first_pc)


def format_cycle(value: int | None) -> str:
    return "" if value is None else str(value)


def write_csv(path: Path, probes: list[Probe], stats: dict[int, ProbeStats]) -> None:
    fieldnames = ["probe", "pc", "instr_word", "asm"]
    for stage in STAGES:
        fieldnames += [f"{stage}_cycles", f"{stage}_first", f"{stage}_last", f"{stage}_delta"]

    with path.open("w", newline="", encoding="utf-8") as output:
        writer = csv.DictWriter(output, fieldnames=fieldnames)
        writer.writeheader()
        for probe in probes:
            probe_stats = stats[probe.pc]
            row = {
                "probe": probe.name,
                "pc": f"0x{probe.pc:016x}",
                "instr_word": probe.instr_word,
                "asm": probe.asm,
            }
            for stage in STAGES:
                row[f"{stage}_cycles"] = probe_stats.count(stage)
                row[f"{stage}_first"] = format_cycle(probe_stats.first(stage))
                row[f"{stage}_last"] = format_cycle(probe_stats.last(stage))
                row[f"{stage}_delta"] = stage_delta(probe_stats, stage)
            writer.writerow(row)


def write_stacked_bar_chart(path: Path, probes: list[Probe], stats: dict[int, ProbeStats]) -> None:
    try:
        import os

        os.environ.setdefault("MPLCONFIGDIR", "/tmp/matplotlib")
        import matplotlib.pyplot as plt
    except ImportError as exc:
        raise SystemExit("matplotlib is required for --plot") from exc

    labels = [probe.name.removeprefix("probe_") for probe in probes]
    stage_values = {
        stage: [stats[probe.pc].count(stage) for probe in probes]
        for stage in STAGES
    }

    fig_height = max(4.8, 0.42 * len(probes) + 1.6)
    fig, ax = plt.subplots(figsize=(13, fig_height))
    left = [0] * len(probes)
    colors = plt.get_cmap("tab20").colors

    for stage_idx, stage in enumerate(STAGES):
        values = stage_values[stage]
        bars = ax.barh(
            labels,
            values,
            left=left,
            label=STAGE_LABELS.get(stage, stage),
            color=colors[stage_idx % len(colors)],
            edgecolor="white",
            linewidth=0.6,
        )
        for bar, value in zip(bars, values):
            if value > 0:
                x_pos = bar.get_x() + bar.get_width() / 2
                ax.text(
                    x_pos,
                    bar.get_y() + bar.get_height() / 2,
                    str(value),
                    ha="center",
                    va="center",
                    fontsize=8,
                    color="black",
                )
        left = [base + value for base, value in zip(left, values)]

    ax.set_xlabel("Observed cycles")
    ax.set_title("Pipeline Probe Stage Residency")
    ax.invert_yaxis()
    ax.grid(axis="x", linestyle=":", alpha=0.35)
    ax.legend(loc="upper center", bbox_to_anchor=(0.5, -0.08), ncol=min(len(STAGES), 4))
    fig.tight_layout()
    fig.savefig(path, dpi=180)
    plt.close(fig)


def print_table(probes: list[Probe], stats: dict[int, ProbeStats]) -> None:
    headers = ["probe", "pc", "asm"] + [f"{stage} cnt/delta" for stage in STAGES]
    rows: list[list[str]] = []

    for probe in probes:
        probe_stats = stats[probe.pc]
        row = [probe.name, f"{probe.pc:08x}", probe.asm]
        for stage in STAGES:
            count = probe_stats.count(stage)
            delta = stage_delta(probe_stats, stage)
            row.append(f"{count}/{delta}" if delta else f"{count}/")
        rows.append(row)

    widths = [len(header) for header in headers]
    for row in rows:
        for idx, item in enumerate(row):
            widths[idx] = max(widths[idx], len(item))

    print("  ".join(header.ljust(widths[idx]) for idx, header in enumerate(headers)))
    print("  ".join("-" * width for width in widths))
    for row in rows:
        print("  ".join(item.ljust(widths[idx]) for idx, item in enumerate(row)))


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Measure isolated pipeline-probe instruction stage cycles from cpu_log.log."
    )
    parser.add_argument("log", nargs="?", type=Path, default=DEFAULT_LOG)
    parser.add_argument("--dump", type=Path, default=DEFAULT_DUMP)
    parser.add_argument("--csv", type=Path, default=None, help="Optional CSV output path.")
    parser.add_argument(
        "--plot",
        type=Path,
        default=None,
        help="Optional horizontal stacked bar chart output path.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    probes = parse_probe_dump(args.dump)
    if not probes:
        raise SystemExit(f"No probe_* labels with instructions found in {args.dump}")

    stats = scan_cpu_log(args.log, probes)
    print_table(probes, stats)
    print()
    print("Each stage cell is cycles_observed / first_cycle_delta_from_pc_stage.")
    print("Unobserved with the current cpu_log format: " + ", ".join(UNOBSERVED_STAGES) + ".")

    if args.csv is not None:
        write_csv(args.csv, probes, stats)
        print(f"Wrote {args.csv}")

    if args.plot is not None:
        write_stacked_bar_chart(args.plot, probes, stats)
        print(f"Wrote {args.plot}")


if __name__ == "__main__":
    main()
