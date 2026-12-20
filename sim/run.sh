#!/bin/sh
# Simulates rtl/memory.sv with SDRAM_CLK inverted against a CL2 SDRAM model (Icarus Verilog).
cd "$(dirname "$0")"
iverilog -g2012 -o /tmp/tb_memory tb_memory.sv ../rtl/memory.sv && vvp -n /tmp/tb_memory
