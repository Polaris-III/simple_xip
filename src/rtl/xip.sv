//=============================================================================
// XIP module (Write not supported)
// Random access only (no sequential read)
// Wrap-around not supported
//=============================================================================
`timescale 1ns/1ps

// xip#(
//   .TECHNOLOGY(0),
// ) xip (
//   .clk_i       (),
//   .rst_ni      (),
//   .test_mode_i (),
//   .cfg_if      (),
//   .sys_if      (),
//   .io_i        (),
//   .io_o        (),
//   .io_oe_o     (),
//   .cs_no       (),
//   .sck_o       ()
// );

module xip
  import obi_pkg::*;
  #(
  parameter TECHNOLOGY   = 0,
  parameter CFG_ADDR_BITS= 8,
  parameter CS_DELAY_CYCS= 0
  ) (
  input  logic        clk_i,
  input  logic        rst_ni,
  input  logic        test_mode_i,
  OBI_BUS.Subordinate cfg_if,
  OBI_BUS.Subordinate sys_if,
  input  logic [3:0]  io_i,
  output logic [3:0]  io_o,
  output logic [3:0]  io_oe_o,
  output logic        cs_no,
  output logic        sck_o
  );

  // Tie-down unused sigs
  always_comb begin
    sys_if.gntpar    ='0;
    sys_if.rvalidpar ='0;
    sys_if.rid       ='0;
    sys_if.err       ='0;
    sys_if.r_optional='0;
    cfg_if.gntpar    ='0;
    cfg_if.rvalidpar ='0;
    cfg_if.rid       ='0;
    cfg_if.err       ='0;
    cfg_if.r_optional='0;
  end

  typedef enum {
    ST_IDLE,
    ST_SET_DATA,
    ST_GET_DATA,
    ST_DELAY
  } state_t;
  state_t st_act_r;
  state_t st_nxt_w;

  logic COND_AHS_SYS;
  logic COND_RHS_SYS;
  logic COND_AHS_CFG;
  logic COND_RHS_CFG;

  always_comb begin
    COND_AHS_SYS= sys_if.req   & sys_if.gnt;
    COND_RHS_SYS= sys_if.rready& sys_if.rvalid;
    COND_AHS_CFG= cfg_if.req   & cfg_if.gnt;
    COND_RHS_CFG= cfg_if.rready& cfg_if.rvalid;
  end

  localparam bit [7:0] OPC_LEGACY =8'h03;
  localparam bit [7:0] OPC_FAST   =8'h0B;
  localparam bit [7:0] OPC_DUALOUT=8'h3B;
  localparam bit [7:0] OPC_QUADOUT=8'h6B;
  localparam bit [7:0] OPC_DUALIO =8'hBB;
  localparam bit [7:0] OPC_QUADIO =8'hEB;
  localparam bit [7:0] OPC_DUALIOC=8'hBB;
  localparam bit [7:0] OPC_QUADIOC=8'hEB;
  localparam bit [7:0] VAL_MODE_C =8'h20;
  localparam bit [7:0] VAL_MODE_NC=8'h00;

  typedef enum logic [2:0] {
    SMODE_LEGACY , // 0 (1-1-1 only)
    SMODE_FAST   , // 1 (1-1-1 only)
    SMODE_DUALOUT, // 2 (1-1-2)
    SMODE_QUADOUT, // 3 (1-1-4)
    SMODE_DUALIO , // 4 (1-2-2)
    SMODE_QUADIO , // 5 (1-4-4)
    SMODE_DUALIOC, // 6 (1-2-2 / 0-2-2)
    SMODE_QUADIOC  // 7 (1-4-4 / 0-4-4)
  } mode_t;
  mode_t mode_cfg_r;
  mode_t mode_r;

  always_comb
    cfg_if.gnt= 1'b1;

  always_ff@(posedge clk_i or negedge rst_ni)
    if(!rst_ni) begin
      mode_cfg_r   <= SMODE_FAST;
      cfg_if.rvalid<= '0;
      cfg_if.rdata <= '0;
    end
    else begin
      if(COND_AHS_CFG) begin
        cfg_if.rvalid<= '1;
        if(cfg_if.addr[CFG_ADDR_BITS-1:0]=={CFG_ADDR_BITS{1'b0}})
          if(cfg_if.we) begin
            if(cfg_if.be[0]) mode_cfg_r<= mode_t'(cfg_if.wdata[2:0]);
            cfg_if.rdata<= {29'h0, mode_cfg_r};
          end
          else
            cfg_if.rdata<= {29'h0, mode_cfg_r};
      end
      else begin
        cfg_if.rvalid<= '0;
        cfg_if.rdata <= '0;
      end
    end
  
  logic [ 1:0] continuous_r; // 0 - none, 1 - dualio, 2 - quadio
  logic [23:0] addr_r;       // reg
  logic [ 5:0] counter_r;
  logic [ 5:0] target_r;
  logic [ 5:0] target_w;
  logic        gate_r;

  logic        ahs_sys_r;
  logic [23:0] addr_sys_r;

  typedef enum logic [1:0] {
    LUTIL_SINGLE,
    LUTIL_DUAL,
    LUTIL_QUAD
  } lutil_t;

  lutil_t      lutil_r;
  lutil_t      lutil_w;
  logic [ 2:0] lutil_pos_r;
  logic [ 2:0] lutil_pos_w;
  logic [ 7:0] dummy_pos_r;
  logic [ 7:0] dummy_pos_w;
  logic [55:0] oword_sr;
  logic [55:0] oword_w;

  // -> conditioned lutil (start byte pos)
  // 0 instr
  // 1 addr
  // 2 addr
  // 3 addr
  // 4 mode
  // 5 dummy
  // 6 dummy
  // <- unconditioned lutil
  // data
  // data
  // data
  // data


  logic [7:0] delay_cnt_r;

  always_ff@(negedge clk_i or negedge rst_ni)
    if(!rst_ni) begin
      addr_r       <= '0;
      gate_r       <= '0;
      st_act_r     <= ST_IDLE;
      mode_r       <= SMODE_LEGACY;
      cs_no        <= '1;
      counter_r    <= '0;
      
      target_r     <= '0;
      dummy_pos_r  <= '0;
      oword_sr     <= '0;
      lutil_r      <= LUTIL_SINGLE;
      lutil_pos_r  <= '0;
      continuous_r <= '0;

      cs_no    <=   '1;
      io_oe_o  <= 4'h0;
      io_o     <= 4'h0;

      delay_cnt_r<= '0;
    end
    else
      unique case(st_act_r)
        ST_IDLE: begin
          if(!cs_no)
            cs_no   <= '1;
          else begin
            if(ahs_sys_r) begin
              st_act_r<= st_nxt_w;
              
              addr_r  <= addr_sys_r;
              mode_r  <= mode_cfg_r;
              
              gate_r  <= '1;
              
              target_r   <= target_w   ;
              dummy_pos_r<= dummy_pos_w;
              lutil_r    <= lutil_w    ;
              lutil_pos_r<= lutil_pos_w;
              case(mode_cfg_r)
                SMODE_DUALIOC: continuous_r<= 2'b01;
                SMODE_QUADIOC: continuous_r<= 2'b10;
                default:       continuous_r<=    '0;
              endcase

              if(continuous_r==2'b11|continuous_r==2'b00) begin
                io_o     <= {3'h0, oword_w[55]};
                oword_sr <= {oword_w[54:0], 1'b0};
                counter_r<= 1;
                io_oe_o  <= 4'h1;
              end
              else if(continuous_r==2'b01) begin
                io_o     <= {2'h0, oword_w[55:54]};
                oword_sr <= {oword_w[53:0], 2'b0};
                counter_r<= 2;
                io_oe_o  <= 4'h3;
              end
              else if(continuous_r==2'b10) begin
                io_o     <= {oword_w[55:52]};
                oword_sr <= {oword_w[51:0], 4'b0};
                counter_r<= 4;
                io_oe_o  <= 4'hF;
              end

              cs_no    <= '0;
            end     
          end
        end
        ST_DELAY: begin
          if(!cs_no)
            cs_no   <= '1;
          if(delay_cnt_r>=CS_DELAY_CYCS) begin
            delay_cnt_r<= '0;
            st_act_r<= st_nxt_w;
          end
          else
            delay_cnt_r<= delay_cnt_r+1;
        end
        ST_SET_DATA: begin
          if(counter_r>=target_r) begin
            st_act_r <= st_nxt_w;
            counter_r<= '0;
            io_oe_o  <= 4'h0;
          end
          else begin
            if(counter_r>=(lutil_pos_r*8))
              case(lutil_r)
                default: begin
                  io_o     <= {3'h0, oword_sr[55]};
                  oword_sr <= {oword_sr[54:0], 1'b0};
                  counter_r<= counter_r+1;
                  if(counter_r>=dummy_pos_r)
                    io_oe_o<=   '0;
                  else
                    io_oe_o<= 4'h1;
                end
                LUTIL_DUAL: begin
                  io_o     <= {2'h0, oword_sr[55:54]};
                  oword_sr <= {oword_sr[53:0], 2'b0};
                  counter_r<= counter_r+2;
                  if(counter_r>=dummy_pos_r)
                    io_oe_o<=   '0;
                  else
                    io_oe_o  <= 4'h3;
                end
                LUTIL_QUAD: begin
                  io_o     <= {oword_sr[55:52]};
                  oword_sr <= {oword_sr[51:0], 4'b0};
                  counter_r<= counter_r+4;
                  if(counter_r>=dummy_pos_r)
                    io_oe_o<=   '0;
                  else
                    io_oe_o  <= 4'hF;
                end
              endcase
            else begin
              io_o     <= {3'h0, oword_sr[55]};
              oword_sr <= {oword_sr[54:0], 1'b0};
              counter_r<= counter_r+1;
              if(counter_r>=dummy_pos_r)
                io_oe_o<=   '0;
              else
                io_oe_o  <= 4'h1;
            end
          end
        end
        ST_GET_DATA: begin
          case(lutil_r)
            default: begin
              counter_r<= counter_r+1;
              if(counter_r>=31) begin
                st_act_r<= st_nxt_w;
                gate_r  <= '0;
              end
            end
            LUTIL_DUAL: begin
              counter_r<= counter_r+2;
              if(counter_r>=30) begin
                st_act_r<= st_nxt_w;
                gate_r  <= '0;
              end
            end
            LUTIL_QUAD: begin
              counter_r<= counter_r+4;
              if(counter_r>=28) begin
                st_act_r<=st_nxt_w;
                gate_r  <= '0;
              end
            end
          endcase
        end
      endcase

  logic [7:0] rdata_r;

  always_ff@(posedge clk_i or negedge rst_ni)
    if(!rst_ni) begin
      sys_if.gnt   <= '0;
      sys_if.rvalid<= '0;
      sys_if.rdata <= '0;
      rdata_r      <= '0;
      ahs_sys_r    <= '0;
      addr_sys_r   <= '0;
    end
    else begin
      ahs_sys_r <= COND_AHS_SYS;
      addr_sys_r<= {sys_if.addr[23:2], 2'b0};
      case(st_act_r)
        ST_IDLE: begin
          sys_if.gnt   <= !COND_AHS_SYS&((st_act_r==ST_IDLE)& cs_no);
          sys_if.rdata <= '0;
          rdata_r      <= '0;
          sys_if.rvalid<= '0;
        end
        ST_DELAY: begin
          sys_if.gnt   <= '0;
          sys_if.rvalid<= '0;
        end
        ST_GET_DATA: begin
          case(lutil_r)
            default: begin
              rdata_r<= {rdata_r[6:0], io_i[  1]};
              if(counter_r==7)
                sys_if.rdata[ 7: 0]<={rdata_r[6:0], io_i[1]};
              else if(counter_r==15)
                sys_if.rdata[15: 8]<={rdata_r[6:0], io_i[1]};
              else if(counter_r==23)
                sys_if.rdata[23:16]<={rdata_r[6:0], io_i[1]};
              else if(counter_r==31)
                sys_if.rdata[31:24]<={rdata_r[6:0], io_i[1]};

              if(counter_r==31)
                sys_if.rvalid<= '1;
              else
                sys_if.rvalid<= '0;
            end
            LUTIL_DUAL: begin
              rdata_r<= {rdata_r[5:0], io_i[1:0]};
              if(counter_r==6)
                sys_if.rdata[ 7: 0]<={rdata_r[5:0], io_i[1:0]};
              else if(counter_r==14)
                sys_if.rdata[15: 8]<={rdata_r[5:0], io_i[1:0]};
              else if(counter_r==22)
                sys_if.rdata[23:16]<={rdata_r[5:0], io_i[1:0]};
              else if(counter_r==30)
                sys_if.rdata[31:24]<={rdata_r[5:0], io_i[1:0]};

              if(counter_r==30)
                sys_if.rvalid<= '1;
              else
                sys_if.rvalid<= '0;
            end
            LUTIL_QUAD: begin
              rdata_r<= {rdata_r[3:0], io_i[3:0]};
              if(counter_r==4)
                sys_if.rdata[ 7: 0]<={rdata_r[3:0], io_i[3:0]};
              else if(counter_r==12)
                sys_if.rdata[15: 8]<={rdata_r[3:0], io_i[3:0]};
              else if(counter_r==20)
                sys_if.rdata[23:16]<={rdata_r[3:0], io_i[3:0]};
              else if(counter_r==28)
                sys_if.rdata[31:24]<={rdata_r[3:0], io_i[3:0]};

              if(counter_r==28)
                sys_if.rvalid<= '1;
              else
                sys_if.rvalid<= '0;
            end
          endcase
        end
        default: begin
          sys_if.gnt   <= '0;
          sys_if.rvalid<= '0;
        end
      endcase
    end

  always_comb begin
    st_nxt_w   = ST_IDLE;
    target_w   = 'd8;
    oword_w    = 'h0;
    lutil_w    = LUTIL_SINGLE;
    lutil_pos_w= 'h0;
    dummy_pos_w= 'h0;
    unique case(st_act_r)
      ST_IDLE: begin
        st_nxt_w=ST_SET_DATA;
        case(mode_cfg_r)
          // Non continuous-ready modes ////////////////////////////////////////
          //////////////////////////////////////////////////////////////////////
          SMODE_LEGACY, SMODE_FAST, SMODE_DUALOUT, SMODE_QUADOUT,
          SMODE_DUALIO, SMODE_QUADIO: begin
          //////////////////////////////////////////////////
            if(continuous_r==2'b00|continuous_r==2'b11)
              unique case(mode_cfg_r)
                SMODE_LEGACY : begin
                  target_w   = 6'd32; // i a a a - - -
                  dummy_pos_w= 8'd255;
                  lutil_w    = LUTIL_SINGLE;
                  lutil_pos_w= 3'h0;
                  oword_w    = {
                    OPC_LEGACY,
                    addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                    24'h0};
                end
                ////////////////////////////////////////////
                SMODE_FAST: begin
                  target_w   = 6'd40; // i a a a d - -
                  dummy_pos_w= 8'd32;
                  lutil_w    = LUTIL_SINGLE;
                  lutil_pos_w= 3'h0;
                  oword_w    = {
                    OPC_FAST,
                    addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                    24'h0};
                end
                ////////////////////////////////////////////
                SMODE_DUALOUT: begin
                  target_w   = 6'd40; // i a a a d - -
                  dummy_pos_w= 8'd32;
                  lutil_w    = LUTIL_DUAL;
                  lutil_pos_w= 3'h5;
                  oword_w    = {
                    OPC_DUALOUT,
                    addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                    24'h0};
                end
                ////////////////////////////////////////////
                SMODE_QUADOUT: begin
                  target_w   = 6'd40; // i a a a d - -
                  dummy_pos_w= 8'd32;
                  lutil_w    = LUTIL_QUAD;
                  lutil_pos_w= 3'h5;
                  oword_w    = {
                    OPC_QUADOUT,
                    addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                    24'h0};
                end
                ////////////////////////////////////////////
                SMODE_DUALIO: begin
                  target_w   = 6'd40; // i a a a m - -
                  dummy_pos_w= 8'd36;
                  lutil_w    = LUTIL_DUAL;
                  lutil_pos_w= 3'h1;
                  oword_w    = {
                    OPC_DUALIO,
                    addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                    VAL_MODE_NC,
                    16'd0};
                end
                ////////////////////////////////////////////
                SMODE_QUADIO: begin
                  target_w   = 6'd56; // i a a a m d d
                  dummy_pos_w= 8'd40;
                  lutil_w    = LUTIL_QUAD;
                  lutil_pos_w= 3'h1;
                  oword_w    = {
                    OPC_QUADIO,
                    addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                    VAL_MODE_NC,
                    16'd0};
                end
              endcase
            // escape continuous ///////////////////////////
            else if (continuous_r==2'b01) begin
              target_w   = 6'd32; // - a a a m - -
              dummy_pos_w= 8'd28;
              lutil_w    = LUTIL_DUAL;
              lutil_pos_w= 3'h0;
              oword_w    = {
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_NC,
                24'h0};
            end
            // escape continuous ///////////////////////////
            else if (continuous_r==2'b10) begin
              target_w   = 6'd48; // - a a a m d d
              dummy_pos_w= 8'd32;
              lutil_w    = LUTIL_QUAD;
              lutil_pos_w= 3'h0;
              oword_w    = {
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_NC,
                24'h0};
            end
          end
          // Continuous-ready modes ////////////////////////////////////////////
          //////////////////////////////////////////////////////////////////////
          SMODE_DUALIOC: begin
            // enter continuous ////////////////////////////
            if(continuous_r==2'b00|continuous_r==2'b11) begin
              target_w   = 6'd40; // i a a a m - -
              dummy_pos_w= 8'd36;
              lutil_w    = LUTIL_DUAL;
              lutil_pos_w= 3'h1;
              oword_w    = {
                OPC_DUALIOC,
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_C,
                16'd0};
            end
            // escape continuous ///////////////////////////
            else if (continuous_r==2'b10) begin
              target_w   = 6'd48; // - a a a m d d
              dummy_pos_w= 8'd32;
              lutil_w    = LUTIL_QUAD;
              lutil_pos_w= 3'h0;
              oword_w    = {
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_NC,
                24'h0};
            end
            // enter continuous ////////////////////////////
            else begin
              target_w   = 6'd32; // - a a a m - -
              dummy_pos_w= 8'd28;
              lutil_w    = LUTIL_DUAL;
              lutil_pos_w= 3'h0;
              oword_w    = {
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_C,
                24'h0};
            end
          end
          //////////////////////////////////////////////////
          SMODE_QUADIOC: begin
            // enter continuous ////////////////////////////
            if(continuous_r==2'b00|continuous_r==2'b11) begin
              target_w   = 6'd56; // i a a a m d d
              dummy_pos_w= 8'd40;
              lutil_w    = LUTIL_QUAD;
              lutil_pos_w= 3'h1;
              oword_w    = {
                OPC_QUADIOC,
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_C,
                16'd0};
            end
            // escape continuous ///////////////////////////
            else if (continuous_r==2'b01) begin
              target_w   = 6'd32; // - a a a m - -
              dummy_pos_w= 8'd28;
              lutil_w    = LUTIL_DUAL;
              lutil_pos_w= 3'h0;
              oword_w    = {
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_NC,
                24'h0};
            end
            // enter continuous ////////////////////////////
            else begin
              target_w   = 6'd48; // - a a a m d d
              dummy_pos_w= 8'd32;
              lutil_w    = LUTIL_QUAD;
              lutil_pos_w= 3'h0;
              oword_w    = {
                addr_sys_r[23:16], addr_sys_r[15: 8], addr_sys_r[ 7: 0],
                VAL_MODE_C,
                24'h0};
            end
          end
        endcase
      end
      ST_SET_DATA:
        st_nxt_w= ST_GET_DATA;
      ST_GET_DATA:
        if(CS_DELAY_CYCS==0)
          st_nxt_w= ST_IDLE;
        else
          st_nxt_w= ST_DELAY;
      default:
        st_nxt_w= ST_IDLE;
    endcase
  end

  // CG
  logic clk_en_latch;
  
  always_comb
    if(!clk_i)
      clk_en_latch<= gate_r | test_mode_i;
  
  always_comb
    sck_o = clk_i & clk_en_latch;

endmodule
