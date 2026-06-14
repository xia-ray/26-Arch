#!/usr/bin/env python3
"""Convert CPU log snapshots into Perfetto-compatible JSON traces.

The original scripts were written for the old in-order pipeline log:

    [Cycle 12] IF-ID: ...

The OoO core now emits generic tagged records:

    [120] [rob] entry[0] complete=1 pc=...

This module accepts both formats.  For the OoO format it builds:

* a stage/unit view with rows for frontend, queues, RAT/PRF/ARF, FUs, ROB,
  completion, writeback, and commit;
* an instruction view that follows ROB-resident instructions through IQ,
  register read, FU paths, ROB, and commit when enough fields are present.
"""

from __future__ import annotations

import argparse
import json
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Iterable


OOO_ROWS = (
    "Core",
    "PC",
    "Fetch",
    "Decode",
    "Dispatch",
    "Spec Ctrl",
    "RAT",
    "Issue Queue",
    "Register Read",
    "Exec Buffer",
    "ALU Pipe",
    "MUL Pipe",
    "DIV Pipe",
    "BRU Pipe",
    "LSU Pipe",
    "ALU",
    "MUL",
    "DIV",
    "BRU",
    "LSU",
    "Completion Buffer",
    "Write Back",
    "ROB",
    "Commit",
    "Physical Registers",
    "Architectural Registers",
)

TAG_TO_ROW = {
    "core": "Core",
    "pc": "PC",
    "instr_fetch": "Fetch",
    "instr_decode": "Decode",
    "dispatch": "Dispatch",
    "spec_ctrl": "Spec Ctrl",
    "rat": "RAT",
    "issue_queue": "Issue Queue",
    "issue_queue_storage": "Issue Queue",
    "reg_read": "Register Read",
    "exec_buffer": "Exec Buffer",
    "backend_alu_pipe": "ALU Pipe",
    "backend_mul_pipe": "MUL Pipe",
    "backend_div_pipe": "DIV Pipe",
    "backend_bru_pipe": "BRU Pipe",
    "backend_lsu_pipe": "LSU Pipe",
    "alu": "ALU",
    "mul": "MUL",
    "div": "DIV",
    "bru": "BRU",
    "lsu": "LSU",
    "completion_buffer": "Completion Buffer",
    "write_back": "Write Back",
    "rob": "ROB",
    "commit": "Commit",
    "preg_file": "Physical Registers",
    "creg_file": "Architectural Registers",
}

PIPELINE_STAGES = ("IF-ID", "ID-EX", "EX-LS", "LS-WB", "WB-CMT")
OLD_CONTROL_ROWS = (
    "PC",
    "Forwarding Unit",
    "Hazard Detection Unit",
    "Branch Unit",
    "Redirect Unit",
    "Exception Unit",
    "Stall Signals",
    "Flush Signals",
)

OLD_LINE_RE = re.compile(r"^\[Cycle\s+(\d+)\]\s+([^:]+):\s*(.*)$")
OOO_LINE_RE = re.compile(r"^\[(\d+)\]\s+\[([^\]]+)\]\s*(.*)$")
KEY_VALUE_RE = re.compile(r"([A-Za-z_][A-Za-z0-9_.\[\]]*)=({[^}]*}|[^\s;]+)")
INDEXED_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\[(\d+)\]\s*(.*)$")
PIPELINE_STATE_RE = re.compile(r"\[(\d+),\s*(\d+)\]")


@dataclass
class LogEvent:
    time: int
    tag: str
    row: str
    name: str
    active: bool
    fields: dict[str, str] = field(default_factory=dict)
    raw: str = ""
    index_name: str | None = None
    index: int | None = None


@dataclass
class InstrEvent:
    time: int
    instance: int
    stage: str
    name: str
    fields: dict[str, str] = field(default_factory=dict)


@dataclass
class CycleSnapshot:
    cycle: int
    events: list[LogEvent] = field(default_factory=list)
    instr_events: list[InstrEvent] = field(default_factory=list)
    legacy_stages: dict[str, LogEvent] = field(default_factory=dict)


def default_input_path() -> Path:
    return Path(__file__).with_name("cpu_log.log")


def default_output_path(kind: str) -> Path:
    return Path(__file__).with_name(f"cpu_state_{kind}.perfetto.json")


