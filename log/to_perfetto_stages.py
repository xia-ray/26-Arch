#!/usr/bin/env python3
"""Create a Perfetto trace with pipeline stages and control units as rows."""

from __future__ import annotations

import argparse

from cpu_state_perfetto import (
    add_common_args,
    build_stage_trace,
    parse_log,
    write_trace,
)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=(
            "Convert cpu_log.log to a Perfetto JSON trace where time is the "
            "x axis and OoO pipeline units/queues/register files are the y axis."
        )
    )
    add_common_args(parser, "stages")
    parser.add_argument(
        "--hide-idle",
        action="store_true",
        help="Omit bubble/idle slices and show only active instructions or unit events.",
    )
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    snapshots = parse_log(
        args.input,
        start_cycle=args.start_cycle,
        end_cycle=args.end_cycle,
        max_cycles=args.max_cycles,
    )
    trace = build_stage_trace(snapshots, include_idle=not args.hide_idle)
    write_trace(trace, args.output, pretty=args.pretty)
    print(f"Wrote {args.output}")


if __name__ == "__main__":
    main()
