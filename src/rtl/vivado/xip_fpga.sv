
`timescale 1ns/1ps

module xip_fpga(
  input       CLK ,
  input       RSTN,
  inout [3:0] IO  ,
  output      CSN ,
  output      SCK
);

  logic clk_w;
  logic clk_r;
  logic rst_n;

  logic [3:0] io_i;
  logic [3:0] io_o;
  logic [3:0] io_oe_o;

  OBI_BUS if_sys();
  OBI_BUS if_cfg();
  OBI_BUS if_fsm();

  always_ff@(posedge clk_w or negedge RSTN)
    if(!RSTN)
      clk_r<='0;
    else
      clk_r<=!clk_r;
      
  always_comb begin
    rst_n= RSTN;
  end

  clk_wiz_0 mmcm (
    .clk_out1(clk_w ),
    .reset   (!rst_n),
    .clk_in1 (CLK   )
    );

  assign IO[0]= io_oe_o[0]? io_o[0]: 'z;
  assign IO[1]= io_oe_o[1]? io_o[1]: 'z;
  assign IO[2]= io_oe_o[2]? io_o[2]: 'z;
  assign IO[3]= io_oe_o[3]? io_o[3]: 'z;

  always_comb
    io_i=IO;

  // XIP ///////////////////////////////////////////////////////////////////////
  //////////////////////////////////////////////////////////////////////////////

  xip#(
    .TECHNOLOGY  (         0)
  ) xip (
    .clk_i       (clk_r     ),
    .rst_ni      (rst_n     ),
    .test_mode_i (        '0),
    .cfg_if      (if_cfg    ),
    .sys_if      (if_sys    ),
    .io_i        (io_i      ),
    .io_o        (io_o      ),
    .io_oe_o     (io_oe_o   ),
    .cs_no       (CSN       ),
    .sck_o       (SCK       )
  );


  // MUX ///////////////////////////////////////////////////////////////////////
  //////////////////////////////////////////////////////////////////////////////

  always_comb begin
    if_cfg.be    = if_fsm.be;
    if_cfg.we    = if_fsm.we;
    if_cfg.addr  = if_fsm.addr;
    if_cfg.wdata = if_fsm.wdata;
    if_cfg.rready= if_fsm.rready;

    if_sys.be    = if_fsm.be;
    if_sys.we    = if_fsm.we;
    if_sys.addr  = if_fsm.addr;
    if_sys.wdata = if_fsm.wdata;
    if_sys.rready= if_fsm.rready;

    if(if_fsm.addr>=32'h1000_0000) begin
      if_cfg.req= if_fsm.req;
      if_sys.req=         '0;
      if_fsm.gnt= if_cfg.gnt;
    end
    else begin
      if_cfg.req=         '0;
      if_sys.req= if_fsm.req;
      if_fsm.gnt= if_sys.gnt;
    end

    if_fsm.rvalid= if_sys.rvalid|if_cfg.rvalid;
    if(if_sys.rvalid)
      if_fsm.rdata= if_sys.rdata;
    else if(if_cfg.rvalid)
      if_fsm.rdata= if_cfg.rdata;
    else
      if_fsm.rdata= '0;
  end


  // FSM ///////////////////////////////////////////////////////////////////////
  //////////////////////////////////////////////////////////////////////////////

  logic [ 2:0] cfg_w;
  logic        ref_equal;
  logic [31:0] ref_data;

  xip_fpga_fsm#(
  ) fsm (
    .clk_i    (clk_r    ),
    .rst_ni   (rst_n    ),
    .cfg_if   (if_fsm   ),
    .cfg_o    (cfg_w    ),
    .ref_equal(ref_equal),
    .ref_data (ref_data )
  );

  // ILA ///////////////////////////////////////////////////////////////////////
  
  ila_0 ila(
    .clk    (clk_w            ), // 
    .probe0 (if_fsm.addr      ), // 32
    .probe1 (if_fsm.rdata     ), // 32
    .probe2 (if_fsm.req       ), // 1
    .probe3 (if_fsm.rvalid    ), // 1
    .probe4 (io_oe_o          ), // 4
    .probe5 (io_i             ), // 4
    .probe6 (CSN              ), // 1
    .probe7 (SCK              ), // 1
    .probe8 (if_fsm.wdata[7:0]), // 8
    .probe9 (cfg_w            ), // 3
    .probe10(if_fsm.gnt       ), // 1
    .probe11(ref_equal        ), // 1
    .probe12(ref_data         )  // 32
  );

endmodule