def add_common_args(parser: argparse.ArgumentParser, kind: str) -> None:
    parser.add_argument(
        "input",
        nargs="?",
        type=Path,
        default=default_input_path(),
        help="CPU log to convert. Defaults to log/cpu_log.log.",
    )
    parser.add_argument(
        "-o",
        "--output",
        type=Path,
        default=default_output_path(kind),
        help=f"Output JSON path. Defaults to log/cpu_state_{kind}.perfetto.json.",
    )
    parser.add_argument("--pretty", action="store_true", help="Pretty-print JSON.")
    parser.add_argument(
        "--start-cycle",
        type=int,
        default=None,
        help="Keep snapshots at or after this cycle.",
    )
    parser.add_argument(
        "--end-cycle",
        type=int,
        default=None,
        help="Keep snapshots at or before this cycle.",
    )
    parser.add_argument(
        "--max-cycles",
        type=int,
        default=None,
        help="Keep at most this many cycles after start/end filtering.",
    )


def limit_snapshots(
    snapshots: list[CycleSnapshot],
    start_cycle: int | None = None,
    end_cycle: int | None = None,
    max_cycles: int | None = None,
) -> list[CycleSnapshot]:
    if start_cycle is not None:
        snapshots = [snapshot for snapshot in snapshots if snapshot.cycle >= start_cycle]
    if end_cycle is not None:
        snapshots = [snapshot for snapshot in snapshots if snapshot.cycle <= end_cycle]
    if max_cycles is not None:
        snapshots = snapshots[:max(0, max_cycles)]
    return snapshots


def parse_log(
    path: Path,
    start_cycle: int | None = None,
    end_cycle: int | None = None,
    max_cycles: int | None = None,
) -> list[CycleSnapshot]:
    snapshots: dict[int, CycleSnapshot] = {}
    max_cycles = None if max_cycles is None else max(0, max_cycles)

    def cycle_in_window(cycle: int) -> bool:
        return (
            (start_cycle is None or cycle >= start_cycle)
            and (end_cycle is None or cycle <= end_cycle)
        )

    def past_window(cycle: int) -> bool:
        return end_cycle is not None and cycle > end_cycle

    def max_cycles_reached(cycle: int) -> bool:
        return (
            max_cycles is not None
            and cycle not in snapshots
            and len(snapshots) >= max_cycles
        )

    with path.open("r", encoding="utf-8", errors="replace") as log_file:
        for raw_line in log_file:
            line = raw_line.rstrip("\n")
            if not line:
                continue

            ooo_match = OOO_LINE_RE.match(line)
            if ooo_match:
                time = int(ooo_match.group(1))
                if past_window(time) or max_cycles_reached(time):
                    break
                if not cycle_in_window(time):
                    continue
                tag = ooo_match.group(2).strip()
                payload = ooo_match.group(3).strip()
                if tag == "core" and payload.startswith("trace_gpr["):
                    continue
                snapshot = snapshots.setdefault(time, CycleSnapshot(time))
                event = parse_ooo_event(time, tag, payload)
                snapshot.events.append(event)
                continue

            old_match = OLD_LINE_RE.match(line)
            if old_match:
                cycle = int(old_match.group(1))
                if past_window(cycle) or max_cycles_reached(cycle):
                    break
                if not cycle_in_window(cycle):
                    continue
                unit = old_match.group(2).strip()
                payload = old_match.group(3).strip()
                snapshot = snapshots.setdefault(cycle, CycleSnapshot(cycle))
                event = parse_legacy_event(cycle, unit, payload)
                snapshot.events.append(event)
                if unit in PIPELINE_STAGES:
                    snapshot.legacy_stages[unit] = event

    ordered_snapshots = trim_leading_reset_snapshots(
        [snapshots[cycle] for cycle in sorted(snapshots)]
    )
    annotate_instruction_events(ordered_snapshots)
    return ordered_snapshots


