#!/usr/bin/env python3
"""Convert the CPU snapshot log into Perfetto-compatible JSON traces."""

from __future__ import annotations

import argparse
import json
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterable


PIPELINE_STAGES = ("IF-ID", "ID-EX", "EX-LS", "LS-WB", "WB-CMT")
PIPELINE_STAGE_NAMES = {
    "IF-ID": "IF-ID",
    "ID-EX": "ID-EX",
    "EX-LS": "EX-LS",
    "LS-WB": "LS-WB",
    "WB-CMT": "WB-CMT",
}

CONTROL_ROWS = (
    "PC",
    "Forwarding Unit",
    "Hazard Detection Unit",
    "Branch Unit",
    "Redirect Unit",
    "Exception Unit",
    "Stall Signals",
    "Flush Signals",
)

LINE_RE = re.compile(r"^\[Cycle\s+(\d+)\]\s+([^:]+):\s*(.*)$")
KEY_VALUE_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_]*)=({[^}]*}|[^\s;]+)")
PIPELINE_STATE_RE = re.compile(r"\[(\d+),\s*(\d+)\]")


@dataclass(frozen=True)
class StageEntry:
    cycle: int
    stage: str
    valid: int
    suppress: int
    pc: str
    instr: str
    fields: dict[str, str] = field(default_factory=dict)
    instance_id: int | None = None

    @property
    def short_pc(self) -> str:
        return hex_value(self.pc)

    @property
    def short_instr(self) -> str:
        return f"0x{self.instr[-8:]}"


@dataclass(frozen=True)
class UnitEntry:
    cycle: int
    unit: str
    row: str
    name: str
    active: bool
    fields: dict[str, str]


@dataclass
class CycleSnapshot:
    cycle: int
    stages: dict[str, StageEntry] = field(default_factory=dict)
    units: dict[str, UnitEntry] = field(default_factory=dict)


def default_input_path() -> Path:
    return Path(__file__).with_name("cpu_state.log")


def default_output_path(kind: str) -> Path:
    return Path(__file__).with_name(f"cpu_state_{kind}.perfetto.json")


def add_common_args(parser: argparse.ArgumentParser, kind: str) -> None:
    parser.add_argument(
        "input",
        nargs="?",
        type=Path,
        default=default_input_path(),
        help="CPU snapshot log to convert. Defaults to log/cpu_state.log.",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=default_output_path(kind),
        help=f"Output JSON path. Defaults to log/cpu_state_{kind}.perfetto.json.",
    )
    parser.add_argument(
        "--pretty",
        action="store_true",
        help="Pretty-print the JSON output.",
    )


def parse_log(path: Path) -> list[CycleSnapshot]:
    snapshots: dict[int, CycleSnapshot] = {}

    with path.open("r", encoding="utf-8") as log_file:
        for raw_line in log_file:
            line = raw_line.rstrip("\n")
            match = LINE_RE.match(line)
            if not match:
                continue

            cycle = int(match.group(1))
            unit = match.group(2).strip()
            payload = match.group(3).strip()
            snapshot = snapshots.setdefault(cycle, CycleSnapshot(cycle))

            if unit in PIPELINE_STAGES:
                snapshot.stages[unit] = parse_stage_entry(cycle, unit, payload)
            elif unit == "PC":
                snapshot.units[unit] = parse_pc_entry(cycle, payload)
            elif unit == "FU":
                snapshot.units[unit] = parse_fu_entry(cycle, payload)
            elif unit == "HDU":
                snapshot.units[unit] = parse_hdu_entry(cycle, payload)
            elif unit == "BU":
                snapshot.units[unit] = parse_bu_entry(cycle, payload)
            elif unit == "RSU":
                snapshot.units[unit] = parse_rsu_entry(cycle, payload)
            elif unit == "EXC":
                snapshot.units[unit] = parse_exc_entry(cycle, payload)
            elif unit == "Stalls":
                snapshot.units[unit] = parse_stalls_entry(cycle, payload)
            elif unit == "Flush":
                snapshot.units[unit] = parse_flush_entry(cycle, payload)

    snapshots_list = [snapshots[cycle] for cycle in sorted(snapshots)]
    assign_instruction_instances(snapshots_list)
    return snapshots_list


