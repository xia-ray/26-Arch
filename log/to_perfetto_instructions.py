#!/usr/bin/env python3
"""Create a Perfetto trace with dynamic instructions as rows."""

from __future__ import annotations

import argparse

from cpu_state_perfetto import (
    add_common_args,
    build_instruction_trace,
    parse_log,
    write_trace,
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Convert cpu_log.log to a Perfetto JSON trace where time is the "
            "x axis and ROB-tracked dynamic instructions are the y axis."
        )
    )
    add_common_args(parser, "instructions")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    snapshots = parse_log(
        args.input,
        start_cycle=args.start_cycle,
        end_cycle=args.end_cycle,
        max_cycles=args.max_cycles,
    )
    trace = build_instruction_trace(snapshots)
    write_trace(trace, args.output, pretty=args.pretty)
    print(f"Wrote {args.output}")


if __name__ == "__main__":
    main()