def annotate_instruction_events(snapshots: list[CycleSnapshot]) -> None:
    rob_instance_ids: dict[tuple[int, str, str], int] = {}
    rob_slot_instances: dict[int, int] = {}
    pc_instr_instance_ids: dict[tuple[str, str], int] = {}
    fu_pending_events: dict[str, list[LogEvent]] = {"mul": [], "div": []}
    fu_active_rob: dict[str, str | None] = {"mul": None, "div": None}
    fu_active_instance: dict[str, int | None] = {"mul": None, "div": None}
    snapshots_by_cycle = {snapshot.cycle: snapshot for snapshot in snapshots}
    next_instance = 0

    for snapshot in snapshots:
        snapshot.instr_events.clear()
        rob_header = next(
            (
                event.fields
                for event in snapshot.events
                if event.tag == "rob" and event.index_name is None
            ),
            {},
        )

        for event in snapshot.events:
            if event.tag == "rob" and event.index_name == "entry":
                maybe = rob_instr_event(
                    snapshot.cycle,
                    event,
                    rob_header,
                    rob_instance_ids,
                    rob_slot_instances,
                    pc_instr_instance_ids,
                    next_instance,
                )
                if maybe is not None:
                    instr_event, allocated = maybe
                    snapshot.instr_events.append(instr_event)
                    next_instance += allocated

        for event in snapshot.events:
            if event.tag == "rob" and event.index_name == "entry":
                continue
            instr_event, allocated = pc_instr_event(
                snapshot.cycle, event, pc_instr_instance_ids, next_instance
            )
            if instr_event is not None:
                snapshot.instr_events.append(instr_event)
                next_instance += allocated
            if event.tag in fu_pending_events:
                annotate_iterative_fu_event(
                    event,
                    rob_instance_ids,
                    rob_slot_instances,
                    fu_pending_events,
                    fu_active_rob,
                    fu_active_instance,
                    snapshots_by_cycle,
                )
                continue
            for instr_event in non_rob_instr_events(
                snapshot.cycle, event, rob_instance_ids, rob_slot_instances
            ):
                snapshot.instr_events.append(instr_event)


def annotate_iterative_fu_event(
    event: LogEvent,
    rob_instance_ids: dict[tuple[int, str, str], int],
    rob_slot_instances: dict[int, int],
    fu_pending_events: dict[str, list[LogEvent]],
    fu_active_rob: dict[str, str | None],
    fu_active_instance: dict[str, int | None],
    snapshots_by_cycle: dict[int, CycleSnapshot],
) -> None:
    stage = event.tag.upper()

    if event.fields.get("valid", "0") != "0" and event.fields.get("ack", "0") != "0":
        rob = event.fields.get("rob")
        fu_active_rob[event.tag] = rob
        fu_active_instance[event.tag] = rob_slot_instance(
            rob, rob_instance_ids, rob_slot_instances
        )

    if event.fields.get("busy", "0") != "0":
        instance = fu_active_instance[event.tag]
        active_rob = fu_active_rob[event.tag] or event.fields.get("rob", "?")
        if instance is None:
            fu_pending_events[event.tag].append(event)
            return
        fields = dict(event.fields)
        fields["active_rob"] = active_rob
        snapshots_by_cycle[event.time].instr_events.append(
            InstrEvent(
                event.time,
                instance,
                stage,
                f"{stage} busy rob={active_rob}",
                fields,
            )
        )
        return

    if event.fields.get("completion_valid", "0") == "0":
        return

    instance = rob_slot_instance(
        event.fields.get("completion_rob"), rob_instance_ids, rob_slot_instances
    )
    if instance is None:
        instance = fu_active_instance[event.tag]
    if instance is None:
        fu_pending_events[event.tag].clear()
        fu_active_rob[event.tag] = None
        fu_active_instance[event.tag] = None
        return

    completion_rob = (
        event.fields.get("completion_rob")
        or fu_active_rob[event.tag]
        or "?"
    )
    pending_events = fu_pending_events[event.tag]
    fu_pending_events[event.tag] = []

    for pending_event in pending_events:
        fields = dict(pending_event.fields)
        fields["active_rob"] = completion_rob
        snapshots_by_cycle[pending_event.time].instr_events.append(
            InstrEvent(
                pending_event.time,
                instance,
                stage,
                f"{stage} busy rob={completion_rob}",
                fields,
            )
        )

    fields = dict(event.fields)
    fields["active_rob"] = completion_rob
    snapshots_by_cycle[event.time].instr_events.append(
        InstrEvent(event.time, instance, stage, event.name, fields)
    )
    fu_active_rob[event.tag] = None
    fu_active_instance[event.tag] = None


def parse_ooo_event(time: int, tag: str, payload: str) -> LogEvent:
    index_name: str | None = None
    index: int | None = None
    index_match = INDEXED_RE.match(payload)
    if index_match:
        index_name = index_match.group(1)
        index = int(index_match.group(2))

    fields = parse_fields(payload)
    row = TAG_TO_ROW.get(tag, tag)
    active = event_is_active(tag, fields, index_name)
    name = ooo_event_name(tag, fields, payload, index_name, index, active)
    return LogEvent(time, tag, row, name, active, fields, payload, index_name, index)


def parse_legacy_event(cycle: int, unit: str, payload: str) -> LogEvent:
    fields = parse_fields(payload)
    row = unit if unit in PIPELINE_STAGES else legacy_unit_row(unit)
    active = any(value != "0" for value in fields.values())
    name = unit
    state_match = PIPELINE_STATE_RE.search(payload)
    if unit in PIPELINE_STAGES:
        valid = state_match.group(1) if state_match else "0"
        pc = fields.get("pc", "0")
        instr = fields.get("instr", "0")
        active = valid != "0"
        name = f"{unit} {hex_value(pc)} 0x{instr[-8:]}" if active else "bubble"
    return LogEvent(cycle, unit, row, name, active, fields, payload)


