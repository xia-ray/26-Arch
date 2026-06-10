`ifndef BI_COM_SV
`define BI_COM_SV

interface bi_com #(
  parameter type ReqT = logic,
  parameter type RespT = logic
);

  logic valid;
  logic accept;
  logic done;
  ReqT req_data;
  RespT resp_data;

  modport req(
    output valid,
    output req_data,
    input accept,
    input done,
    input resp_data
  );

  modport resp(
    input valid,
    input req_data,
    output accept,
    output done,
    output resp_data
  );
  
endinterface // bi_com

`endif