def parse_stage_entry(cycle: int, stage: str, payload: str) -> StageEntry:
    state_match = PIPELINE_STATE_RE.search(payload)
    valid = int(state_match.group(1)) if state_match else 0
    suppress = int(state_match.group(2)) if state_match else 0
    fields = parse_fields(payload)

    return StageEntry(
        cycle=cycle,
        stage=stage,
        valid=valid,
        suppress=suppress,
        pc=fields.get("pc", "0"),
        instr=fields.get("instr", "0"),
        fields={key: value for key, value in fields.items() if key not in {"pc", "instr"}},
    )


def parse_pc_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    curr = fields.get("curr", "0")
    next_pc = fields.get("next", "0")
    active = curr != next_pc
    name = f"PC {hex_value(curr)} -> {hex_value(next_pc)}"
    return UnitEntry(cycle, "PC", "PC", name, active, fields)


def parse_fu_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    fwd1 = parse_braced_pair(fields.get("fwd1", "{0, 0}"))
    fwd2 = parse_braced_pair(fields.get("fwd2", "{0, 0}"))
    active = fwd1[0] != "0" or fwd2[0] != "0"

    pieces: list[str] = []
    if fwd1[0] != "0":
        pieces.append(f"fwd1={hex_value(fwd1[1])}")
    if fwd2[0] != "0":
        pieces.append(f"fwd2={hex_value(fwd2[1])}")

    name = "Forward" if pieces else "idle"
    if pieces:
        name += " " + " ".join(pieces)

    return UnitEntry(cycle, "FU", "Forwarding Unit", name, active, fields)


def parse_hdu_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    active_keys = [key for key, value in fields.items() if value != "0"]
    active = bool(active_keys)
    name = "HDU stall " + ",".join(active_keys) if active else "idle"
    return UnitEntry(cycle, "HDU", "Hazard Detection Unit", name, active, fields)


def parse_bu_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    active = fields.get("br", "0") != "0"
    name = f"branch -> {hex_value(fields.get('dst', '0'))}" if active else "idle"
    return UnitEntry(cycle, "BU", "Branch Unit", name, active, fields)


def parse_rsu_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    active = fields.get("rd_sig", "0") != "0"
    name = f"redirect -> {hex_value(fields.get('rd_dst', '0'))}" if active else "idle"
    return UnitEntry(cycle, "RSU", "Redirect Unit", name, active, fields)


def parse_exc_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    suppress = parse_braced_list(fields.get("suppress", "{0, 0, 0}"))
    take_trap = fields.get("take_trap", "0") != "0"
    active = take_trap or any(value != "0" for value in suppress)

    if take_trap:
        name = f"trap -> {hex_value(fields.get('trap_dst', '0'))}"
    elif active:
        name = "suppress " + ",".join(suppress)
    else:
        name = "idle"

    return UnitEntry(cycle, "EXC", "Exception Unit", name, active, fields)


def parse_stalls_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    active_keys = [key for key, value in fields.items() if value != "0"]
    active = bool(active_keys)
    name = "stall " + ",".join(active_keys) if active else "idle"
    return UnitEntry(cycle, "Stalls", "Stall Signals", name, active, fields)


def parse_flush_entry(cycle: int, payload: str) -> UnitEntry:
    fields = parse_fields(payload)
    active_keys = [key for key, value in fields.items() if value != "0"]
    active = bool(active_keys)
    name = "flush " + ",".join(active_keys) if active else "idle"
    return UnitEntry(cycle, "Flush", "Flush Signals", name, active, fields)


def parse_fields(payload: str) -> dict[str, str]:
    fields: dict[str, str] = {}
    for match in KEY_VALUE_RE.finditer(payload):
        fields[match.group(1)] = match.group(2).strip()
    return fields