def legacy_unit_row(unit: str) -> str:
    return {
        "FU": "Forwarding Unit",
        "HDU": "Hazard Detection Unit",
        "BU": "Branch Unit",
        "RSU": "Redirect Unit",
        "EXC": "Exception Unit",
        "Stalls": "Stall Signals",
        "Flush": "Flush Signals",
    }.get(unit, unit)


def event_is_active(tag: str, fields: dict[str, str], index_name: str | None) -> bool:
    if fields.get("rst", "0") != "0" or fields.get("reset", "0") != "0":
        return False
    if tag == "pc":
        return fields.get("ack", "0") != "0"
    if tag == "core":
        return (
            fields.get("decode_valid", "0") != "0"
            or fields.get("backend_busy", "0") != "0"
            or fields.get("trace_valid", "0") != "0"
        )
    if tag == "instr_fetch":
        return fields.get("ready", "0") != "0" or fields.get("ibus_valid", "0") != "0"
    if tag == "instr_decode":
        return fields.get("ready", "0") != "0" or fields.get("matched", "0") != "0"
    if tag == "dispatch":
        return (
            fields.get("valid", "0") != "0"
            or fields.get("consume", "0") != "0"
            or fields.get("ctrl_valid", "0") != "0"
        )
    if tag == "spec_ctrl":
        return (
            fields.get("step_fire", "0") != "0"
            or fields.get("br_fire", "0") != "0"
            or fields.get("ctrl_valid", "0") != "0"
            or fields.get("flush_fire", "0") != "0"
        )
    if tag in {
        "backend_alu_pipe",
        "backend_mul_pipe",
        "backend_div_pipe",
        "backend_bru_pipe",
        "backend_lsu_pipe",
    }:
        return fields.get("issue_valid", "0") != "0" or fields.get("exec_valid", "0") != "0"
    if tag == "exec_buffer":
        return (
            fields.get("in_valid", "0") != "0"
            or fields.get("out_valid", "0") != "0"
            or fields.get("ctrl_valid", "0") != "0"
            or fields.get("filled", "0") != "0"
        )
    if tag in {"alu", "mul", "div", "bru", "lsu"}:
        return (
            fields.get("valid", "0") != "0"
            or fields.get("ready", "0") != "0"
            or fields.get("busy", "0") != "0"
            or fields.get("br_valid", "0") != "0"
            or fields.get("load_pending", "0") != "0"
            or fields.get("ctrl_valid", "0") != "0"
        )
    if tag == "issue_queue":
        return (
            fields.get("regist_valid", "0") != "0"
            or fields.get("issue_valid", "0") != "0"
            or fields.get("ctrl_valid", "0") != "0"
            or fields.get("full", "0") != "0"
        )
    if tag == "issue_queue_storage" and index_name == "entry":
        return fields.get("valid", "0") != "0"
    if tag == "issue_queue_storage":
        return fields.get("regist", "0") != "0" or fields.get("full", "0") != "0"
    if tag == "rob" and index_name == "entry":
        return fields.get("pc", "0").strip("0") != "" or fields.get("complete", "0") != "0"
    if tag == "rob":
        return (
            fields.get("regist", "0") != "0"
            or fields.get("complete", "0") != "0"
            or fields.get("head_ack", "0") != "0"
            or fields.get("full", "0") != "0"
        )
    if tag == "completion_buffer" and index_name == "entry":
        return fields.get("valid", "0") != "0" or fields.get("write_valid", "0") != "0"
    if tag == "completion_buffer":
        return (
            fields.get("head_valid", "0") != "0"
            or fields.get("full", "0") != "0"
            or fields.get("push", "0") != "0"
            or fields.get("pop", "0") != "0"
        )
    if tag == "write_back":
        return fields.get("valid", "0") != "0" or fields.get("preg_wreq.en", "0") != "0"
    if tag == "commit":
        return fields.get("rob_ack", "0") != "0"
    if tag == "creg_file":
        return fields.get("w_en", "0") != "0"
    if tag == "preg_file":
        return fields.get("w_en", "0") != "0" or fields.get("f_en", "0") != "0"
    if tag == "rat":
        return fields.get("regist", "0") != "0" or fields.get("free", "0") != "0"
    return any(value not in {"0", "0000000000000000", "00000000"} for value in fields.values())


