#!/bin/bash
# The disk controller and user_io_sd with a made up firmware: random reads and writes, images changed in
# the middle and resets. Every block carries its own number, and the bench counts the ones that go wrong.
#   sim/sd/run.sh qx10 [seeds] [millions of clocks]        CALM=1: without changes      (Verilator)
set -e
cd "$(dirname "$0")/../.."; P=$PWD; K=${1:-qx10}; O=$(mktemp -d)
D="-DEVERY=600000 -DRESETS=3000000 -DHX=0 -DTOLD=200000 -DHEADER=0 -DNIMG=2"; SD="-DN=2"
case $K in
qx10) cp rtl/u765.sv $O; SD="$SD -DU765 -DQX10"; D="$D -DU765 -DHEADER=1 -UHEADER -DHEADER=1 -DSIDES=1 -DCYLS=10 -DSECS=9 -DFIRST=0xc1 -DNSIZE=2 -DHOLD=3 -DCE=1";;
esac
cp rtl/user_io_sd.v $O; sed -i "s/1'b[zZ]/1'b1/" $O/user_io_sd.v
cd $O; verilator --cc --exe --build -O3 --x-assign unique --x-initial unique -Wno-fatal -Wno-lint -Wno-style -Wno-MULTIDRIVEN -Wno-BLKANDNBLK -Wno-COMBDLY --top-module sd_tb $SD --Mdir obj -CFLAGS "-O2 -w $D" $P/sim/sd/sd_tb.sv $(ls *.sv *.v 2>/dev/null) $P/sim/sd/sd_tb.cpp > log 2>&1 || { grep -A4 -E '%Error|error:' log; exit 1; }
for s in $(seq ${2:-2}); do obj/Vsd_tb $s ${3:-40}; done