def parse_braced_pair(value: str) -> tuple[str, str]:
    parts = parse_braced_list(value)
    if len(parts) >= 2:
        return parts[0], parts[1]
    if len(parts) == 1:
        return parts[0], "0"
    return "0", "0"


def parse_braced_list(value: str) -> list[str]:
    return [part.strip() for part in value.strip("{}").split(",") if part.strip()]


def assign_instruction_instances(snapshots: list[CycleSnapshot]) -> None:
    next_instance = 0
    previous_slots: dict[str, StageEntry] = {}

    for snapshot in snapshots:
        current_slots: dict[str, StageEntry] = {}
        used_previous: set[int] = set()

        for stage in reversed(PIPELINE_STAGES):
            entry = snapshot.stages.get(stage)
            if entry is None or entry.valid == 0:
                continue

            instance_id = find_previous_instance(entry, previous_slots, used_previous)
            if instance_id is None:
                instance_id = next_instance
                next_instance += 1

            used_previous.add(instance_id)
            current_slots[stage] = replace_instance_id(entry, instance_id)

        for stage, entry in current_slots.items():
            snapshot.stages[stage] = entry
        previous_slots = current_slots


def find_previous_instance(
    entry: StageEntry,
    previous_slots: dict[str, StageEntry],
    used_previous: set[int],
) -> int | None:
    candidate_stages: list[str] = []
    stage_index = PIPELINE_STAGES.index(entry.stage)
    if stage_index > 0:
        candidate_stages.append(PIPELINE_STAGES[stage_index - 1])
    candidate_stages.append(entry.stage)

    for candidate_stage in candidate_stages:
        previous = previous_slots.get(candidate_stage)
        if previous is None or previous.instance_id is None:
            continue
        if previous.instance_id in used_previous:
            continue
        if previous.pc == entry.pc and previous.instr == entry.instr:
            return previous.instance_id

    return None


def replace_instance_id(entry: StageEntry, instance_id: int) -> StageEntry:
    return StageEntry(
        cycle=entry.cycle,
        stage=entry.stage,
        valid=entry.valid,
        suppress=entry.suppress,
        pc=entry.pc,
        instr=entry.instr,
        fields=entry.fields,
        instance_id=instance_id,
    )


def build_stage_trace(snapshots: list[CycleSnapshot], include_idle: bool = True) -> dict[str, Any]:
    rows = list(PIPELINE_STAGES) + list(CONTROL_ROWS)
    row_to_tid = {row: index + 1 for index, row in enumerate(rows)}
    events = metadata_events("CPU State by Stage/Unit", rows, row_to_tid)

    for snapshot in snapshots:
        for stage in PIPELINE_STAGES:
            entry = snapshot.stages.get(stage)
            if entry is None:
                continue
            if entry.valid == 0 and not include_idle:
                continue
            events.append(stage_view_event(entry, row_to_tid[stage]))

        for unit_key in ("PC", "FU", "HDU", "BU", "RSU", "EXC", "Stalls", "Flush"):
            unit = snapshot.units.get(unit_key)
            if unit is None:
                continue
            if not unit.active and not include_idle:
                continue
            events.append(unit_view_event(unit, row_to_tid[unit.row]))

    return {
        "displayTimeUnit": "ns",
        "traceEvents": events,
    }


def build_instruction_trace(snapshots: list[CycleSnapshot]) -> dict[str, Any]:
    instance_rows = collect_instruction_rows(snapshots)
    row_to_tid = {instance_id: index + 1 for index, instance_id in enumerate(instance_rows)}
    row_names = {
        instance_id: instruction_row_name(index, first_entry)
        for index, (instance_id, first_entry) in enumerate(instance_rows.items())
    }
    events = metadata_events("CPU State by Instruction", row_names, row_to_tid)

    for snapshot in snapshots:
        for stage in PIPELINE_STAGES:
            entry = snapshot.stages.get(stage)
            if entry is None or entry.valid == 0 or entry.instance_id is None:
                continue
            events.append(instruction_view_event(entry, row_to_tid[entry.instance_id]))

    return {
        "displayTimeUnit": "ns",
        "traceEvents": events,
    }