def trim_leading_reset_snapshots(snapshots: list[CycleSnapshot]) -> list[CycleSnapshot]:
    first_non_reset = 0
    while first_non_reset < len(snapshots) and snapshot_is_reset(snapshots[first_non_reset]):
        first_non_reset += 1
    return snapshots[first_non_reset:]


def snapshot_is_reset(snapshot: CycleSnapshot) -> bool:
    return any(
        event.fields.get("rst", "0") != "0" or event.fields.get("reset", "0") != "0"
        for event in snapshot.events
    )


def ooo_event_name(
    tag: str,
    fields: dict[str, str],
    payload: str,
    index_name: str | None,
    index: int | None,
    active: bool,
) -> str:
    if tag == "pc":
        return f"PC {hex_value(fields.get('curr_pc', '0'))} -> {hex_value(fields.get('next_pc', '0'))}"
    if tag == "instr_fetch":
        return f"fetch {hex_value(fields.get('ibus_addr', '0'))}"
    if tag == "instr_decode":
        return f"decode {hex_value(fields.get('pc', '0'))} 0x{fields.get('instr', '0')[-8:]}"
    if tag == "dispatch":
        if fields.get("ctrl_valid", "0") != "0":
            action = "flush" if fields.get("ctrl_type", "0") != "0" else "confirm"
            return f"dispatch {action} -> {hex_value(fields.get('ctrl_target', '0'))}"
        return f"dispatch rob={fields.get('rob', '?')} type={fields.get('type', '?')}"
    if tag == "spec_ctrl":
        if fields.get("flush_fire", "0") != "0":
            return f"spec flush -> {hex_value(fields.get('br_target', '0'))}"
        if fields.get("br_fire", "0") != "0":
            return f"spec confirm mask={fields.get('br_spec_mask', '?')}"
        if fields.get("step_fire", "0") != "0":
            return f"spec snapshot mask={fields.get('step_mask', '?')}"
        return "spec_ctrl"
    if tag == "issue_queue_storage" and index_name == "entry":
        return f"IQ[{index}] rob={fields.get('rob', '?')} type={fields.get('type', '?')}"
    if tag == "issue_queue":
        return f"IQ issue={fields.get('issue_valid', '?')} new_rob={fields.get('new_rob', '?')}"
    if tag == "rob" and index_name == "entry":
        suffix = "C" if fields.get("complete", "0") != "0" else "P"
        return f"ROB[{index}] {suffix} {hex_value(fields.get('pc', '0'))} 0x{fields.get('instr', '0')[-8:]}"
    if tag in {
        "backend_alu_pipe",
        "backend_mul_pipe",
        "backend_div_pipe",
        "backend_bru_pipe",
        "backend_lsu_pipe",
    }:
        return f"{tag.removeprefix('backend_').replace('_', ' ')} rob={fields.get('rob', '?')}"
    if tag == "exec_buffer":
        return f"execbuf in={fields.get('in_rob', '?')} out={fields.get('out_rob', '?')}"
    if tag in {"alu", "mul", "div", "bru", "lsu"}:
        if tag == "bru":
            return f"BRU rob={fields.get('rob', '?')} target={hex_value(fields.get('actual_target', '0'))}"
        if tag == "lsu":
            return f"LSU rob={fields.get('rob', '?')} data={hex_value(fields.get('completion_data', '0'))}"
        return (
            f"{tag.upper()} rob={fields.get('completion_rob', '?')} "
            f"res={hex_value(fields.get('completion_data', fields.get('res', '0')))}"
        )
    if tag == "completion_buffer" and index_name == "entry":
        if fields.get("write_valid", "0") != "0":
            return (
                f"CB[{index}] write rob={fields.get('write_rob', '?')} "
                f"dst=p{fields.get('write_dst', '?')}"
            )
        if fields.get("valid", "0") != "0":
            return f"CB[{index}] rob={fields.get('rob', '?')} dst=p{fields.get('dst', '?')}"
        return f"CB[{index}] idle"
    if tag == "write_back":
        return f"WB rob={fields.get('cp.rob', '?')} p{fields.get('preg_wreq.rd', '?')}"
    if tag == "commit":
        return f"commit {hex_value(fields.get('pc', '0'))} x{fields.get('creg_rd', '?')}"
    if tag == "rat":
        return f"RAT alloc=p{fields.get('alloc', '?')} free_count={fields.get('free_count', '?')}"
    if index_name is not None:
        return f"{tag} {index_name}[{index}]"
    return tag if active else f"{tag} idle"


