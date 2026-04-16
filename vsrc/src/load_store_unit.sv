`ifndef __LOAD_STORE_UNIT_SV
`define __LOAD_STORE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core.sv"
`endif

import common::*;
import core_pkg::*;

/**
 * Load / write data to memory.
 *
 * If the load / write doesn't happend instantly, the `freeze` output will be
 * enabled.
 */
module load_store_unit (
  /* From EXU */
  input ls_in_t in,
  /* DBus */
  output dbus_req_t  dreq,
  input  dbus_resp_t dresp,
  /* Stall */
  output logic stall,
  /* Output */
  output ls_out_t out
);

u3 offset;
u8 strobe;

always_comb begin : strobe_cal
  offset = in.ls_addr[2:0];
  if (in.ls_op.ls_type == LS_STORE) begin
    case(in.ls_op.size)
      MSIZE1: strobe = 8'b0000_0001 << offset;
      MSIZE2: strobe = 8'b0000_0011 << offset;
      MSIZE4: strobe = 8'b0000_1111 << offset;
      MSIZE8: strobe = 8'b1111_1111 << offset;
      default: begin
        strobe = 8'b0;
        $fatal(1, "Invalid ls size: %b.", in.ls_op.size);
      end
    endcase
  end else begin
    strobe = 8'b0;
  end
end

/* Exception Detection Logic */
logic is_misaligned;
always_comb begin: misaligned_check
  is_misaligned = 1'b0;
  if (in.ls_op.ls_type != LS_NONE) begin
    case (in.ls_op.size)
      MSIZE2: is_misaligned = (in.ls_addr[0] != 1'b0);
      MSIZE4: is_misaligned = (in.ls_addr[1:0] != 2'b00);
      MSIZE8: is_misaligned = (in.ls_addr[2:0] != 3'b000);
      default: is_misaligned = 1'b0; // MSIZE1 (Byte) is always aligned
    endcase
  end
end

always_comb begin : dbus_req_driver
  dreq.valid = (in.ls_op.ls_type != LS_NONE) && !is_misaligned;
  dreq.addr  = in.ls_addr;
  dreq.size  = in.ls_op.size;
  dreq.strobe = strobe;
  dreq.data = in.ls_data << (offset * 8);
end

logic done;
word_t inter;
word_t ldata;
always_comb begin : dbus_resp_driver
  done = dresp.addr_ok & dresp.data_ok;
  ldata = '0;
  inter = dresp.data >> (offset * 8);
  if (in.ls_op.ls_type == LS_LOAD) begin
    if (in.ls_op.sgn) begin
      case(in.ls_op.size)
        MSIZE1: ldata = `SGNEXT(inter, 8, 64);
        MSIZE2: ldata = `SGNEXT(inter, 16, 64);
        MSIZE4: ldata = `SGNEXT(inter, 32, 64);
        MSIZE8: ldata = inter;
        default: ldata = '0;
      endcase
    end else begin
      case(in.ls_op.size)
        MSIZE1: ldata = {56'b0, inter[7:0]};
        MSIZE2: ldata = {48'b0, inter[15:0]};
        MSIZE4: ldata = {32'b0, inter[31:0]};
        MSIZE8: ldata = inter;
        default: ldata = '0;
      endcase
    end
  end
end

always_comb begin : res_driver
  stall = 1'b0;
  out.exc = '0;
  if (in.ls_op.ls_type != LS_NONE) begin
    if (is_misaligned) begin
      out.exc.present = 1'b1;
      out.exc.val     = in.ls_addr;
      out.exc.cause   = (in.ls_op.ls_type == LS_STORE) ? 64'd6 : 64'd4;
    end 
  end

  /* Results */
  out.skip = (in.ls_op.ls_type != LS_NONE) && (in.ls_addr[31] == 0);
  out.ldata = ldata;
  out.lflag = (in.ls_op.ls_type == LS_LOAD) && done && !out.exc.present;

  /* Wait for Memory (Only stall if there is NO exception) */
  if (!out.exc.present) begin
    case (in.ls_op.ls_type)
      LS_LOAD: begin
        if (!done) begin
          stall = 1'b1;
          out.skip = '0;
          out.ldata = '0;
          out.lflag = '0;
        end
      end
      LS_STORE: begin
        if (!done) begin
          stall = 1'b1;
          out.skip = '0;
          out.ldata = '0;
          out.lflag = '0;
        end
      end
      default: begin end
    endcase
  end
end

endmodule

`endif