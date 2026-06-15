
`timescale 1ns/1ps

// xip_fpga_fsm#(
// ) fsm (
//   .clk_i  (),
//   .rst_ni (),
//   .cfg_if (),
//   .cfg_o  ()
// );

module xip_fpga_fsm
  #(
  ) (
  input  logic        clk_i,
  input  logic        rst_ni,
  OBI_BUS.Manager     cfg_if,
  output logic [2:0]  cfg_o,
  output logic        ref_equal,
  output logic [31:0] ref_data
  );

  typedef enum {
    ST_IDLE,
    ST_DATA,
    ST_CONF,
    ST_DONE
  } state_t;
  state_t st_r;

  logic COND_AHS_CFG;
  logic COND_RHS_CFG;

  localparam REGS=4000;

  always_comb begin
    COND_AHS_CFG= cfg_if.req   & cfg_if.gnt;
    COND_RHS_CFG= cfg_if.rready& cfg_if.rvalid;
  end

  (* MARK_DEBUG = "TRUE" *) logic        ahs_r;
  (* MARK_DEBUG = "TRUE" *) logic [ 2:0] cfg_r;
  (* MARK_DEBUG = "TRUE" *) logic [15:0] cnt_r;

  always_comb begin
    cfg_if.rready= '1;
    cfg_o=cfg_r;
  end

  logic cfg_we;

  ref_rom mem(
    .clka (clk_i         ),
    .addra(cfg_if.addr>>2),
    .dina (            '0),
    .douta(ref_data      ),
    .ena  (cfg_if.req    ),
    .wea  (           '0));

  always_ff@(posedge clk_i or negedge rst_ni)
    if(!rst_ni)
      cfg_we<='0;
    else begin
      if(COND_AHS_CFG&cfg_if.we)
        cfg_we<='1;
      else if(COND_RHS_CFG)
        cfg_we<='0;
      else if(COND_AHS_CFG)
        cfg_we<='0;
    end

  always_ff@(posedge clk_i or negedge rst_ni)
    if(!rst_ni)
      ref_equal<='1;
    else
      if(COND_RHS_CFG)
        if((cfg_if.addr<32'h1000_0000))
          ref_equal<=(cfg_if.rdata==ref_data);

  always_ff@(posedge clk_i or negedge rst_ni)
    if(!rst_ni) begin
      cfg_if.req  <= '0;
      cfg_if.be   <= '0;
      cfg_if.we   <= '0;
      cfg_if.addr <= '0;
      cfg_if.wdata<= '0;
      st_r        <= ST_IDLE;
      ahs_r       <= '0;
      cnt_r       <= '0;
      cfg_r       <= '0;
    end
    else
      case(st_r)
        ST_IDLE: begin
          cfg_if.req<= '0;
          st_r <= ST_DATA;
          cnt_r<= '0;
          cfg_r<=  1;
          ahs_r<= '0;
        end
        ST_DATA: begin
          if(!ahs_r) begin
            if(COND_AHS_CFG) begin
              cfg_if.req  <= '0;
              ahs_r       <= '1;
              cfg_if.addr <= cfg_if.addr+4;
            end
            else begin
              cfg_if.req  <= '1;
              cfg_if.we   <= '0;
              cfg_if.be   <= '1;
              cfg_if.wdata<= '0;
            end
          end
          else
            if(COND_RHS_CFG) begin
              ahs_r<= '0;
              if(cnt_r>=(REGS-1)) begin
                st_r<= ST_CONF;
              end
              cnt_r<= cnt_r+1'b1;
            end
        end
        ST_CONF: begin
          if(!ahs_r) begin
            if(COND_AHS_CFG) begin
              cfg_if.req<= '0;
              ahs_r     <= '1;
            end
            else begin
              cfg_if.req  <= '1;
              cfg_if.we   <= '1;
              cfg_if.be   <= '1;
              cfg_if.addr <= 32'h1000_0000;
              cfg_if.wdata<= cfg_r;
            end
          end
          else
            if(COND_RHS_CFG) begin
              ahs_r<= '0;
              if(cfg_r==6) begin // Forbid mode 7
                cfg_r<= '0;
                st_r <= ST_DATA;
                cnt_r<= '0;
                cfg_if.addr <= 32'h0000_0000;
              end
              else if(cfg_r==0)
                st_r <= ST_DONE;
              else begin
                st_r <= ST_DATA;
                cnt_r<= '0;
                cfg_if.addr <= 32'h0000_0000;
                if(cfg_r==2) // Forbid mode 3
                  cfg_r<= 4;
                else 
                if(cfg_r==4) // Forbid mode 5
                  cfg_r<= 6;
                else
                  cfg_r<= cfg_r+1;
              end
            end
        end
        //ST_DONE: ;
        default: begin
          st_r<= ST_IDLE;
        end
      endcase

endmodule