def rob_instr_event(
    time: int,
    event: LogEvent,
    header: dict[str, str],
    rob_instance_ids: dict[tuple[int, str, str], int],
    rob_slot_instances: dict[int, int],
    pc_instr_instance_ids: dict[tuple[str, str], int],
    next_instance: int,
) -> tuple[InstrEvent, int] | None:
    if event.index is None:
        return None
    pc = event.fields.get("pc", "0")
    instr = event.fields.get("instr", "0")
    if int_value(instr) == 0:
        return None
    if not rob_slot_live(event.index, header):
        rob_slot_instances.pop(event.index, None)
        return None

    key = (event.index, pc, instr)
    allocated = 0
    pc_key = (pc, instr)
    if pc_key in pc_instr_instance_ids:
        rob_instance_ids[key] = pc_instr_instance_ids[pc_key]
    elif key not in rob_instance_ids:
        rob_instance_ids[key] = next_instance
        pc_instr_instance_ids[pc_key] = next_instance
        allocated = 1
    instance = rob_instance_ids[key]
    rob_slot_instances[event.index] = instance
    name = f"ROB[{event.index}]"
    if event.fields.get("complete", "0") != "0":
        name += " complete"
    return InstrEvent(time, instance, name, event.name, event.fields), allocated


def pc_instr_event(
    time: int,
    event: LogEvent,
    pc_instr_instance_ids: dict[tuple[str, str], int],
    next_instance: int,
) -> tuple[InstrEvent | None, int]:
    pc_instr = event_pc_instr(event)
    if pc_instr is None:
        return None, 0
    pc, instr, stage = pc_instr
    key = (pc, instr)
    allocated = 0
    if key not in pc_instr_instance_ids:
        pc_instr_instance_ids[key] = next_instance
        allocated = 1
    fields = dict(event.fields)
    fields["pc"] = pc
    fields["instr"] = instr
    return InstrEvent(time, pc_instr_instance_ids[key], stage, event.name, fields), allocated


def event_pc_instr(event: LogEvent) -> tuple[str, str, str] | None:
    if event.tag == "instr_fetch":
        if event.fields.get("ready", "0") == "0":
            return None
        pc = event.fields.get("fetch_pc", "0")
        instr = event.fields.get("fetch_instr", "0")
        stage = "Fetch"
    elif event.tag == "instr_decode":
        if event.fields.get("ready", "0") == "0":
            return None
        pc = event.fields.get("pc", "0")
        instr = event.fields.get("instr", "0")
        stage = "Decode"
    elif event.tag == "commit":
        if event.fields.get("rob_ack", "0") == "0":
            return None
        pc = event.fields.get("pc", "0")
        instr = event.fields.get("instr", "0")
        stage = "Commit"
    else:
        return None

    if int_value(instr) == 0:
        return None
    return pc, instr, stage


def non_rob_instr_events(
    time: int,
    event: LogEvent,
    rob_instance_ids: dict[tuple[int, str, str], int],
    rob_slot_instances: dict[int, int],
) -> list[InstrEvent]:
    if event.tag == "reg_read":
        return reg_read_instr_events(time, event, rob_instance_ids, rob_slot_instances)
    maybe = non_rob_instr_event(time, event, rob_instance_ids, rob_slot_instances)
    return [] if maybe is None else [maybe]


def non_rob_instr_event(
    time: int,
    event: LogEvent,
    rob_instance_ids: dict[tuple[int, str, str], int],
    rob_slot_instances: dict[int, int],
) -> InstrEvent | None:
    if not instruction_event_is_valid(event):
        return None

    if event.tag in {"alu", "bru", "lsu"}:
        rob = event.fields.get("completion_rob")
        if rob is None:
            rob = event.fields.get("rob")
    elif event.tag in {"mul", "div"}:
        return None
    elif event.tag == "completion_buffer" and event.fields.get("write_valid", "0") != "0":
        rob = event.fields.get("write_rob")
    elif event.tag == "exec_buffer":
        rob = event.fields.get("out_rob")
    else:
        rob = event.fields.get("rob")
    if rob is None:
        rob = event.fields.get("cp.rob")
    if rob is None:
        return None

    instance = rob_slot_instance(rob, rob_instance_ids, rob_slot_instances)
    if instance is None:
        return None

    stage = {
        "issue_queue_storage": f"IQ[{event.index}]",
        "backend_alu_pipe": "ALU Pipe",
        "backend_mul_pipe": "MUL Pipe",
        "backend_div_pipe": "DIV Pipe",
        "backend_bru_pipe": "BRU Pipe",
        "backend_lsu_pipe": "LSU Pipe",
        "exec_buffer": "Exec Buffer",
        "alu": "ALU",
        "mul": "MUL",
        "div": "DIV",
        "bru": "BRU",
        "lsu": "LSU",
        "completion_buffer": f"CB[{event.index}]",
        "write_back": "Write Back",
    }.get(event.tag)
    if stage is None:
        return None
    return InstrEvent(time, instance, stage, event.name, event.fields)


