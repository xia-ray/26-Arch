`ifndef SIG_COM_SV
`define SIG_COM_SV

interface sig_com #(
    parameter type DataT = logic
);
  DataT data;

  modport src(output data);
  modport dst(input data);
endinterface  // sig_com

`endif
