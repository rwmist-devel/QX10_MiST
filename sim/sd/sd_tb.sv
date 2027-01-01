// For sim/sd.sh: the disk controller, what there is between it and user_io, and user_io. OLD: as it was before 2027
module sd_tb(
    input clk, input reset, input ce, input fast, input tc,
    input rd, input wr, input [2:0] a, input [7:0] din, input [1:0] unit, input side, input [7:0] tag,
    output [7:0] dout, output drq, output irq, output busy,
    input ss, input sck, input mosi, output miso, output [3:0] rq_wr, output [3:0] rq_rd, output [31:0] rq_lba, output ack);
`ifndef N
`define N 2
`endif
    localparam N = `N;
    wire [31:0] lba; wire [N-1:0] sr, sw, im, ax; wire [63:0] sz; wire [8:0] ba; wire [7:0] bd, bq; wire bw, sa;
    assign rq_wr = sw, rq_rd = sr, rq_lba = lba, ack = sa | |ax;
`ifdef OLD
    user_io
`else
    user_io_sd
`endif
    #(.STRLEN(8), .SD_IMAGES(N)) u(.clk_sys(clk), .clk_sd(clk), .conf_str(64'd0), .SPI_CLK(sck), .SPI_SS_IO(ss), .SPI_MISO(miso), .SPI_MOSI(mosi),
        .sd_lba(lba), .sd_rd(sr), .sd_wr(sw), .sd_ack(sa), .sd_ack_x(ax), .sd_conf(1'b0), .sd_sdhc(1'b1), .sd_dout(bd), .sd_dout_strobe(bw), .sd_din(bq), .sd_buff_addr(ba), .img_mounted(im), .img_size(sz));

    reg [1:0] inserted = 0;
    always @(posedge clk) begin if (im[0]) inserted[0] <= |sz; if (im[1]) inserted[1] <= |sz; end

`ifdef IMSAI
    // 60h-67h, the drive is chosen in 63h
    fdc c(.clk, .ce, .reset, .bus_cpu_sysctl({1'b0, rd, 1'b0, wr, 4'd0}), .bus_cpu_wr_n(~wr), .bus_cpu_rd(rd), .bus_addr({8'd0, 5'b01100, a}), .bus_data_in(din), .bus_data_out(dout),
        .sd_lba_mux(lba), .sd_rd(sr), .sd_wr(sw), .sd_ack(ax), .sd_buff_addr(ba), .sd_buff_dout(bd), .sd_buff_din_mux(bq), .sd_buff_wr(bw), .img_mounted(im), .img_size(sz), .write_protect(1'b0),
        .fdc_cpu_ready(), .disk_leds(), .sound_enable(1'b0), .sound_motor(1'b0), .audio());
    assign drq = c.drq[unit[0]], irq = 0, busy = c.busy[unit[0]];
`endif

`ifdef WD // one controller for each drive, as in the FM-7, or the one of the Lynx with its tape in the image 1
    wire [31:0] l[2]; wire [1:0] r, w, k; wire [7:0] q[2], d[2]; wire [1:0] dr, bs, pr; wire st;
    reg [1:0] scanning = 0, seen = 0;
    always @(posedge clk) for (int i = 0; i < 2; i++)
        if (im[i]) begin scanning[i] <= |sz; seen[i] <= 0; end
        else if (scanning[i]) begin if (pr[i]) seen[i] <= 1; if (seen[i] & ~pr[i]) scanning[i] <= 0; end
    assign dout = d[unit[0]], drq = dr[unit[0]], busy = bs[unit[0]], irq = 0;
    genvar g;
    generate for (g = 0; g < `WD; g = g + 1) begin : wd
        wd1793 #(.RWMODE(1), .EDSK(`EDSK)) c(.clk_sys(clk), .ce, .reset, .io_en(1'b1), .rd(rd & unit[0] == g), .wr(wr & unit[0] == g), .addr(a[1:0]), .din, .dout(d[g]), .drq(dr[g]), .busy(bs[g]), .intrq(),
            .wp(1'b0), .size_code(3'd`CODE), .layout(1'b0), .side, .ready(inserted[g] & (~scanning[g] | !`EDSK)), .img_mounted(im[g]), .img_size(sz), .prepare(pr[g]),
`ifdef FM7
            .img_size_id(sz[23:0]), .disk_index(3'd0), .fmt_wp(),
`else
            .img_mounted_overide(1'b0),
`endif
            .sd_lba(l[g]), .sd_rd(r[g]), .sd_wr(w[g]), .sd_ack(k[g]), .sd_buff_addr(ba), .sd_buff_dout(bd), .sd_buff_din(q[g]), .sd_buff_wr(st),
            .input_active(1'b0), .input_addr(20'd0), .input_data(8'd0), .input_wr(1'b0), .buff_addr(), .buff_read(), .buff_din(8'd0));
    end
    if (`WD == 1) begin // the tape: it only reads
        reg t = 0; reg [31:0] tl = 0; reg [11:0] n = 0;
        assign l[1] = tl, r[1] = t, w[1] = 1'b0, q[1] = 8'd0, d[1] = 8'd0, dr[1] = 1'b0, bs[1] = 1'b0, pr[1] = 1'b0;
        always @(posedge clk) begin n <= n + 1; if (k[1]) begin if (t) tl <= tl + 1; t <= 0; end else if (&n & inserted[1]) t <= 1; end
    end endgenerate
`ifdef OLD
`ifdef FM7
    reg bz = 0, sel = 0; wire [1:0] rq = r | w, gr = bz ? (sel ? 2'b10 : 2'b01) : 2'b00; assign k = sa ? gr : 2'b00;
    always @(posedge clk) if (!bz) begin if (rq != 0 && !sa) begin bz <= 1; sel <= ~rq[0]; end end else if (!rq[sel] && !sa) bz <= 0;
    reg [7:0] qq; always @(posedge clk) qq <= q[sel]; assign bq = qq, lba = l[sel], sr = r & gr, sw = w & gr, st = bw;
`else
    assign lba = r[1] ? l[1] : l[0], sr = r, sw = w, k = ax, bq = q[0], st = bw;
`endif
`else
    sd_guard #(.N(2)) s(.clk, .mounted(im), .working(2'b00), .lba({l[1], l[0]}), .rd(r), .wr(w), .din({q[1], q[0]}), .ack(k), .serving(), .strobe(st), .sd_lba(lba), .sd_rd(sr), .sd_wr(sw), .sd_din(bq), .sd_ack(sa), .sd_strobe(bw));
`endif
`endif

`ifdef U765
    u765 #(.CYCLES(20'd4000)) c(.clk_sys(clk), .ce, .reset, .ready(inserted), .motor(2'b11), .available(2'b11), .fast, .a0(a[0]), .nRD(~rd), .nWR(~wr), .din, .dout,
`ifdef QX10
        .int_o(irq), .drq(drq), .tc,
`endif
        .img_mounted(im), .img_wp(1'b0), .img_size(sz[31:0]), .sd_lba(lba), .sd_rd(sr), .sd_wr(sw), .sd_ack(sa), .sd_buff_addr(ba), .sd_buff_dout(bd), .sd_buff_din(bq), .sd_buff_wr(bw));
    assign busy = 0;
`ifndef QX10
    assign irq = 0, drq = 0;
`endif
`endif

`ifdef SAM
    wire [31:0] l[2]; wire [1:0] r, w, k; wire [7:0] q[2], d[2];
    genvar g; generate for (g = 0; g < 2; g = g + 1) begin : f
        sam_fdc #(.CLK_MHZ(8)) c(.clk, .reset, .rd(rd & unit[0] == g), .wr(wr & unit[0] == g), .addr(a[1:0]), .side_in(side), .din, .dout(d[g]), .fast, .wprot(1'b0), .img_mounted(im[g]), .img_size(sz[31:0]), .layout(1'b0), .present(), .loading(),
            .sd_lba(l[g]), .sd_rd(r[g]), .sd_wr(w[g]), .sd_ack(k[g]), .sd_buff_addr(ba), .sd_buff_dout(bd), .sd_buff_din(q[g]), .sd_buff_wr(bw), .led());
    end endgenerate
    assign dout = d[unit[0]], drq = 0, irq = 0, busy = 0;
    reg own = 0, bz = 0, acked = 0; wire [1:0] sel = 2'd1 << own;
    always @(posedge clk) if (~bz) begin acked <= 0; if (|((r | w) & sel)) bz <= 1; else if (~sa) own <= ~own; end
        else begin if (sa) acked <= 1; if (~sa & (acked | ~|((r | w) & sel))) begin bz <= 0; own <= ~own; end end
`ifdef OLD
    wire [1:0] old = 0;
`else
    reg [1:0] stale = 0, m1 = 0, m2 = 0; wire [1:0] old = stale | im | m1 | m2; always @(posedge clk) begin m1 <= im; m2 <= m1; stale <= old & w & ~k; end
`endif
    assign sr = {2{bz}} & (r | (w & old)) & sel, sw = {2{bz}} & w & ~old & sel, bq = q[own], lba = l[own], k = {2{sa & bz}} & sel;
`endif

`ifdef X820
    x820_fdc #(.CLK_MHZ(8)) c(.clk, .reset, .rd, .wr, .addr(a[1:0]), .din, .dout, .drq(drq), .intrq(irq), .fd1771(1'b1), .single(1'b1), .sel(unit[0] ? 2'b10 : 2'b01), .side, .eight(), .twosided(), .fast, .wprot(1'b0),
        .img_mounted(im), .img_size(sz[31:0]), .present(), .is_eight(), .sd_lba(lba), .sd_rd(sr), .sd_wr(sw), .sd_ack(sa), .sd_buff_addr(ba), .sd_buff_dout(bd), .sd_buff_din(bq), .sd_buff_wr(bw), .led());
    assign busy = 0;
`endif

`ifdef HX20 // the battery RAM in the image 0 and the two drives in 2 and 3
    wire [31:0] l[0:3]; wire [3:0] r, w, k; wire [7:0] q[0:3];
    assign r[1] = 0, w[1] = 0, l[1] = 0, q[1] = 0;
    wire [3:0] step; wire sin, hd, we, wdone, wp; wire [1:0] us; wire [3:0] wsec; wire [7:0] waddr, wdata; wire [1:0] t0, ce_, ix, is, db; wire [3:0] sec[0:1]; wire [8:0] off[0:1]; wire [5:0] cy[0:1]; wire [7:0] rq[0:1];
    wire here = !us[1], s = us[0];
    upd765 #(.CLK_KHZ(1000)) c(.clk, .reset, .a0(a[0]), .rd, .wr, .din, .dout, .irq, .tc, .step, .step_in(sin), .trk0({2'b00, t0}), .us, .hd, .wprot(1'b0), .cell_end(here & ce_[s]), .index(here & ix[s]), .in_sector(here & is[s]),
`ifndef OLD
        .changed(im[3:2]),
`endif
        .sec(sec[s]), .off(off[s]), .cyl(cy[s]), .rdata(rq[s]), .we, .wsec, .waddr, .wdata, .wdone);
    genvar g; generate for (g = 0; g < 2; g = g + 1) begin : f
        tf20_drive #(.CELL_CLKS(32), .SPINUP_CLKS(5000), .SETTLE_CLKS(1500)) d(.clk, .img_mounted(im[g+2]), .img_readonly(1'b0), .img_size(sz), .sd_lba(l[g+2]), .sd_rd(r[g+2]), .sd_wr(w[g+2]), .sd_ack(k[g+2]), .sd_buff_addr(ba), .sd_buff_dout(bd), .sd_buff_din(q[g+2]), .sd_buff_wr(bw),
            .motor(1'b1), .step(step[g]), .step_in(sin), .head(hd), .trk0(t0[g]), .wprot(), .cell_end(ce_[g]), .index(ix[g]), .in_sector(is[g]), .sec(sec[g]), .off(off[g]), .cyl(cy[g]), .rdata(rq[g]),
            .we(we & here & s == g), .wsec, .waddr, .wdata, .wdone(wdone & here & s == g), .busy(db[g]));
    end endgenerate
    // the memory of the computer, with the tag of the image that it came from
    reg [7:0] ram[32768]; reg [7:0] rq8; reg rv = 0; wire [14:0] ma; wire mwe, mrd; wire [7:0] mwd;
    always @(posedge clk) begin if (mwe) ram[ma] <= mwd; rq8 <= ram[ma]; rv <= mrd; if (rd & a[2]) ram[{din, 7'd77}] <= tag; end
    hx20_backup #(.FLUSH_CLKS(100000)) b(.clk, .reset, .img_mounted(im[0]), .img_readonly(1'b0), .img_size(sz), .sd_lba(l[0]), .sd_rd(r[0]), .sd_wr(w[0]), .sd_ack(k[0]), .sd_buff_addr(ba), .sd_buff_dout(bd), .sd_buff_din(q[0]), .sd_buff_wr(bw),
        .ready(1'b1), .defer(1'b0), .flush(1'b0), .hold(), .active(), .cpu_rw(~(rd & a[2])), .cpu_addr({1'b0, din, 7'd77}), .bk_addr(ma), .bk_wdata(mwd), .bk_we(mwe), .bk_rd(mrd), .bk_valid(rv), .bk_rdata(rq8));
    sd_mux m(.clk, .tape3(1'b0),
`ifndef OLD
        .mounted(im),
`endif
        .lba(l), .rd(r), .wr(w), .din(q), .ack(k), .sd_lba(lba), .sd_rd(sr), .sd_wr(sw), .sd_din(bq), .sd_ack(sa));
    assign drq = b.hold, busy = b.active;
`endif

`ifdef HDD
    wire [1:0] r, w, k; wire [15:0] sec; wire dma, st, srv; reg phi = 0; reg [2:0] pd = 0; always @(posedge clk) begin pd <= pd + 1; phi <= &pd; end
    hdd c(.CLK_14M(clk), .phi0(phi), .IO_SELECT(1'b0), .DEVICE_SELECT(rd | wr), .RESET(reset), .A({8'hc0, 4'hf, 1'b0, a}), .RD(~wr), .D_IN(dma ? tag : din), .D_OUT(dout), .DMA(dma), .DMA_ADDR(), .DMA_WE(), .sector(sec),
        .sd_rd(r), .sd_wr(w), .img_mounted(im), .img_readonly(1'b0), .img_size(sz), .hps_ram_addr(ba), .ram_di(bd), .ram_do(hq), .ram_we(st & |k), .sd_ack(k));
    wire [7:0] hq; assign busy = dma, drq = 0, irq = 0;
`ifdef OLD
    assign lba = {16'd0, sec}, sr = r, bq = hq, k = ax, st = bw; reg [1:0] en = 0; always @(posedge clk) en <= w & (en | {2{~|ax}}); assign sw = w & en;
`else
    sd_guard #(.N(2)) s(.clk, .mounted(im), .working({2{dma}}), .lba({2{16'd0, sec}}), .rd(r), .wr(w), .din({2{hq}}), .ack(k), .serving(), .strobe(st), .sd_lba(lba), .sd_rd(sr), .sd_wr(sw), .sd_din(bq), .sd_ack(sa), .sd_strobe(bw));
`endif
`endif

`ifdef PC88 // the disks go whole to the memory, and the tracks that have been written go back some time later
    reg [15:0] m[1<<23]; wire [14:0] ah; reg [7:0] al = 0; reg we = 0, bz = 0, wrb = 0; reg [1:0] z = 0; wire [15:0] rq; reg [15:0] wq; wire mr, mw; wire [1:0] in; wire [3:0] r4, w4;
    always @(posedge clk) begin
        we <= 0;
        if (!bz) begin if (mr | mw) begin bz <= 1; wrb <= mw; al <= 0; z <= 0; end end
        else if (wrb) begin z <= z + 1; if (z == 2) m[{ah, al}] <= rq; if (&z) begin al <= al + 1; if (&al) bz <= 0; end end
        else begin z <= z + 1; if (z == 0) begin wq <= m[{ah, al}]; we <= 1; end if (z == 2) begin z <= 0; al <= al + 1; if (&al) bz <= 0; end end
        if (wr) m[{unit[0], 3'd0, a[2:0], 1'b0, side, 6'd0, din}][10] <= 1'b1; // a byte written again, in the track 2 * a + side
    end
    diskemu_mister c(.sasi_din(8'd0), .sasi_sel(1'b0), .sasi_ack(1'b0), .sasi_rst(1'b0), .fdc_useln(2'b11), .fdc_motorn(2'b11), .fdc_wrenn(1'b1), .fdc_wrbitn(1'b1), .fdc_stepn(1'b1), .fdc_sdirn(1'b1), .fdc_siden(1'b1), .fdc_eject(2'b00), .fdc_indisk(in),
        .fdc_trackwid(1'b1), .fdc_dencity(1'b1), .fdc_rpm(1'b0), .fdc_mfm(1'b1), .fde_ramrdat(16'd0), .fde_ramwait(1'b0), .fec_ramaddrh(ah), .fec_ramaddrl(al), .fec_ramwe(we), .fec_ramrdat(rq), .fec_ramwdat(wq), .fec_ramrd(mr), .fec_ramwr(mw), .fec_rambusy(bz),
        .fec_fdsync(rd ? 2'd1 << unit[0] : 2'd0), .sram_cs(1'b0), .sram_addr(13'd0), .sram_wdat(16'd0), .sram_rd(1'b0), .sram_wr(2'b00), .sram_wp(1'b0), .sram_ld(1'b0), .sram_st(1'b0), .mist_mounted({2'b00, im}), .mist_readonly(4'd0), .mist_imgsize(sz),
        .mist_lba(lba), .mist_rd(r4), .mist_wr(w4), .mist_ack({2'b00, ax}), .mist_buffaddr(ba), .mist_buffdout(bd), .mist_buffdin(bq), .mist_buffwr(bw), .busy(), .fclk(clk), .sclk(clk), .rclk(clk), .rstn(~reset));
    assign sr = r4[1:0], sw = w4[1:0], busy = in[unit[0]], drq = 0, irq = 0, dout = 0;
`endif

`ifdef WOZ
    wire [31:0] l; wire r, w, k, st, md, bzy, lw, sv, srv; wire [7:0] q, ld, sq; wire [15:0] la; wire [6:0] sb; reg mnt = 0, re = 0; reg rr = 0; wire [1:0] kk, ser;
    always @(posedge clk) begin if (im[0]) begin if (mnt) begin mnt <= 0; re <= |sz; end else mnt <= |sz; end else if (re) begin mnt <= 1; re <= 0; end end
`ifdef OLD
    wire wrst = reset;
`else
    always @(posedge clk) rr <= reset | (rr & ser[0]); wire wrst = rr & ~ser[0];
`endif
    woz_floppy_controller #(.IS_35_INCH(0)) c(.clk, .reset(wrst), .sd_lba(l), .sd_rd(r), .sd_wr(w), .sd_ack(k), .sd_buff_addr(ba), .sd_buff_blk(5'd0), .sd_blk_cnt(), .sd_buff_dout(bd), .sd_buff_din(q), .sd_buff_wr(st), .img_mounted(mnt), .img_readonly(1'b0), .img_size(sz),
        .track_id(tag), .ready(), .disk_mounted(), .busy(bzy), .active(tc), .bit_count(), .bit_addr(16'd0), .stable_side(1'b0), .bit_data_in(din), .bit_we(wr), .bit_wr_addr({2'd0, a, side, 10'd5}), .bit_we_mapped(md), .ram_load_addr(la), .ram_load_side(), .ram_load_data(ld), .ram_load_we(lw),
        .ram_save(sv), .ram_save_side(), .ram_save_blk(sb), .ram_save_q(sq), .track_load_complete(), .is_flux_track(), .flux_data_size(), .flux_total_ticks(), .track_data_valid(busy), .disk_type_mismatch(), .disk_write_protected(), .optimal_bit_timing(), .dbg_load_sum(), .dbg_load_bytes(), .dbg_load_blocks());
    woz_track_bram ram(.clk, .rd_addr(16'd0), .rd_q(), .wr_we(md), .wr_addr({2'd0, a, side, 10'd5}), .wr_data(din), .ld_we(lw), .ld_addr(la), .ld_data(ld), .sv_active(sv), .sv_blk(sb), .sv_addr(ba), .sv_q(sq));
    assign dout = bzy, drq = 0, irq = 0;
`ifdef OLD
    reg en = 0; always @(posedge clk) en <= w & (en | ~|ax); assign lba = l, sr = {1'b0, r}, sw = {1'b0, w & en}, k = ax[0], st = bw, bq = q;
`else
    assign k = kk[0];
    sd_guard #(.N(2)) s(.clk, .mounted(im), .working({1'b0, bzy}), .lba({32'd0, l}), .rd({1'b0, r}), .wr({1'b0, w}), .din({8'd0, q}), .ack(kk), .serving(ser), .strobe(st), .sd_lba(lba), .sd_rd(sr), .sd_wr(sw), .sd_din(bq), .sd_ack(sa | |ax), .sd_strobe(bw));
`endif
`endif
endmodule
