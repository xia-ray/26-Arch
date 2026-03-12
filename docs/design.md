# RISC-V CPU Core Design

## Architecture

```d2
classes: {
  extern: {
    shape: rectangle
  }
  reg: {
    style: {
      double-border: true
    }
  }
  regs: {
    style: {
      double-border: true
      multiple: true
    }
  }
  unit: {
    shape: parallelogram
  }
  special unit: {
    shape: hexagon
  }
}

External: {
  clk.class: extern
  rst.class: extern
  ibus.class: extern
  dbus.class: extern
}

Pipeline: {
  Register File.class: regs
  PC.class: reg
  Core: {
    Intermediate 0.class: reg
    Intermediate 1.class: reg
    Intermediate 2.class: reg
    Intermediate 3.class: reg
    Intermediate 4.class: reg

    IFU: {
      class: unit
    }
    IDU.class: unit
    EXU.class: unit
    LSU.class: unit
    WBU.class: unit
    IFU -> Intermediate 0
    Intermediate 0 -> IDU -> Intermediate 1
    Intermediate 1 -> EXU -> Intermediate 2
    Intermediate 2 -> LSU -> Intermediate 3
    Intermediate 3 -> WBU -> Intermediate 4
  }
  FWD.class: special unit
  BU.class: special unit

  pc <-> Core.IFU
  Core.IDU <- Register File: Read
  Register File <- Core.WBU: Write
  Core.Intermediate 2 -> FWD
  Core.Intermediate 3 -> FWD
  FWD -> Core.EXU
  Core.Intermediate 2 -> BU -> Core.IFU
}

Test Suite: {
  Commit
  Registers
  Trap
}

External.rst -> Pipeline.pc
External.ibus -> Pipeline.Core.IFU
External.dbus -> Pipeline.Core.LSU
External.clk -> Pipeline.Core
External.clk -> Pipeline
Pipeline.Core.Intermediate 4 -> Test Suite.Commit
Pipeline.Register File -> Test Suite.Registers
Pipeline.Core.Intermediate 4 -> Test Suite.Trap
```

## Design Rules

### Exception Handling

The CPU should be prepared for all possible inputs and ending in some invalid or
inrecoverable state must be impossible.
To prevent those situations from happening, the following design choices are
made:

All pipeline registers must contain a `logic` indicating if an exception has
happened.
Wherever that exception happens, the unit introducing the exception **MUST**
fill out the respond values with a **VALID** NOP and let the pipeline continue
correctly.
This is so that units don't have to check the flag everytime before doing actual
work.

An exception can only abort the simulation when it reaches the end of the
pipeline (after the write back finishes).
This means it is considered **LEGAL** to have rare cases where the simulation
ends with invalid states inside the pipeline.

Even though some cases are not theoretically reachable in the code base, they
should still be well handled and a `$fatal` assertion may be thrown in those
cases.
Don't it possible for the cpu to carry on executing if some invalid state is
present.
