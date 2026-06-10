`ifndef UNI_COM_SV
`define UNI_COM_SV

interface uni_com #(
  parameter type DataT = logic
);

  logic valid;
  logic ack;
  DataT data;

  modport src(
    output valid,
    input ack,
    output data
  );

  modport dst(
    input valid,
    output ack,
    input data
  );
  
endinterface // uni_com

`endif