# simple_xip
Very simple SPI eXecute-In-Place module with OBI interface, written in SystemVerilog. Supports some 25-series ICs opcodes. 3 byte address only.
This is 32-bit module.

## Capabilities
This design supports:

| Opcode | Descriprion | Status | 
|-|-|-|
| h03    | 1-1-1 Standard Read                | Works fine on FPGA |
| h0B    | 1-1-1 Fast Read                    | Works fine on FPGA |
| h3B    | 1-1-2 Fast Read Dual Output        | Works fine on FPGA |
| h6B    | 1-1-4 Fast Read Quad Output        | Unstable           |
| hBB    | 1-2-2 Fast Read Dual IO            | Works fine on FPGA |
| hEB    | 1-4-4 Fast Read Quad IO            | Unstable           |
| hBB    | 0-2-2 Fast Read Dual IO continuous | Works fine on FPGA |
| hEB    | 0-4-4 Fast Read Quad IO continuous | Unknown            |

Design have been tested on FPGA Artix200, coupled with Winbond 25Q32, 25Q40, 25Q64.

## Architechture

This design utilizes OBI as configuration / memory interfaces. **cfg_if** and **sys_if** should be connected to system XBAR as subordinates.

**cfg_if** can be used as configuration interface. Module have CSR with only one register, mapped to 0.

| Pos  | Access | Default | Description    |
|-|-|-|-|
| 2:0  | RW     | 1       | Mode           |
| 31:3 | -      | -       | \<unpopulated> |


`Mode = 0 (1-1-1 only)   `
`Mode = 1 (1-1-1 only)   `
`Mode = 2 (1-1-2)        `
`Mode = 3 (1-1-4)        `
`Mode = 4 (1-2-2)        `
`Mode = 5 (1-4-4)        `
`Mode = 6 (1-2-2 / 0-2-2)`
`Mode = 7 (1-4-4 / 0-4-4)`


**sys_if** can be used as memory interface. You can simply map some amount of memory (eg 32'h1000_0000 - 32'h1000_1000) on external SPI flash. When CPU (or any other OBI manager) requests **sys_if**, FSM access SPI with selected opcode, and uses lower 24 bits of OBI addr ([23:2], actually) as read addr. FSM implements only 4-byte reads, despite OBI be.

## Verification

This design was checked on FPGA, coupled with Winbond 25Q32 Flash IC.
Flash have been programmed with ***W25Q32BV_random.hex*** thru XGecu programmer. Status bit QE=1.
There are xip_fpga module, that contains MMCM, ILA, XIP itself and XIP test FSM.
Test FSM infinitely going thru almost every design mode, checking 4000 bytes in each mode.
There are reference block ram module, containing ***W25Q32BV_random.coe***. FSM check equality of SPI data to that module output. If data is equal, **ref_equal** register in fms instance stay high.

### Running Vivado project

In terminal:
1. Change dir to this repo (\<repo>)
2. Run `bender update`

Bender will download dependencies and place em in \<repo>/src/bender/

After that, create plain vivado project (GUI required anyway) and open it.
In vivado console:
1. Change dir to \<repo>/scripts
2. Run `source vivado_build.tcl`

Vivado will add sources and create IPs.
\<Change target and constraints to satisfy your setup.>

Now, synthesis and implementation can be launched. Generate bitstream.

To test XIP, set ILA trigger on **ref_equal**==0 after programming bitstream and run ILA. If ILA not triggered - its fine.