def collect_instruction_rows(snapshots: list[CycleSnapshot]) -> dict[int, StageEntry]:
    rows: dict[int, StageEntry] = {}
    for snapshot in snapshots:
        for stage in PIPELINE_STAGES:
            entry = snapshot.stages.get(stage)
            if entry is not None and entry.valid and entry.instance_id is not None:
                rows.setdefault(entry.instance_id, entry)
    return dict(sorted(rows.items()))


def metadata_events(
    process_name: str,
    rows: Iterable[str] | dict[int, str],
    row_to_tid: dict[Any, int],
) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = [
        {
            "name": "process_name",
            "ph": "M",
            "pid": 1,
            "tid": 0,
            "args": {"name": process_name},
        }
    ]

    if isinstance(rows, dict):
        row_items = rows.items()
    else:
        row_items = ((row, row) for row in rows)

    for sort_index, (row_key, row_name) in enumerate(row_items):
        tid = row_to_tid[row_key]
        events.append(
            {
                "name": "thread_name",
                "ph": "M",
                "pid": 1,
                "tid": tid,
                "args": {"name": row_name},
            }
        )
        events.append(
            {
                "name": "thread_sort_index",
                "ph": "M",
                "pid": 1,
                "tid": tid,
                "args": {"sort_index": sort_index},
            }
        )

    return events


def stage_view_event(entry: StageEntry, tid: int) -> dict[str, Any]:
    if entry.valid:
        name = instruction_name(entry)
    else:
        name = "bubble"

    return complete_event(
        name=name,
        category="pipeline",
        tid=tid,
        cycle=entry.cycle,
        args=stage_args(entry),
    )


def unit_view_event(unit: UnitEntry, tid: int) -> dict[str, Any]:
    return complete_event(
        name=unit.name,
        category="unit" if unit.active else "idle",
        tid=tid,
        cycle=unit.cycle,
        args={"cycle": unit.cycle, "unit": unit.unit, "active": int(unit.active), **unit.fields},
    )


def instruction_view_event(entry: StageEntry, tid: int) -> dict[str, Any]:
    return complete_event(
        name=PIPELINE_STAGE_NAMES[entry.stage],
        category="pipeline",
        tid=tid,
        cycle=entry.cycle,
        args=stage_args(entry),
    )


def complete_event(
    name: str,
    category: str,
    tid: int,
    cycle: int,
    args: dict[str, Any],
) -> dict[str, Any]:
    return {
        "name": name,
        "cat": category,
        "ph": "X",
        "pid": 1,
        "tid": tid,
        "ts": cycle,
        "dur": 1,
        "args": args,
    }


def stage_args(entry: StageEntry) -> dict[str, Any]:
    return {
        "cycle": entry.cycle,
        "stage": entry.stage,
        "valid": entry.valid,
        "suppress": entry.suppress,
        "pc": hex_value(entry.pc),
        "instr": f"0x{entry.instr[-8:]}",
        "instance": entry.instance_id,
        **entry.fields,
    }


def instruction_name(entry: StageEntry) -> str:
    if entry.instance_id is None:
        prefix = "I?"
    else:
        prefix = f"I{entry.instance_id:04d}"
    return f"{prefix} {entry.short_pc} {entry.short_instr}"


def instruction_row_name(index: int, entry: StageEntry) -> str:
    return f"I{index:04d} {entry.short_pc} {entry.short_instr}"


def hex_value(value: str) -> str:
    value = value.strip()
    if not value:
        return "0x0"
    try:
        return f"0x{int(value, 16):x}"
    except ValueError:
        return value


def write_trace(trace: dict[str, Any], output_path: Path, pretty: bool = False) -> None:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("w", encoding="utf-8") as output_file:
        if pretty:
            json.dump(trace, output_file, indent=2)
        else:
            json.dump(trace, output_file, separators=(",", ":"))
        output_file.write("\n")
