`ifndef PIPELINE_COM_SV
`define PIPELINE_COM_SV

interface pipeline_com #(
    parameter type DataT = logic,
    parameter type CtrlT = logic
);

  logic  valid;
  logic  consume;
  logic  ctrl;
  DataT  data;
  CtrlT  ctrl_data;

  modport src(
    output valid,
    input consume,
    input ctrl,
    output data,
    input ctrl_data
  );

  modport dst(
    input valid,
    output consume,
    output ctrl,
    input data,
    output ctrl_data
  );

endinterface  // pipeline_com

`endif
