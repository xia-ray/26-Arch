`ifndef __SIGNAL_SLOT_SV
`define __SIGNAL_SLOT_SV

module signal_slot #(
  /* Data Type */
  parameter type T = logic,
  parameter logic overwrite = 0, discard = 0
)(
  input logic clk,
  input logic rst,
  /* Data IO */
  input T din,
  output T dout,
  /* Logic Control */
  input logic push,
  output logic has_signal,
  input logic ack
);

always_ff @(posedge clk) begin: input_driver
  /* Reset. */
  if (rst) begin
    has_signal <= 1'b0;
  end else begin
    if (ack & push) begin // this is valid
      if (!has_signal)
        $fatal(1, "Trying to acknowledge an empty signal slot.");
      dout <= din;
      /* No need to touch has_signal. */
    end if (ack) begin
      if (!has_signal)
        $fatal(1, "Trying to acknowledge an empty signal slot.");
      has_signal <= 1'b0;
    end if (push) begin
      if (has_signal) begin
        if (overwrite) begin
          dout <= din;
          has_signal <= 1'b1;
        end else if (discard) /* Do nothing. */;
        else $fatal(1, "Trying to push into a filled signal slot.");
      end else begin
        dout <= din;
        has_signal <= 1'b1;
      end
    end else /* Do nothing. */;
  end
end

endmodule

`endif
