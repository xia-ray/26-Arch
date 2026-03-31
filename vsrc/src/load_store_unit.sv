`ifndef __LOAD_STORE_UNIT_SV
`define __LOAD_STORE_UNIT_SV

`ifdef VERILATOR
`include "include/common.sv"
`include "include/core_common.sv"
`endif

import common::*;
import core_common::*;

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
  output ls_out_t out,
  output logic except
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

always_comb begin : dbus_req_driver
  dreq.valid = in.ls_op.ls_type != LS_NONE;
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
  except = 1'b0;
  /* Pass from in. */
  out.wb_data_rf = in.wb_data_rf;
  out.wb_data_csr = in.wb_data_csr;
  out.wb_op = in.wb_op;
  out.pc = in.pc;
  out.instr = in.instr;
  out.trap = in.trap;
  out.skip = in.skip;

  /* Wait for Memory */
  case (in.ls_op.ls_type)
    LS_LOAD: begin
      if (done) begin
        out.wb_data_rf = ldata;
      end else begin
        stall = 1'b1;
        out = LSDEFAULT;
      end
    end
    LS_STORE: begin
      if (!done) begin
        stall = 1'b1;
        out = LSDEFAULT;
      end
    end
    default: begin end
  endcase
end

endmodule

`endif