def reg_read_instr_events(
    time: int,
    event: LogEvent,
    rob_instance_ids: dict[tuple[int, str, str], int],
    rob_slot_instances: dict[int, int],
) -> list[InstrEvent]:
    if event.index_name not in {"alu", "mul", "div", "bru", "lsu"}:
        return []

    events: list[InstrEvent] = []
    if event.fields.get("read_accept", "0") != "0":
        instr_event = rob_index_instr_event(
            time,
            event,
            rob_instance_ids,
            rob_slot_instances,
            event.fields.get("read_accept_rob"),
            "Reg Read",
        )
        if instr_event is not None:
            events.append(instr_event)

    if event.fields.get("exec_valid", "0") != "0":
        instr_event = rob_index_instr_event(
            time,
            event,
            rob_instance_ids,
            rob_slot_instances,
            event.fields.get("exec_rob"),
            "Reg Read Out",
        )
        if instr_event is not None:
            events.append(instr_event)
    return events


def rob_index_instr_event(
    time: int,
    event: LogEvent,
    rob_instance_ids: dict[tuple[int, str, str], int],
    rob_slot_instances: dict[int, int],
    rob: str | None,
    stage: str,
) -> InstrEvent | None:
    instance = rob_slot_instance(rob, rob_instance_ids, rob_slot_instances)
    if instance is None:
        return None
    return InstrEvent(time, instance, stage, event.name, event.fields)


def rob_slot_instance(
    rob: str | None,
    rob_instance_ids: dict[tuple[int, str, str], int],
    rob_slot_instances: dict[int, int],
) -> int | None:
    if rob is None:
        return None
    rob_idx = dec_value(rob)
    if rob_idx in rob_slot_instances:
        return rob_slot_instances[rob_idx]
    candidates = [
        (key, instance)
        for key, instance in rob_instance_ids.items()
        if key[0] == rob_idx
    ]
    if not candidates:
        return None
    key, instance = max(candidates, key=lambda item: item[1])
    return instance


def instruction_event_is_valid(event: LogEvent) -> bool:
    if event.tag == "issue_queue_storage":
        return event.index_name == "entry" and event.fields.get("valid", "0") != "0"
    if event.tag in {
        "backend_alu_pipe",
        "backend_mul_pipe",
        "backend_div_pipe",
        "backend_bru_pipe",
        "backend_lsu_pipe",
    }:
        return (
            event.fields.get("issue_valid", "0") != "0"
            or event.fields.get("exec_valid", "0") != "0"
        )
    if event.tag == "alu":
        return event.fields.get("completion_valid", "0") != "0"
    if event.tag == "bru":
        return (
            event.fields.get("br_valid", "0") != "0"
            or event.fields.get("completion_valid", "0") != "0"
        )
    if event.tag == "lsu":
        return (
            event.fields.get("valid", "0") != "0"
            or event.fields.get("load_pending", "0") != "0"
            or event.fields.get("completion_valid", "0") != "0"
        )
    if event.tag in {"mul", "div"}:
        return (
            event.fields.get("busy", "0") != "0"
            or event.fields.get("completion_valid", "0") != "0"
        )
    if event.tag == "exec_buffer":
        return event.fields.get("out_valid", "0") != "0"
    if event.tag == "completion_buffer":
        return event.index_name == "entry" and (
            event.fields.get("write_valid", "0") != "0"
            or event.fields.get("valid", "0") != "0"
        )
    if event.tag == "write_back":
        return event.fields.get("valid", "0") != "0"
    return event.active


def rob_slot_live(index: int, header: dict[str, str]) -> bool:
    head = dec_value(header.get("head_idx", "0"))
    tail = dec_value(header.get("tail_idx", "0"))
    full = header.get("full", "0") != "0"
    size = 8
    if full:
        return True
    head_slot = head % size
    tail_slot = tail % size
    if head == tail:
        return False
    if head_slot < tail_slot:
        return head_slot <= index < tail_slot
    return index >= head_slot or index < tail_slot


def parse_fields(payload: str) -> dict[str, str]:
    return {match.group(1): match.group(2).strip() for match in KEY_VALUE_RE.finditer(payload)}


