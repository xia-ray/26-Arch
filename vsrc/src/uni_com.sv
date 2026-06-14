`ifndef UNI_COM_SV
`define UNI_COM_SV

interface uni_com #(parameter type DataT = logic);

  logic valid;
  logic consume;
  DataT data;

  modport src(output valid, input consume, output data);

  modport dst(input valid, output consume, input data);

endinterface  // uni_com

`endif
