# RISC-V CPU Core Design

# Code Organization

## Units & Registers

In the pipeline cpu architecture, modules are seperated **STRICTLY** into units
& registers:
Registers are responsible for storing data and the 01 bits. Registers should be
synchronized by the external inputs: `clk` & `rst`.
Units are logical components that operate on the registers. Efforts should be
made to make sure units are pure combinational logic that reflect the state of
registers. Though exceptions are made in the execution unit where synchronized
logic is necessary for multi-cycle multiplication and division.

## Data & Operation

All possible instruction decoding should happen in the instruction decode unit,
as the name suggests.
Sometimes it is tempting to put simple decoding logic inside other units down
the pipeline, but such code should be avoided to one's best abilities.
As a solution for directing the execution, every unit after the instruction
decode unit should purely rely on a operation struct object.
Such object should direct the 'behavior' of the corresponding unit.
For information needed that is not extractable during the instruction decode
phase (e.g. branch address, memory access address), we label such information as
'data'.
The result of such code structure should be that operations are passed down the
pipeline without modification, and the data needed by a unit should be provided
by the previous unit(s).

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