def build_stage_trace(snapshots: list[CycleSnapshot], include_idle: bool = True) -> dict[str, Any]:
    rows = infer_rows(snapshots)
    row_to_tid = {row: index + 1 for index, row in enumerate(rows)}
    events = metadata_events("OoO CPU State by Unit", rows, row_to_tid)

    for snapshot in snapshots:
        row_counts: dict[str, int] = {}
        for event in snapshot.events:
            if not include_idle and not event.active:
                continue
            row_counts[event.row] = row_counts.get(event.row, 0) + 1
            events.append(
                complete_event(
                    name=event.name,
                    category="active" if event.active else "idle",
                    tid=row_to_tid[event.row],
                    cycle=snapshot.cycle,
                    args={
                        "time": event.time,
                        "tag": event.tag,
                        "row_event": row_counts[event.row],
                        "raw": event.raw,
                        **event.fields,
                    },
                )
            )

    return {"displayTimeUnit": "ns", "traceEvents": events}


def build_instruction_trace(snapshots: list[CycleSnapshot]) -> dict[str, Any]:
    first_seen: dict[int, InstrEvent] = {}
    for snapshot in snapshots:
        for event in snapshot.instr_events:
            first_seen.setdefault(event.instance, event)

    row_to_tid = {instance: index + 1 for index, instance in enumerate(sorted(first_seen))}
    row_names = {
        instance: instruction_row_name(instance, event)
        for instance, event in sorted(first_seen.items())
    }
    events = metadata_events("OoO CPU State by Instruction", row_names, row_to_tid)

    for snapshot in snapshots:
        for event in snapshot.instr_events:
            events.append(
                complete_event(
                    name=event.stage,
                    category="instruction",
                    tid=row_to_tid[event.instance],
                    cycle=snapshot.cycle,
                    args={"time": event.time, "instance": event.instance, **event.fields},
                )
            )

    return {"displayTimeUnit": "ns", "traceEvents": events}


def infer_rows(snapshots: list[CycleSnapshot]) -> list[str]:
    seen = {event.row for snapshot in snapshots for event in snapshot.events}
    if any(stage in seen for stage in PIPELINE_STAGES):
        preferred = list(PIPELINE_STAGES) + list(OLD_CONTROL_ROWS)
    else:
        preferred = list(OOO_ROWS)
    return [row for row in preferred if row in seen] + sorted(seen - set(preferred))


def metadata_events(
    process_name: str,
    rows: Iterable[str] | dict[int, str],
    row_to_tid: dict[Any, int],
) -> list[dict[str, Any]]:
    events: list[dict[str, Any]] = [
        {"name": "process_name", "ph": "M", "pid": 1, "tid": 0, "args": {"name": process_name}}
    ]

    row_items = rows.items() if isinstance(rows, dict) else ((row, row) for row in rows)
    for sort_index, (row_key, row_name) in enumerate(row_items):
        tid = row_to_tid[row_key]
        events.append({"name": "thread_name", "ph": "M", "pid": 1, "tid": tid, "args": {"name": row_name}})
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


def complete_event(name: str, category: str, tid: int, cycle: int, args: dict[str, Any]) -> dict[str, Any]:
    return {"name": name, "cat": category, "ph": "X", "pid": 1, "tid": tid, "ts": cycle, "dur": 1, "args": args}


def instruction_row_name(instance: int, event: InstrEvent) -> str:
    pc = hex_value(event.fields.get("pc", event.fields.get("curr_pc", "0")))
    instr = event.fields.get("instr", event.fields.get("data", "0"))
    if instr:
        return f"I{instance:04d} {pc} 0x{instr[-8:]}"
    return f"I{instance:04d}"


def hex_value(value: str) -> str:
    value = value.strip()
    if not value:
        return "0x0"
    try:
        return f"0x{int(value, 16):x}"
    except ValueError:
        try:
            return f"0x{int(value, 10):x}"
        except ValueError:
            return value


def int_value(value: str) -> int:
    value = value.strip()
    if not value:
        return 0
    try:
        return int(value, 16)
    except ValueError:
        try:
            return int(value, 10)
        except ValueError:
            return 0


def dec_value(value: str) -> int:
    value = value.strip()
    if not value:
        return 0
    try:
        return int(value, 10)
    except ValueError:
        return int_value(value)


def write_trace(trace: dict[str, Any], output_path: Path, pretty: bool = False) -> None:
    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("w", encoding="utf-8") as output_file:
        if pretty:
            json.dump(trace, output_file, indent=2)
        else:
            json.dump(trace, output_file, separators=(",", ":"))
        output_file.write("\n")
